#!/usr/bin/env bash
# Pergunta os dados do projeto Supabase, cria a senha do usuário de leitura e grava o .env.
# Rode de novo para trocar do projeto de teste para o de produção, ou para trocar a senha.
set -euo pipefail
cd "$(dirname "$0")"
umask 077

echo "No Supabase, abra o projeto, clique em Connect e escolha Session pooler."
read -rp "Host (termina em pooler.supabase.com): " HOST
read -rp "User (postgres.codigo-do-projeto): " USUARIO
[[ "$HOST" =~ ^[a-z0-9.-]+\.pooler\.supabase\.com$ ]] || { echo "Esse Host não parece certo. Nada foi gravado." >&2; exit 2; }
[[ "$USUARIO" =~ ^postgres\.([a-z0-9]{20})$ ]] || { echo "Esse User não parece certo. Nada foi gravado." >&2; exit 2; }
PROJETO="${BASH_REMATCH[1]}"

AVISO_ATUAL="$(sed -n 's/^AVISO_URL=//p' .env 2>/dev/null || true)"
read -rp "Endereço de aviso do Healthchecks.io [Enter = ${AVISO_ATUAL:-deixar vazio}]: " AVISO
AVISO="${AVISO:-$AVISO_ATUAL}"
[[ -z "$AVISO" || "$AVISO" =~ ^https://[A-Za-z0-9./_-]+$ ]] || { echo "O endereço de aviso deve começar com https://. Nada foi gravado." >&2; exit 2; }

SENHA="$(od -An -tx1 -N24 /dev/urandom | tr -d ' \n')"
sed -e "s|^PGHOST=.*|PGHOST=$HOST|" -e "s|^PGUSER=.*|PGUSER=backup_vps.$PROJETO|" \
    -e "s|^PGPASSWORD=.*|PGPASSWORD=$SENHA|" -e "s|^AVISO_URL=.*|AVISO_URL=$AVISO|" .env.example > .env.novo
mv .env.novo .env

echo
echo "Configuração gravada. Agora copie TUDO entre as linhas abaixo, cole no"
echo "SQL Editor do projeto $PROJETO e clique em Run:"
echo "----------------------------------------------------------------"
sed "s/'TROQUE_AQUI'/'$SENHA'/" scripts/criar_usuario.sql
echo "----------------------------------------------------------------"
