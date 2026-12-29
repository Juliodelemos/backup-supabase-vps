# Backup automático na VPS: passo a passo

O que você vai ter: todo dia às 3h30 (Brasília) a VPS copia o banco inteiro, guarda numa pasta com data e hora e apaga as cópias com mais de 30 dias. Se um dia falhar, ou se a VPS estiver desligada, você recebe um e-mail.

A VPS usa um usuário do banco que **só lê**. Mesmo que alguém descubra essa senha, não consegue alterar nem apagar seus dados. Ela fica só na VPS.

> **Cuidado:** as cópias têm os dados reais do seu app, sem senha para abrir. Não copie a pasta `backups` para lugares compartilhados e nunca para o GitHub.

Você vai instalar primeiro apontando para o projeto de **teste** e, com tudo certo, trocar para a **produção**. Os comandos servem para VPS com Ubuntu ou Debian. Onde aparece `IP_DA_VPS`, use o endereço da sua.

## 1. Criar o aviso por e-mail

1. Crie uma conta gratuita em <https://healthchecks.io>.
2. Crie um "check" com o nome `Backup`.
3. Em **Schedule**, coloque **Period: 1 day** e **Grace Time: 2 hours**.
4. Na lista de checks, confira a coluna **Integrations**: o `@` do seu check precisa estar **azul**. Se estiver cinza, clique nele. Cinza quer dizer que o e-mail está desligado.
5. Copie o endereço do check (começa com `https://hc-ping.com/`). Você vai usá-lo no passo 4.

A VPS só manda para lá "deu certo" ou "falhou". Nenhum dado do banco sai por esse caminho.

## 2. Mandar os arquivos para a VPS

Baixe este repositório em **Code > Download ZIP** e extraia. Abra o PowerShell (ou o Terminal, no Mac e no Linux) dentro da pasta extraída, onde aparece a pasta `backup-vps`, e rode:

```
scp -r backup-vps root@IP_DA_VPS:/opt/
```

**Se o `scp` recusar a senha**, dá para fazer sem ele. Abra o terminal da VPS pelo painel da empresa onde você a contratou e baixe os arquivos direto do GitHub:

```
cd /opt && curl -fsSL https://github.com/Juliodelemos/backup-supabase-vps/archive/refs/heads/main.tar.gz | tar xz && mv backup-supabase-vps-main/backup-vps .
```

## 3. Entrar na VPS e conferir o Docker

```
ssh root@IP_DA_VPS
docker compose version
```

Se aparecer um número de versão, siga em frente. Se disser que o comando não existe, instale:

```
curl -fsSL https://get.docker.com | sh
```

## 4. Configurar com o projeto de teste

```
cd /opt/backup-vps
bash configurar.sh
```

Ele pergunta três coisas:

- **Host** e **User**: no Supabase, abra o projeto de **teste**, clique em **Connect**, depois em **Direct**, e escolha **Session pooler**. O Host é o pedaço entre o `@` e o `:5432`.
- **Endereço de aviso**: o do passo 1.

No fim aparece um texto em SQL. Copie tudo entre as duas linhas tracejadas, cole no **SQL Editor** do mesmo projeto e clique em **Run**. O resultado deve mostrar `backup_vps` com as três colunas em `true`. Depois apague esse texto do SQL Editor, porque ele tem a senha.

## 5. Ligar

```
docker compose up -d
docker compose logs -f
```

Em cerca de um minuto deve aparecer `Backup pronto` e `Próximo backup`. Aperte `Ctrl+C` para sair (o backup continua ligado). No Healthchecks.io o check fica verde.

## 6. Testar a restauração, no projeto de teste

Siga a parte **Restaurar**, mais abaixo, usando o projeto de **teste** como destino. No fim deve aparecer `RESTAURAÇÃO CONCLUÍDA`. Abra o app de teste e confira que os dados de teste estão lá.

## 7. Trocar para a produção

1. Desligue e apague as cópias do teste, para não misturar com as da produção:

   ```
   docker compose down
   rm -rf /opt/backup-vps/backups
   ```

2. Repita os passos 4 e 5, agora com o projeto de **produção**. Em "Endereço de aviso", só aperte Enter.

Pronto. A partir daqui não precisa fazer nada.

## No dia a dia

Sempre comece com `cd /opt/backup-vps`.

| Quero... | Comando |
|---|---|
| Fazer um backup agora (antes de rodar um script na produção) | `docker compose exec backup bash /app/backup.sh` |
| Ver as cópias guardadas | `ls backups` |
| Ver o que aconteceu | `docker compose logs --tail 30` |
| Mudar a hora ou os dias | `nano .env`, e depois `docker compose up -d` |

Dentro de cada cópia, a pasta `tabelas` tem cada tabela em CSV (abre no Excel) e JSON. O `contagem.csv` diz quantas linhas cada uma tinha.

**Chegou e-mail de falha?** Rode `docker compose logs --tail 30` para ver o motivo. Se for pedir ajuda a alguém, mostre essa saída, mas nunca o conteúdo do `.env`. As cópias antigas continuam guardadas: elas só são apagadas depois de um backup que deu certo.

## Restaurar

Restaurar **troca todos os dados e logins** do projeto de destino pelos da cópia. Na produção, só faça isso num problema de verdade. Nunca restaure uma cópia da produção no projeto de teste: o teste não deve ter dados reais.

Você vai precisar da senha do banco do projeto de destino. Se não lembrar, crie outra no Supabase, em **Connect > Reset database password**.

```
cd /opt/backup-vps
docker compose run --rm backup /app/restaurar.sh
```

Ele pergunta qual cópia usar, o destino (Host, User e senha) e pede para digitar o código do projeto, como confirmação. Antes de mexer, guarda uma cópia de como o destino está, numa pasta `antes-de-restaurar_...`. Se algo der errado no meio, tudo é desfeito e o destino fica como estava.

Depois de restaurar, todos precisam entrar de novo no app, com a mesma senha de antes.

As pastas `antes-de-restaurar_...` não são apagadas sozinhas. Quando não precisar mais, apague com `rm -rf backups/antes-de-restaurar_*`.

### Se for um projeto Supabase novo

A cópia traz as tabelas, os dados, as regras de acesso e os logins. Ficam de fora e precisam ser refeitos:

- as Edge Functions e os segredos delas;
- as tarefas agendadas (`pg_cron`) e os segredos do Vault;
- os arquivos do Storage;
- as configurações de login do painel;
- os endereços e as chaves do Supabase usados pelo seu app.
