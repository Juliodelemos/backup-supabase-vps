#!/usr/bin/env bash
# Restaura um backup num projeto Supabase, trocando TUDO o que o app tem lá.
# Pergunta o backup e o destino; a senha de escrita é digitada na hora e não fica salva.
set -euo pipefail
RAIZ=/backups
cd "$RAIZ"

echo "Backups guardados (o mais novo por último):"
ls -d 20*/ antes-de-restaurar_*/ 2>/dev/null | tr -d / | tail -40 || true
MAIS_NOVO="$(ls -d 20*/ 2>/dev/null | tail -1 | tr -d /)" || true
read -rp "Qual backup restaurar? [Enter = $MAIS_NOVO] " ESCOLHA
ESCOLHA="${ESCOLHA:-$MAIS_NOVO}"
PASTA="$RAIZ/$ESCOLHA"
if [[ -z "$ESCOLHA" || "$ESCOLHA" == */* || ! -f "$PASTA/banco.dump" ]]; then
    echo "Não encontrei esse backup." >&2; exit 2
fi

ORIGEM="${PGUSER#*.}"
echo
echo "Para onde restaurar? (Supabase do projeto de destino > Connect > Session pooler)"
read -rp "Host: " PGHOST
read -rp "User (postgres.codigo-do-projeto): " PGUSER
read -rsp "Senha do banco desse projeto (não aparece enquanto digita): " PGPASSWORD; echo
export PGHOST PGUSER PGPASSWORD
DESTINO="${PGUSER#*.}"
psql -XqAt -c 'select 1' > /dev/null || { echo "Não consegui entrar no banco de destino." >&2; exit 2; }

echo
echo "Backup:  $ESCOLHA"
echo "Destino: projeto $DESTINO"
[ "$DESTINO" = "$ORIGEM" ] && echo "ATENÇÃO: este é o MESMO projeto de onde a VPS faz os backups."
echo "Os dados e logins que estão hoje no destino serão trocados pelos do backup."
read -rp "Para continuar, digite o código do projeto de destino ($DESTINO): " CONFIRMA
[ "$CONFIRMA" = "$DESTINO" ] || { echo "Cancelado. Nada foi alterado."; exit 1; }

echo "Antes, guardando uma cópia de como o destino está agora..."
bash /app/backup.sh --antes-de-restaurar

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
# Ficam de fora o esquema public, que todo projeto Supabase já tem, e as permissões
# padrão do supabase_admin, que só a Supabase pode mudar. As do postgres voltam do backup.
pg_restore -l "$PASTA/banco.dump" \
    | grep -vE '^[0-9]+; [0-9]+ [0-9]+ (SCHEMA - public|COMMENT - SCHEMA public|ACL - SCHEMA public) |DEFAULT ACL .* supabase_admin$' > "$TMP/itens"
pg_restore -f "$TMP/logins.sql" --data-only --no-owner "$PASTA/logins.dump"
pg_restore -f "$TMP/banco.sql" --no-owner -L "$TMP/itens" "$PASTA/banco.dump"

echo "Restaurando..."
# Tudo ou nada: qualquer erro desfaz a restauração inteira.
psql -Xq -v ON_ERROR_STOP=1 --single-transaction -o /dev/null \
    -f "$PASTA/extensoes.sql" -f /app/limpar.sql \
    -f "$TMP/logins.sql" -f "$TMP/banco.sql" -f "$PASTA/gatilhos.sql" \
    || { echo "A restauração falhou e foi desfeita: o destino continua como estava." >&2; exit 1; }
psql -Xq -c "notify pgrst, 'reload schema'"

echo "Conferindo a quantidade de linhas..."
{
    echo "tabela,linhas"
    psql -XqAt -f /app/lista_tabelas.sql | while IFS= read -r t; do
        echo "$t,$(psql -XqAt -v t="$t" <<<'select count(*) from public.:"t";')"
    done
    echo "logins,$(psql -XqAt -c 'select count(*) from auth.users')"
} > "$TMP/contagem.csv"
if diff "$PASTA/contagem.csv" "$TMP/contagem.csv"; then
    cat "$TMP/contagem.csv"
    echo "RESTAURAÇÃO CONCLUÍDA: todas as tabelas têm a mesma quantidade de linhas do backup."
else
    echo "Restaurado, mas as contagens acima estão diferentes. Confira antes de usar o app." >&2
    exit 1
fi
