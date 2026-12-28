#!/usr/bin/env bash
# Fica ligado na VPS e chama o backup.sh todo dia na HORA_BACKUP (Brasília).
set -uo pipefail
HORA="${HORA_BACKUP:-03:30}"
ESPERA="${ESPERA_ENTRE_TENTATIVAS:-600}"
[[ "$HORA" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || { echo "HORA_BACKUP deve ser como 03:30." >&2; exit 2; }

avisa() { # $1 = "" (deu certo) ou "/fail" (falhou). Não manda nenhum dado do banco.
    if [ -z "${AVISO_URL:-}" ]; then
        echo "ATENÇÃO: AVISO_URL está vazio no .env; ninguém será avisado se o backup falhar."
        return 0
    fi
    local i
    for i in 1 2 3; do
        wget -q -T 20 -O /dev/null "${AVISO_URL%/}$1" && return 0
        sleep 5
    done
    echo "Não consegui falar com o serviço de aviso."
}

roda() {
    local i
    for i in 1 2 3; do
        if bash /app/backup.sh; then avisa ""; return 0; fi
        echo "Tentativa $i de 3 falhou."
        [ "$i" -lt 3 ] && sleep "$ESPERA"
    done
    echo "O BACKUP DE HOJE FALHOU. As cópias anteriores continuam guardadas."
    avisa /fail
}

echo "Agenda ligada: backup todo dia às $HORA (Brasília)."
# Ao ligar (instalação ou VPS reiniciada), faz um backup se não houver nenhum nas últimas 24h.
ontem="$(date -d "@$(($(date +%s) - 86400))" +%Y-%m-%d_%H-%M-%S)"
ultimo="$(ls /backups | grep -E '^20[0-9]{2}-[0-9]{2}-[0-9]{2}_' | tail -1)"
if [[ -z "$ultimo" || "$ultimo" < "$ontem" ]]; then roda; fi

while true; do
    agora="$(date +%s)"
    proximo="$(date -d "$(date +%Y-%m-%d) $HORA" +%s)"
    [ "$proximo" -le "$agora" ] && proximo=$((proximo + 86400))
    echo "Próximo backup: $(date -d "@$proximo" '+%d/%m/%Y %H:%M')"
    sleep $((proximo - agora))
    roda
done
