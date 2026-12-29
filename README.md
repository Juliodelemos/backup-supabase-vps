# Backup automático do Supabase numa VPS

Copia o banco de um projeto Supabase todo dia, guarda as cópias numa VPS sua, apaga as antigas, avisa por e-mail quando algo falha e restaura quando você precisar. Roda em Docker, com a imagem oficial do PostgreSQL 17.

Estes são os arquivos do capítulo sobre backup do livro **Execução Ágil de Projetos assistidos por IA**.

## Como usar

O passo a passo está em [`backup-vps/GUIA.md`](backup-vps/GUIA.md). Comece sempre por um projeto de **teste**, restaure uma cópia nele e só depois aponte para a produção.

Você vai precisar de uma VPS com Ubuntu ou Debian, de um projeto Supabase com PostgreSQL 17 e de uma conta gratuita no [Healthchecks.io](https://healthchecks.io).

## O que há aqui

| Arquivo | Para que serve |
|---|---|
| `backup-vps/configurar.sh` | Faz as perguntas, sorteia a senha e grava o `.env` |
| `backup-vps/docker-compose.yml` | Liga o contêiner do backup |
| `backup-vps/scripts/criar_usuario.sql` | Cria no banco o usuário que só lê |
| `backup-vps/scripts/agenda.sh` | Chama o backup todo dia e manda o aviso |
| `backup-vps/scripts/backup.sh` | Faz a cópia e apaga as antigas |
| `backup-vps/scripts/restaurar.sh` | Restaura uma cópia, com confirmação |

## Limites

- Copia o esquema `public` e os logins (`auth.users` e `auth.identities`). Outros esquemas, Storage, Edge Functions e segredos ficam de fora.
- Restaurar troca **todos** os dados e logins do projeto de destino.
- As cópias não são criptografadas. Proteja o acesso à VPS.
- Testado em dezembro de 2026, com Ubuntu 24.04 e PostgreSQL 17: cópia automática e restauração completa num projeto Supabase de teste, com dados fictícios, a partir de uma VPS.

## Cuidado se você fizer um fork

Nunca envie ao GitHub o arquivo `.env` nem a pasta `backups`. O `.gitignore` já os ignora.

## Licença

[MIT](LICENSE): pode usar, copiar e adaptar, sem garantia.
