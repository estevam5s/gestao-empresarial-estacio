-- Versão 2 do banco. Pode rodar mais de uma vez. Roda com: set role gestao_estacio.
-- 1. Quantidade com vírgula (1,5 kg). As colunas calculadas são refeitas.
do $$ begin
  if (select data_type from information_schema.columns where table_schema='public' and table_name='produtos' and column_name='current_stock') = 'integer' then
    drop trigger if exists saldo_vira_movimento on public.produtos;
    alter table public.produtos drop column abaixo_minimo, drop column acima_maximo;
    alter table public.produtos alter current_stock type numeric(14,3), alter min_stock type numeric(14,3), alter max_stock type numeric(14,3), alter estoque_atual type numeric(14,3), alter estoque_minimo type numeric(14,3);
    alter table public.movements alter quantity type numeric(14,3), alter previous_stock type numeric(14,3), alter new_stock type numeric(14,3);
    alter table public.produtos add column abaixo_minimo boolean generated always as (coalesce(current_stock,0) <= 0 or (coalesce(min_stock,0) > 0 and current_stock <= min_stock)) stored,
      add column acima_maximo boolean generated always as (coalesce(max_stock,0) > 0 and coalesce(current_stock,0) > max_stock) stored;
  end if;
end $$;
alter table public.produtos add column if not exists fornecedor_id uuid references public.suppliers(id) on delete set null;
do $$ begin
  if not exists(select 1 from pg_constraint where conname='estoque_nao_negativo') then alter table public.produtos add constraint estoque_nao_negativo check (current_stock >= 0 and min_stock >= 0 and preco >= 0 and coalesce(custo,0) >= 0); end if;
  if not exists(select 1 from pg_constraint where conname='dia_certo') then alter table public.financial_data add constraint dia_certo check (full_day ~ '^\d{2}/\d{2}/\d{4}$'), add constraint valores check (total >= 0 and amount >= 0); end if;
end $$;
create index if not exists movements_produto on public.movements(product_id, created_at desc);
create index if not exists movements_quando on public.movements(created_at desc);
create index if not exists logs_quando on public.logs(created_at desc);

-- 2. Excluir uma conta guarda o que ela fez, sem o vínculo. Excluir um prato leva a receita junto.
do $$ declare r record; begin
  for r in select c.conname, c.conrelid::regclass t, a.attname col from pg_constraint c join pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
    where c.contype='f' and c.confrelid='public.admin_users'::regclass and c.confdeltype='a' and c.connamespace='public'::regnamespace and not a.attnotnull loop
    execute format('alter table %s drop constraint %I, add constraint %I foreign key (%I) references public.admin_users(id) on delete set null', r.t, r.conname, r.conname, r.col); end loop;
  for r in select c.conname, c.conrelid::regclass t, a.attname col, c.confrelid::regclass alvo from pg_constraint c join pg_attribute a on a.attrelid=c.conrelid and a.attnum=c.conkey[1]
    where c.contype='f' and c.confdeltype='a' and c.conrelid in ('public.menu_item_ingredientes'::regclass,'public.menu_diario'::regclass,'public.api_requests'::regclass,'public.api_metrics'::regclass) loop
    execute format('alter table %s drop constraint %I, add constraint %I foreign key (%I) references %s(id) on delete cascade', r.t, r.conname, r.conname, r.col, r.alvo); end loop;
end $$;

-- 3. Toda mudança de saldo vira movimentação, com tipo (entrada, saída, venda), valor e observação.
create or replace function public.saldo_vira_movimento() returns trigger language plpgsql security definer set search_path = public as $$
declare antes numeric := case when tg_op='INSERT' then 0 else coalesce(old.current_stock,0) end; dif numeric := coalesce(new.current_stock,0) - antes; tipo text; unit numeric;
begin
  if dif = 0 then return new; end if;
  tipo := coalesce(nullif(current_setting('gestao.tipo', true), ''), case when dif > 0 then 'in' else 'out' end);
  unit := case when tipo='sale' then new.preco else coalesce(new.custo,0) end;
  insert into movements (product_id, type, quantity, previous_stock, new_stock, unit_cost, total_cost, notes, created_by)
  values (new.id, tipo, abs(dif), antes, new.current_stock, unit, round(abs(dif)*unit,2),
    coalesce(nullif(current_setting('gestao.nota', true), ''), case when tg_op='INSERT' then 'Estoque inicial' when coalesce(current_setting('gestao.tipo', true), '')='' then 'Ajuste no cadastro' end), eu());
  return new;
end $$;
drop trigger if exists saldo_vira_movimento on public.produtos;
create trigger saldo_vira_movimento after insert or update of current_stock on public.produtos for each row when (pg_trigger_depth() = 0) execute function public.saldo_vira_movimento();
create or replace function public.movimento_muda_saldo() returns trigger language plpgsql security definer set search_path = public as $$
declare p produtos;
begin
  if current_setting('gestao.dentro', true) = 'sim' then return new; end if;
  if new.type not in ('in','out','sale') or new.quantity <= 0 then raise exception 'A movimentação precisa ser entrada, saída ou venda, com quantidade maior que zero.' using errcode='23514'; end if;
  select * into p from produtos where id = new.product_id for update;
  if not found then raise exception 'Produto não encontrado.' using errcode='23503'; end if;
  new.previous_stock := p.current_stock; new.new_stock := p.current_stock + case when new.type='in' then new.quantity else -new.quantity end;
  if new.new_stock < 0 then raise exception 'Só há % em estoque.', replace(trim_scale(p.current_stock)::text,'.',',') using errcode='P0001'; end if;
  new.unit_cost := case when new.type='sale' then p.preco else coalesce(p.custo,0) end; new.total_cost := round(new.quantity*new.unit_cost,2); new.created_by := coalesce(eu(), new.created_by); new.created_at := now();
  update produtos set current_stock = new.new_stock, updated_at = now() where id = new.product_id; return new;
end $$;
create or replace function public.movimentar(produto uuid, tipo text, quantidade numeric, nota text default null) returns public.produtos language plpgsql set search_path = public as $$
declare p produtos;
begin
  if quantidade is null or quantidade <= 0 then raise exception 'Informe uma quantidade maior que zero.'; end if;
  if tipo not in ('in','out','sale') then raise exception 'Tipo de movimentação desconhecido.'; end if;
  if not pode('inventory_edit') then raise exception 'Sua conta não pode mexer no estoque.' using errcode='42501'; end if;
  insert into movements (product_id, type, quantity, notes) values (produto, tipo, quantidade, nullif(left(nota,300),''));
  select * into p from produtos where id = produto; return p;
end $$;

-- 4. O custo do prato é a soma dos ingredientes.
create or replace function public.custo_prato() returns trigger language plpgsql security definer set search_path = public as $$
begin
  update menu_items m set custo_ingredientes = c.custo from (select i.menu_item_id id, round(sum(i.quantidade * coalesce(p.custo,0)),2) custo from menu_item_ingredientes i join produtos p on p.id = i.produto_id group by 1) c
  where c.id = m.id and m.custo_ingredientes is distinct from c.custo; return null;
end $$;
drop trigger if exists d_custo on public.menu_item_ingredientes; create trigger d_custo after insert or update or delete on public.menu_item_ingredientes for each statement execute function public.custo_prato();
drop trigger if exists d_custo on public.produtos; create trigger d_custo after update of custo on public.produtos for each statement execute function public.custo_prato();

-- 5. O dia lançado calcula o pagamento da equipe. O que já foi pago não muda mais.
CREATE OR REPLACE FUNCTION public.sync_financial_to_employee_payments()
RETURNS TRIGGER SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_date DATE;
    v_employee RECORD;
    v_config RECORD;
    v_base_salary DECIMAL(10, 2);
    v_garcom_count INTEGER;
    v_garcom_total DECIMAL(10, 2);
BEGIN
    v_date := TO_DATE(NEW.full_day, 'DD/MM/YYYY');

    SELECT COUNT(*) INTO v_garcom_count
    FROM public.employees
    WHERE position = 'garcom' AND status = 'ativo';

    IF v_garcom_count = 0 THEN
        v_garcom_count := 1;
    END IF;

    v_garcom_total := (NEW.total * 0.10) / v_garcom_count;

    FOR v_employee IN
        SELECT e.*, sc.calculation_type, sc.fixed_daily_amount,
               sc.percentage_rate, sc.min_daily_guarantee, sc.max_daily_limit
        FROM public.employees e
        LEFT JOIN public.salary_configs sc ON e.position = sc.position
        WHERE e.status = 'ativo' AND e.hire_date <= v_date
    LOOP
        IF v_employee.calculation_type = 'fixed' THEN
            v_base_salary := v_employee.fixed_daily_amount;

        ELSIF v_employee.calculation_type = 'percentage' THEN
            IF v_employee.position = 'garcom' THEN
                v_base_salary := v_garcom_total;
            ELSE
                v_base_salary := NEW.total * (v_employee.percentage_rate / 100);
            END IF;

            IF v_base_salary < v_employee.min_daily_guarantee THEN
                v_base_salary := v_employee.min_daily_guarantee;
            END IF;

        ELSIF v_employee.calculation_type = 'mixed' THEN
            v_base_salary := GREATEST(
                v_employee.fixed_daily_amount,
                NEW.total * (v_employee.percentage_rate / 100)
            );
        ELSE
            v_base_salary := 0;
        END IF;

        IF v_employee.max_daily_limit IS NOT NULL AND v_base_salary > v_employee.max_daily_limit THEN
            v_base_salary := v_employee.max_daily_limit;
        END IF;

        INSERT INTO public.daily_payments (
            employee_id,
            payment_date,
            daily_revenue,
            base_salary,
            bonus,
            deductions,
            final_amount,
            calculation_details,
            payment_status,
            created_at,
            updated_at
        ) VALUES (
            v_employee.id,
            v_date,
            NEW.total,
            v_base_salary,
            0,
            0,
            v_base_salary,
            jsonb_build_object(
                'position', v_employee.position,
                'calculation_type', v_employee.calculation_type,
                'daily_revenue', NEW.total,
                'garcom_count', v_garcom_count,
                'auto_calculated', true,
                'source', 'financial_data'
            ),
            'pendente',
            CURRENT_TIMESTAMP,
            CURRENT_TIMESTAMP
        )
        ON CONFLICT (employee_id, payment_date)
        DO UPDATE SET
            daily_revenue = EXCLUDED.daily_revenue,
            base_salary = EXCLUDED.base_salary,
            final_amount = GREATEST(0, EXCLUDED.base_salary + COALESCE(daily_payments.bonus,0) - COALESCE(daily_payments.deductions,0)),
            calculation_details = EXCLUDED.calculation_details,
            updated_at = CURRENT_TIMESTAMP
        WHERE daily_payments.payment_status = 'pendente';
    END LOOP;

    INSERT INTO public.daily_financial_summary (
        summary_date,
        total_revenue,
        total_employee_payments,
        total_garcom_percentage,
        num_active_employees,
        num_garcom_on_duty,
        calculation_details,
        synced_with_financial_data,
        financial_data_id,
        created_at,
        updated_at
    )
    SELECT
        v_date,
        NEW.total,
        COALESCE(SUM(dp.final_amount), 0),
        NEW.amount,
        (SELECT COUNT(*) FROM public.employees WHERE status = 'ativo'),
        v_garcom_count,
        jsonb_build_object(
            'auto_synced', true,
            'source', 'financial_data',
            'synced_at', CURRENT_TIMESTAMP
        ),
        true,
        NEW.id,
        CURRENT_TIMESTAMP,
        CURRENT_TIMESTAMP
    FROM public.daily_payments dp
    WHERE dp.payment_date = v_date
    ON CONFLICT (summary_date)
    DO UPDATE SET
        total_revenue = EXCLUDED.total_revenue,
        total_employee_payments = EXCLUDED.total_employee_payments,
        total_garcom_percentage = EXCLUDED.total_garcom_percentage,
        num_active_employees = EXCLUDED.num_active_employees,
        num_garcom_on_duty = EXCLUDED.num_garcom_on_duty,
        synced_with_financial_data = true,
        financial_data_id = NEW.id,
        updated_at = CURRENT_TIMESTAMP;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;
create or replace function public.desfaz_dia() returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from daily_payments where payment_date = to_date(old.full_day,'DD/MM/YYYY') and payment_status = 'pendente';
  delete from daily_financial_summary where summary_date = to_date(old.full_day,'DD/MM/YYYY'); return old;
end $$;
drop trigger if exists c_desfaz_dia on public.financial_data; create trigger c_desfaz_dia before delete on public.financial_data for each row execute function public.desfaz_dia();

-- 6. O histórico é escrito pelo banco: quem mudou, o que era e o que ficou.
create or replace function public.anota() returns trigger language plpgsql security definer set search_path = public as $$
declare n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end; v jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end; d jsonb;
begin
  if eu() is null then return null; end if;
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(k.key, jsonb_build_object('antes', v->k.key, 'depois', k.value)) into d from jsonb_each(n) k
      where k.value is distinct from v->k.key and k.key not in ('updated_at','login_count','last_login','last_login_at','versao','estoque_atual','estoque_minimo','abaixo_minimo','acima_maximo','key','request_count','last_used','current_stock');
    if d is null then return null; end if;
  else d := jsonb_build_object('nome', coalesce(coalesce(n,v)->>'nome', coalesce(n,v)->>'name', coalesce(n,v)->>'full_day', coalesce(n,v)->>'title', coalesce(n,v)->>'permission_id')); end if;
  insert into logs (user_id, action, resource, resource_id, details, category) values (eu(), case tg_op when 'INSERT' then 'criou' when 'UPDATE' then 'alterou' else 'excluiu' end, tg_table_name, coalesce(n,v)->>'id', d, 'crud');
  return null;
end $$;
do $$ declare t text; begin
  foreach t in array array['produtos','categorias','suppliers','menu_items','financial_data','employees','employee_bank_accounts','salary_configs','admin_users','role_permissions','api_keys','system_alerts'] loop
    execute format('drop trigger if exists z_anota on public.%I; create trigger z_anota after insert or update or delete on public.%I for each row execute function public.anota()', t, t); end loop; end $$;
-- Autor, endereço e nome saem do servidor. A tela não escreve no histórico.
create or replace function public.log_de_quem() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if eu() is not null then new.user_id := eu(); new.username := coalesce((select coalesce(nullif(name,''), email) from admin_users where id = eu()), new.username); end if;
  begin new.ip_address := nullif(current_setting('request.headers', true)::json->>'x-ip','')::inet; exception when others then new.ip_address := null; end;
  return new;
end $$;
drop policy if exists criar on public.logs; drop policy if exists apagar on public.logs; drop policy if exists ver on public.logs;
create policy ver on public.logs for select to gestao_equipe using (user_id = eu() or pode('users_view'));
create or replace function public.srv_log(p_id uuid, p_acao text, p_onde text, p_detalhe jsonb) returns void language sql security definer set search_path = public as $$
  insert into logs (user_id, username, action, resource, details, category) select id, coalesce(nullif(name,''), email), p_acao, p_onde, coalesce(p_detalhe,'{}'), 'auth' from admin_users where id = p_id $$;

create or replace function public.srv_versao(p_id uuid) returns void language sql security definer set search_path = public as $$ update admin_users set versao = versao + 1 where id = p_id $$;
grant insert on public.api_keys to gestao_servidor;
drop policy if exists servidor on public.api_keys; create policy servidor on public.api_keys for insert to gestao_servidor with check (true);

-- 7. Ajustes do estabelecimento: uma linha só. Todos leem; muda quem pode configurar.
create table if not exists public.ajustes (id boolean primary key default true check (id), dados jsonb not null default '{}', updated_at timestamptz not null default now(), updated_by uuid references public.admin_users(id) on delete set null);
insert into public.ajustes default values on conflict do nothing;
alter table public.ajustes enable row level security;
drop policy if exists ver on public.ajustes; create policy ver on public.ajustes for select to gestao_equipe using (eu() is not null);
drop policy if exists mudar on public.ajustes; create policy mudar on public.ajustes for update to gestao_equipe using (pode('settings_manage')) with check (pode('settings_manage'));
grant select, update on public.ajustes to gestao_equipe;

-- 8. API de leitura: a chave fica guardada só como resumo.
alter table public.api_keys add column if not exists inicio text, add column if not exists created_by uuid references public.admin_users(id) on delete set null;
drop policy if exists criar on public.api_keys;
create or replace function public.srv_api(p_resumo text, p_recurso text, p_ip text) returns jsonb language plpgsql security definer set search_path = public as $$
declare k api_keys; r jsonb; usos int; codigo int := 200;
begin
  select * into k from api_keys where key = p_resumo and status = 'active'; if not found then return jsonb_build_object('status', 401); end if;
  select count(*) into usos from api_requests where api_key_id = k.id and created_at > now() - interval '1 hour';
  if usos >= k.rate_limit then codigo := 429;
  elsif not (k.permissions ? p_recurso) then codigo := 403;
  elsif p_recurso = 'produtos' then select coalesce(jsonb_agg(x order by x.nome),'[]') into r from (select p.id, p.nome, c.nome categoria, p.unidade, p.current_stock hoje, p.min_stock minimo, p.preco, p.abaixo_minimo repor from produtos p left join categorias c on c.id = p.categoria_id where p.ativo limit 5000) x;
  elsif p_recurso = 'movimentacoes' then select coalesce(jsonb_agg(x),'[]') into r from (select m.id, m.created_at quando, p.nome produto, m.type tipo, m.quantity quantidade, m.previous_stock antes, m.new_stock depois from movements m join produtos p on p.id = m.product_id order by m.created_at desc limit 1000) x;
  elsif p_recurso = 'cardapio' then select coalesce(jsonb_agg(x order by x.nome),'[]') into r from (select nome, descricao, preco_venda preco, disponivel from menu_items where ativo limit 2000) x;
  else codigo := 404; end if;
  insert into api_requests (api_key_id, method, endpoint, status_code, ip_address) values (k.id, 'GET', p_recurso, codigo, nullif(p_ip,'')::inet);
  update api_keys set request_count = request_count + 1, last_used = now() where id = k.id;
  delete from api_requests where created_at < now() - interval '90 days' and api_key_id = k.id;
  return jsonb_build_object('status', codigo, 'dados', r);
end $$;

-- 9. Quem participa da conversa vê o nome dos outros participantes; quem mexe no estoque vê quem mexeu.
create or replace function public.nomes() returns table(id uuid, nome text, foto text) language sql stable security definer set search_path = public as $$ select u.id, coalesce(nullif(u.name,''), split_part(u.email,'@',1)), u.avatar_url from admin_users u where eu() is not null $$;

-- 10. Suporte: quem configura o sistema vê e responde todas as conversas; os outros, só as suas.
create or replace function public.participo(c uuid) returns boolean language sql stable security definer set search_path = public as $$ select pode('settings_manage') or exists(select 1 from support_participants where conversation_id = c and user_id = eu()) $$;
create or replace function public.abrir_conversa(assunto text, texto text) returns uuid language plpgsql security definer set search_path = public as $$
declare c uuid;
begin
  if eu() is null then raise exception 'Entre de novo.' using errcode='42501'; end if;
  if length(trim(coalesce(assunto,''))) = 0 or length(trim(coalesce(texto,''))) = 0 then raise exception 'Escreva o assunto e a mensagem.'; end if;
  insert into support_conversations (subject) values (left(trim(assunto),120)) returning id into c;
  insert into support_participants (conversation_id, user_id, role) values (c, eu(), 'admin');
  insert into support_messages (conversation_id, sender_id, sender_role, content) values (c, eu(), 'admin', left(trim(texto),4000)); return c;
end $$;
drop policy if exists criar on public.support_conversations; drop policy if exists criar on public.support_participants;
drop policy if exists ver on public.support_conversations; create policy ver on public.support_conversations for select to gestao_equipe using (participo(id));
do $$ begin if not exists(select 1 from pg_constraint where conname='mensagem_curta') then alter table public.support_messages add constraint mensagem_curta check (length(content) between 1 and 4000); end if; end $$;

-- 11. Só administrador muda o que cada papel pode.
do $$ declare c text; begin foreach c in array array['criar','mudar','apagar'] loop execute format('drop policy if exists %I on public.role_permissions', c); end loop; end $$;
create or replace function public.sou_admin() returns boolean language sql stable security definer set search_path = public as $$ select exists(select 1 from admin_users where id = eu() and role = 'admin' and is_active) $$;
create policy criar on public.role_permissions for insert to gestao_equipe with check (sou_admin() and role_id <> 'admin');
create policy mudar on public.role_permissions for update to gestao_equipe using (sou_admin() and role_id <> 'admin') with check (sou_admin() and role_id <> 'admin');

-- 12. Quem faltou ou folgou não tem diária a receber naquele dia. Atestado continua recebendo.
create or replace function public.presenca_paga() returns trigger language plpgsql security definer set search_path = public as $$
declare fora boolean := new.status in ('falta','folga','ausente','ferias');
begin
  update daily_payments set payment_status = case when fora then 'cancelado' else 'pendente' end
    where employee_id = new.employee_id and payment_date = new.attendance_date and payment_status = case when fora then 'pendente' else 'cancelado' end;
  return null;
end $$;
drop trigger if exists d_presenca on public.employee_attendance; create trigger d_presenca after insert or update of status on public.employee_attendance for each row execute function public.presenca_paga();
create or replace function public.paga_so_presente() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.payment_status = 'pendente' and exists(select 1 from employee_attendance a where a.employee_id = new.employee_id and a.attendance_date = new.payment_date and a.status in ('falta','folga','ausente','ferias')) then new.payment_status := 'cancelado'; end if; return new;
end $$;
drop trigger if exists a_presente on public.daily_payments; create trigger a_presente before insert on public.daily_payments for each row execute function public.paga_so_presente();

insert into public.categorias (nome, icone) select n, '' from unnest(array['Alimentos','Bebidas','Peixes e frutos do mar','Limpeza','Descartáveis','Outros']) n where not exists (select 1 from public.categorias);
insert into public.role_permissions (role_id, permission_id, granted) select r.id, p.id, r.id='admin' from public.user_roles r cross join public.permissions p on conflict do nothing;

-- 13. O movimento de cada dia vem do sistema de funcionários do restaurante (servidor/funcionarios.mjs). Grava só o que difere, para não encher o histórico.
create or replace function public.srv_vendas(p_dias jsonb, p_apagar text[]) returns jsonb language plpgsql security definer set search_path = public as $$
declare mudou int; apagou int;
begin
  insert into financial_data as f (full_day, total, amount)
    select d.dia, d.total, coalesce(d.acrescimo, a.amount, 0) from jsonb_to_recordset(p_dias) as d(dia text, total numeric, acrescimo numeric) left join financial_data a on a.full_day = d.dia
    where d.dia ~ '^\d{2}/\d{2}/\d{4}$' and d.total is not null and (a.id is null or a.total <> d.total or a.amount <> coalesce(d.acrescimo, a.amount))
    on conflict (full_day) do update set total = excluded.total, amount = excluded.amount;
  get diagnostics mudou = row_count;
  delete from financial_data where full_day = any(p_apagar); get diagnostics apagou = row_count;
  return jsonb_build_object('mudou', mudou, 'apagou', apagou);
end $$;

revoke all on all functions in schema public from public;
drop function if exists public.list_tables(), public.get_table_columns(text), public.get_table_columns_meta(text), public.increment_api_key_requests(uuid);
grant execute on function public.eu(), public.pode(text), public.participo(uuid), public.get_database_size(), public.movimentar(uuid,text,numeric,text), public.nomes(), public.abrir_conversa(text,text), public.sou_admin() to gestao_equipe;
grant execute on function public.srv_credencial(text), public.srv_conta(uuid), public.srv_senha(uuid,text), public.srv_entrou(uuid), public.srv_log(uuid,text,text,jsonb), public.srv_versao(uuid), public.srv_api(text,text,text) to gestao_servidor;
grant execute on function public.srv_vendas(jsonb,text[]) to gestao_servidor;
notify pgrst, 'reload schema';
