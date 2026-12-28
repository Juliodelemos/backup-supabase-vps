-- Esvazia o esquema public (menos o que é de extensões) e os logins, antes de restaurar.
-- Roda na mesma transação da restauração: se algo falhar, nada disto vale.
do $$
declare r record;
begin
    for r in
        select format('drop %s if exists public.%I cascade',
                      case c.relkind when 'v' then 'view' when 'm' then 'materialized view'
                                     when 'S' then 'sequence' else 'table' end, c.relname) as cmd
        from pg_class c
        where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm', 'S')
          and not exists (select 1 from pg_depend d where d.classid = 'pg_class'::regclass
                          and d.objid = c.oid and d.deptype in ('e', 'i'))
        order by c.relkind = 'S'
    loop execute r.cmd; end loop;

    -- Apagar a função leva junto o gatilho dela em auth.users.
    for r in
        select format('drop routine if exists %s cascade', p.oid::regprocedure) as cmd
        from pg_proc p
        where p.pronamespace = 'public'::regnamespace
          and not exists (select 1 from pg_depend d where d.classid = 'pg_proc'::regclass
                          and d.objid = p.oid and d.deptype = 'e')
    loop execute r.cmd; end loop;

    for r in
        select format('drop type if exists public.%I cascade', t.typname) as cmd
        from pg_type t
        where t.typnamespace = 'public'::regnamespace and t.typtype in ('e', 'd', 'r')
          and not exists (select 1 from pg_depend d where d.classid = 'pg_type'::regclass
                          and d.objid = t.oid and d.deptype = 'e')
    loop execute r.cmd; end loop;
end $$;
delete from auth.users;

-- O Supabase dá a todo objeto novo acesso para "anon" (qualquer visitante). Sem desligar
-- isto, as funções voltariam abertas para quem não fez login. O backup traz as
-- permissões certas de cada objeto e, no fim, o padrão do postgres de volta.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated, service_role;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated, service_role;
