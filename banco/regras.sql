-- Regras de acesso: ninguém fala com o banco sem passar pelo servidor, que confere o login.
-- gestao_rest: só o PostgREST entra com ele. gestao_equipe: quem fez login. gestao_servidor: login e contas.
create schema if not exists privado;
create table if not exists privado.senhas (user_id uuid primary key references public.admin_users(id) on delete cascade, resumo text not null, trocada_em timestamptz not null default now());
alter table public.admin_users drop column if exists password_hash, drop column if exists senha;
alter table public.admin_users add column if not exists versao integer not null default 1;

create or replace function public.eu() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claims', true)::json->>'sub','')::uuid $$;
create or replace function public.pode(p text) returns boolean language sql stable security definer set search_path = public as $$
  select exists(select 1 from admin_users u where u.id = eu() and u.is_active and (u.role = 'admin' or exists(select 1 from role_permissions r where r.role_id = u.role and r.permission_id = p and r.granted))) $$;

-- Ninguém muda o próprio cargo, nem se reativa: só quem edita usuários.
create or replace function public.guarda_usuario() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claims', true)::json->>'role' = 'gestao_equipe' and not pode('users_edit')
     and (new.role, new.is_active, new.ativo, new.versao, new.id, new.login_count) is distinct from (old.role, old.is_active, old.ativo, old.versao, old.id, old.login_count) then
    raise exception 'Só quem administra usuários muda cargo ou situação.';
  end if;
  if (old.role = 'admin' and old.is_active) and not (new.role = 'admin' and new.is_active)
     and not exists(select 1 from admin_users where role = 'admin' and is_active and id <> old.id) then
    raise exception 'O sistema precisa de pelo menos um administrador ativo.';
  end if;
  return new;
end $$;
drop trigger if exists guarda_usuario on public.admin_users;
create trigger guarda_usuario before update on public.admin_users for each row execute function public.guarda_usuario();

-- Só o servidor chama estas quatro.
create or replace function public.srv_credencial(p_login text) returns table(id uuid, email text, username text, name text, role text, avatar_url text, versao int, resumo text) language sql stable security definer set search_path = public as $$
  select u.id, u.email, u.username, u.name, u.role, u.avatar_url, u.versao, s.resumo from admin_users u join privado.senhas s on s.user_id = u.id
  where u.is_active and (lower(u.email) = lower(p_login) or lower(u.username) = lower(p_login)) limit 1 $$;
create or replace function public.srv_conta(p_id uuid) returns table(id uuid, email text, username text, name text, role text, avatar_url text, versao int, resumo text) language sql stable security definer set search_path = public as $$
  select u.id, u.email, u.username, u.name, u.role, u.avatar_url, u.versao, s.resumo from admin_users u left join privado.senhas s on s.user_id = u.id where u.is_active and u.id = p_id $$;
create or replace function public.srv_senha(p_id uuid, p_resumo text) returns void language sql security definer set search_path = public as $$
  insert into privado.senhas(user_id, resumo) values (p_id, p_resumo) on conflict (user_id) do update set resumo = excluded.resumo, trocada_em = now();
  update admin_users set versao = versao + 1 where id = p_id; $$;
create or replace function public.srv_entrou(p_id uuid) returns void language sql security definer set search_path = public as $$
  update admin_users set last_login = now(), last_login_at = now(), login_count = coalesce(login_count, 0) + 1 where id = p_id $$;

create or replace function public.list_tables() returns table(table_name text) language sql stable security definer set search_path = public as $$
  select c.relname::text from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and pode('settings_manage') order by 1 $$;
create or replace function public.get_table_columns_meta(tbl text) returns table(column_name text, data_type text, is_nullable text) language sql stable security definer set search_path = public as $$
  select i.column_name::text, i.data_type::text, i.is_nullable::text from information_schema.columns i where i.table_schema = 'public' and i.table_name = tbl and pode('settings_manage') order by i.ordinal_position $$;
create or replace function public.get_table_columns(tbl text) returns table(column_name text) language sql stable security definer set search_path = public as $$
  select c.column_name from get_table_columns_meta(tbl) c $$;
create or replace function public.get_database_size() returns bigint language sql stable security definer set search_path = public as $$ select case when pode('settings_manage') then pg_database_size(current_database()) end $$;
create or replace function public.increment_api_key_requests(key_id uuid) returns void language sql security definer set search_path = public as $$
  update api_keys set request_count = request_count + 1, last_used = now() where id = key_id and pode('settings_manage') $$;
drop function if exists public.get_connection_stats(); drop function if exists public.get_project_info();

-- As visões respeitam a permissão de quem consulta.
do $$ declare v text; begin foreach v in array array['vw_active_employees_summary','vw_garcom_performance','vw_monthly_payment_analysis','vw_pending_payments'] loop execute format('alter view public.%I set (security_invoker = true)', v); end loop; end $$;
-- Os dois gatilhos chamavam um ao outro sem fim (stack depth limit exceeded): agora só disparam para a gravação que veio de fora.
drop trigger if exists trigger_sync_financial_to_payments on public.financial_data;
create trigger trigger_sync_financial_to_payments after insert or update on public.financial_data for each row when (pg_trigger_depth() = 0) execute function public.sync_financial_to_employee_payments();
drop trigger if exists trigger_sync_summary_to_financial on public.daily_financial_summary;
create trigger trigger_sync_summary_to_financial after insert or update on public.daily_financial_summary for each row when (pg_trigger_depth() = 0) execute function public.sync_daily_financial_summary_to_financial();
-- Gatilhos que gravam em outra tabela rodam com o dono; a permissão já foi conferida na tabela de entrada.
alter function public.sync_financial_to_employee_payments() security definer set search_path = public;
alter function public.sync_daily_financial_summary_to_financial() security definer set search_path = public;

do $$ declare t record; begin
  for t in select policyname, tablename from pg_policies where schemaname = 'public' loop execute format('drop policy %I on public.%I', t.policyname, t.tablename); end loop;
  for t in select relname from pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' loop execute format('alter table public.%I enable row level security', t.relname); end loop;
end $$;
create or replace function pg_temp.regra(tabelas text[], ver text, criar text, mudar text, apagar text) returns void language plpgsql as $$
declare t text; begin foreach t in array tabelas loop
  if ver <> '' then execute format('create policy ver on public.%I for select to gestao_equipe using (%s)', t, ver); end if;
  if criar <> '' then execute format('create policy criar on public.%I for insert to gestao_equipe with check (%s)', t, criar); end if;
  if mudar <> '' then execute format('create policy mudar on public.%I for update to gestao_equipe using (%s) with check (%s)', t, mudar, mudar); end if;
  if apagar <> '' then execute format('create policy apagar on public.%I for delete to gestao_equipe using (%s)', t, apagar); end if;
end loop; end $$;
select pg_temp.regra(array['produtos','categorias','suppliers','menu_items','menu_item_ingredientes','menu_diario','planejamento_semanal'], 'pode(''inventory_view'')', 'pode(''inventory_create'')', 'pode(''inventory_edit'')', 'pode(''inventory_delete'')');
select pg_temp.regra(array['movements'], 'pode(''inventory_view'')', 'pode(''inventory_edit'')', '', '');
select pg_temp.regra(array['financial_data','daily_financial_summary','employees','banks','employee_bank_accounts','salary_configs','daily_payments','employee_attendance','employee_performance_metrics'], 'pode(''financial_view'')', 'pode(''financial_view'')', 'pode(''financial_view'')', 'pode(''financial_view'')');
select pg_temp.regra(array['payment_audit_log'], 'pode(''financial_view'')', 'pode(''financial_view'')', '', '');
select pg_temp.regra(array['reports'], 'pode(''reports_view'')', 'pode(''reports_view'')', '', 'pode(''reports_view'')');
select pg_temp.regra(array['logs'], 'pode(''users_view'')', 'user_id is null or user_id = eu()', '', 'pode(''backup_manage'')');
select pg_temp.regra(array['app_settings'], 'user_id = eu()', 'user_id = eu()', 'user_id = eu()', 'user_id = eu()');
select pg_temp.regra(array['admin_users'], 'id = eu() or pode(''users_view'')', '', 'id = eu() or pode(''users_edit'')', 'id <> eu() and pode(''users_delete'')');
select pg_temp.regra(array['user_roles','permissions','role_permissions'], 'true', 'pode(''users_edit'')', 'pode(''users_edit'')', 'pode(''users_edit'')');
select pg_temp.regra(array['api_keys','api_metrics','api_requests'], 'pode(''settings_manage'')', 'pode(''settings_manage'')', 'pode(''settings_manage'')', 'pode(''settings_manage'')');
select pg_temp.regra(array['system_alerts'], 'pode(''inventory_view'')', 'pode(''inventory_view'')', 'pode(''inventory_view'')', 'pode(''settings_manage'')');
create or replace function public.participo(c uuid) returns boolean language sql stable security definer set search_path = public as $$ select pode('users_view') or exists(select 1 from support_participants p where p.conversation_id = c and p.user_id = eu()) $$;
-- a conversa nasce antes dos participantes: por alguns segundos, ainda sem ninguém, ela é visível para quem a criou
select pg_temp.regra(array['support_conversations'], 'participo(id) or not exists (select 1 from support_participants p where p.conversation_id = id)', 'true', 'participo(id)', 'participo(id)');
select pg_temp.regra(array['support_participants'], 'participo(conversation_id)', 'user_id = eu() or participo(conversation_id)', '', '');
select pg_temp.regra(array['support_messages'], 'participo(conversation_id)', 'participo(conversation_id) and sender_id = eu()', '', '');

revoke all on all functions in schema public from public, anon, authenticated;
revoke all on all tables in schema public from anon, authenticated, public;
grant usage on schema public to gestao_equipe, gestao_servidor;
grant select, insert, update, delete on all tables in schema public to gestao_equipe;
revoke insert on public.admin_users from gestao_equipe;
grant usage on all sequences in schema public to gestao_equipe;
grant execute on function public.eu(), public.pode(text), public.participo(uuid), public.list_tables(), public.get_table_columns_meta(text), public.get_table_columns(text), public.get_database_size(), public.increment_api_key_requests(uuid) to gestao_equipe;
grant execute on function public.srv_credencial(text), public.srv_conta(uuid), public.srv_senha(uuid, text), public.srv_entrou(uuid) to gestao_servidor;
grant select, insert on public.admin_users to gestao_servidor;
create policy servidor on public.admin_users for all to gestao_servidor using (true) with check (true);

-- O endereço e o autor do registro vêm do servidor, não do navegador.
create or replace function public.log_de_quem() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if current_setting('request.jwt.claims', true)::json->>'role' = 'gestao_equipe' then
    new.user_id := eu(); new.ip_address := nullif(current_setting('request.headers', true)::json->>'x-ip','')::inet;
    new.username := coalesce((select username from admin_users where id = eu()), new.username);
  end if; return new;
exception when invalid_text_representation then new.ip_address := null; return new; end $$;
revoke all on function public.log_de_quem() from public;
drop trigger if exists log_de_quem on public.logs;
create trigger log_de_quem before insert on public.logs for each row execute function public.log_de_quem();

-- A API não compara duas colunas: a comparação já vem pronta.
alter table public.produtos add column if not exists abaixo_minimo boolean generated always as (coalesce(current_stock, 0) <= coalesce(min_stock, 0)) stored;

alter table public.produtos add column if not exists acima_maximo boolean generated always as (coalesce(max_stock, 0) > 0 and coalesce(current_stock, 0) > max_stock) stored;

-- Toda mudança de saldo vira movimentação, e toda movimentação lançada direto muda o saldo.
create or replace function public.saldo_vira_movimento() returns trigger language plpgsql security definer set search_path = public as $$
declare antes integer := case when tg_op = 'INSERT' then 0 else coalesce(old.current_stock, 0) end; depois integer := coalesce(new.current_stock, 0);
begin
  if antes <> depois then
    insert into movements (product_id, type, quantity, previous_stock, new_stock, created_by) values (new.id, case when depois > antes then 'in' else 'out' end, abs(depois - antes), antes, depois, eu());
  end if; return new;
end $$;
create or replace function public.movimento_muda_saldo() returns trigger language plpgsql security definer set search_path = public as $$
declare atual integer;
begin
  if new.type not in ('in', 'out') or new.quantity <= 0 then raise exception 'Movimentação precisa ser in ou out, com quantidade maior que zero.' using errcode = '23514'; end if;
  select coalesce(current_stock, 0) into atual from produtos where id = new.product_id for update;
  new.previous_stock := atual; new.new_stock := atual + case when new.type = 'in' then new.quantity else -new.quantity end; new.created_by := coalesce(eu(), new.created_by);
  if new.new_stock < 0 then raise exception 'Estoque insuficiente.' using errcode = '23514'; end if;
  update produtos set current_stock = new.new_stock, updated_at = now() where id = new.product_id; return new;
end $$;
revoke all on function public.saldo_vira_movimento(), public.movimento_muda_saldo() from public;
drop trigger if exists saldo_vira_movimento on public.produtos;
create trigger saldo_vira_movimento after insert or update of current_stock on public.produtos for each row when (pg_trigger_depth() = 0) execute function public.saldo_vira_movimento();
drop trigger if exists movimento_muda_saldo on public.movements;
create trigger movimento_muda_saldo before insert on public.movements for each row when (pg_trigger_depth() = 0) execute function public.movimento_muda_saldo();
