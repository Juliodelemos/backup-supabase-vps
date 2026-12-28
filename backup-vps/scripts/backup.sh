#!/usr/bin/env bash
# Faz um backup completo em /backups/AAAA-MM-DD_HH-MM-SS e apaga os antigos.
# A conexão vem das variáveis PGHOST, PGUSER, PGPASSWORD... do .env.
#   backup.sh                  backup normal
#   backup.sh --antes-de-restaurar   cópia de segurança do destino (não apaga antigos)
set -euo pipefail
umask 077

RAIZ=/backups
MODO="${1:-}"
DIAS="${DIAS_GUARDADOS:-30}"
[[ "$DIAS" =~ ^[1-9][0-9]*$ ]] || { echo "DIAS_GUARDADOS precisa ser um número maior que zero." >&2; exit 2; }

exec 9>"$RAIZ/.trava"
flock -n 9 || { echo "Já há um backup em andamento." >&2; exit 3; }

NOME="$(date +%Y-%m-%d_%H-%M-%S)"
[ "$MODO" = --antes-de-restaurar ] && NOME="antes-de-restaurar_$NOME"
# Só ganha o nome definitivo no fim: pasta com data é sempre backup completo.
TMP="$RAIZ/.em-andamento"
rm -rf "$TMP"
mkdir -p "$TMP/tabelas"
trap 'rm -rf "$TMP"' EXIT

consulta() { psql -XqAt -v ON_ERROR_STOP=1 "$@"; }

echo "Backup $NOME: copiando o banco..."
# 1. Cópia completa das tabelas, funções, regras de acesso e dados do app.
pg_dump -Fc -n public -f "$TMP/banco.dump"
# 2. Logins dos usuários. As sessões abertas ficam de fora: basta entrar de novo.
pg_dump -Fc --data-only -t auth.users -t auth.identities -f "$TMP/logins.dump"
# 3. O que o app pendura fora do esquema public e o pg_dump acima não leva.
consulta -c "select format('create extension if not exists %I with schema extensions;', e.extname)
    from pg_extension e join pg_namespace n on n.oid = e.extnamespace
    where n.nspname = 'extensions' order by 1" > "$TMP/extensoes.sql"
consulta -c "set search_path = ''" -c "select pg_get_triggerdef(t.oid) || ';'
    from pg_trigger t
    join pg_class c on c.oid = t.tgrelid
    join pg_proc p on p.oid = t.tgfoid
    where c.relnamespace = 'auth'::regnamespace and p.pronamespace = 'public'::regnamespace
      and not t.tgisinternal order by t.tgname" > "$TMP/gatilhos.sql"

# 4. Cada tabela em CSV e JSON, para abrir no Excel. A lista sai do próprio banco,
#    então tabela nova entra sozinha.
TOTAL=0
echo "tabela,linhas" > "$TMP/contagem.csv"
while IFS= read -r tabela; do
    [ -n "$tabela" ] || continue
    arquivo="$TMP/tabelas/$tabela"
    consulta -v t="$tabela" > "$arquivo.csv" <<<'copy (select * from public.:"t") to stdout with (format csv, header);'
    consulta -v t="$tabela" > "$arquivo.json" <<<'select coalesce(json_agg(x), $$[]$$::json) from public.:"t" x;'
    linhas="$(consulta -v t="$tabela" <<<'select count(*) from public.:"t";')"
    echo "$tabela,$linhas" >> "$TMP/contagem.csv"
    TOTAL=$((TOTAL + linhas))
done < <(consulta -f /app/lista_tabelas.sql)
echo "logins,$(consulta -c 'select count(*) from auth.users')" >> "$TMP/contagem.csv"

# 5. Lê as cópias inteiras de volta: arquivo cortado ou corrompido falha aqui.
pg_restore -f /dev/null "$TMP/banco.dump"
pg_restore -f /dev/null "$TMP/logins.dump"
if [ "$TOTAL" -eq 0 ] && [ "$MODO" != --antes-de-restaurar ]; then
    echo "O banco respondeu sem nenhuma linha: backup recusado." >&2
    exit 4
fi

sync
mv "$TMP" "$RAIZ/$NOME"
echo "Backup pronto: $NOME ($TOTAL linhas, $(du -sh "$RAIZ/$NOME" | cut -f1))"

# Só chega aqui depois de um backup bom, então uma falha nunca apaga cópias antigas.
[ "$MODO" = --antes-de-restaurar ] && exit 0
LIMITE="$(date -d "@$(($(date +%s) - DIAS * 86400))" +%Y-%m-%d_%H-%M-%S)"
for pasta in "$RAIZ"/20[0-9][0-9]-[0-9][0-9]-[0-9][0-9]_[0-9][0-9]-[0-9][0-9]-[0-9][0-9]; do
    [ -d "$pasta" ] || continue
    if [[ "$(basename "$pasta")" < "$LIMITE" ]]; then
        rm -rf "$pasta"
        echo "Apagado por ter mais de $DIAS dias: $(basename "$pasta")"
    fi
done
