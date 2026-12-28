-- Cria o usuário "backup_vps", que só consegue LER o banco.
-- É ele que fica na VPS: mesmo que a senha vaze, ninguém altera nem apaga dados com ela.
-- Rode no SQL Editor do Supabase, primeiro no projeto de TESTE e depois no de PRODUÇÃO.
-- O configurar.sh mostra este texto já com a senha preenchida. Pode rodar de novo para trocá-la.
do $$
declare
    v_senha text := 'TROQUE_AQUI';
begin
    if v_senha !~ '^[A-Za-z0-9]{24,}$' then
        raise exception 'Rode o configurar.sh na VPS: ele preenche a senha neste texto.';
    end if;
    if not exists (select 1 from pg_roles where rolname = 'backup_vps') then
        create role backup_vps;
    end if;
    -- bypassrls: sem isso a cópia viria vazia, porque a RLS esconde as linhas.
    execute format('alter role backup_vps login bypassrls password %L', v_senha);
    grant pg_read_all_data to backup_vps;
    alter role backup_vps set default_transaction_read_only = on;
end $$;

select rolname as usuario, rolcanlogin as entra, rolbypassrls as le_tudo,
       pg_has_role('backup_vps', 'pg_read_all_data', 'member') as so_leitura
from pg_roles where rolname = 'backup_vps';
