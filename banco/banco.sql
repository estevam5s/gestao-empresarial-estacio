--
-- PostgreSQL database dump
--


-- Dumped from database version 18.4 (Homebrew)
-- Dumped by pg_dump version 18.4 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: privado; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA privado;


--
-- Name: eu(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.eu() RETURNS uuid
    LANGUAGE sql STABLE
    AS $$ select nullif(current_setting('request.jwt.claims', true)::json->>'sub','')::uuid $$;


--
-- Name: get_database_size(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_database_size() RETURNS bigint
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select case when pode('settings_manage') then pg_database_size(current_database()) end $$;


--
-- Name: FUNCTION get_database_size(); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON FUNCTION public.get_database_size() IS 'Retorna o tamanho total do banco de dados em bytes';


--
-- Name: get_table_columns(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_table_columns(tbl text) RETURNS TABLE(column_name text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select c.column_name from get_table_columns_meta(tbl) c $$;


--
-- Name: get_table_columns_meta(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_table_columns_meta(tbl text) RETURNS TABLE(column_name text, data_type text, is_nullable text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select i.column_name::text, i.data_type::text, i.is_nullable::text from information_schema.columns i where i.table_schema = 'public' and i.table_name = tbl and pode('settings_manage') order by i.ordinal_position $$;


--
-- Name: guarda_usuario(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guarda_usuario() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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


--
-- Name: increment_api_key_requests(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.increment_api_key_requests(key_id uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update api_keys set request_count = request_count + 1, last_used = now() where id = key_id and pode('settings_manage') $$;


--
-- Name: list_tables(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.list_tables() RETURNS TABLE(table_name text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select c.relname::text from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and pode('settings_manage') order by 1 $$;


--
-- Name: log_de_quem(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.log_de_quem() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if current_setting('request.jwt.claims', true)::json->>'role' = 'gestao_equipe' then
    new.user_id := eu(); new.ip_address := nullif(current_setting('request.headers', true)::json->>'x-ip','')::inet;
    new.username := coalesce((select username from admin_users where id = eu()), new.username);
  end if; return new;
exception when invalid_text_representation then new.ip_address := null; return new; end $$;


--
-- Name: movimento_muda_saldo(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.movimento_muda_saldo() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare atual integer;
begin
  if new.type not in ('in', 'out') or new.quantity <= 0 then raise exception 'Movimentação precisa ser in ou out, com quantidade maior que zero.' using errcode = '23514'; end if;
  select coalesce(current_stock, 0) into atual from produtos where id = new.product_id for update;
  new.previous_stock := atual; new.new_stock := atual + case when new.type = 'in' then new.quantity else -new.quantity end; new.created_by := coalesce(eu(), new.created_by);
  if new.new_stock < 0 then raise exception 'Estoque insuficiente.' using errcode = '23514'; end if;
  update produtos set current_stock = new.new_stock, updated_at = now() where id = new.product_id; return new;
end $$;


--
-- Name: participo(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.participo(c uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$ select pode('users_view') or exists(select 1 from support_participants p where p.conversation_id = c and p.user_id = eu()) $$;


--
-- Name: pode(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.pode(p text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select exists(select 1 from admin_users u where u.id = eu() and u.is_active and (u.role = 'admin' or exists(select 1 from role_permissions r where r.role_id = u.role and r.permission_id = p and r.granted))) $$;


--
-- Name: saldo_vira_movimento(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.saldo_vira_movimento() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare antes integer := case when tg_op = 'INSERT' then 0 else coalesce(old.current_stock, 0) end; depois integer := coalesce(new.current_stock, 0);
begin
  if antes <> depois then
    insert into movements (product_id, type, quantity, previous_stock, new_stock, created_by) values (new.id, case when depois > antes then 'in' else 'out' end, abs(depois - antes), antes, depois, eu());
  end if; return new;
end $$;


--
-- Name: srv_conta(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.srv_conta(p_id uuid) RETURNS TABLE(id uuid, email text, username text, name text, role text, avatar_url text, versao integer, resumo text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select u.id, u.email, u.username, u.name, u.role, u.avatar_url, u.versao, s.resumo from admin_users u left join privado.senhas s on s.user_id = u.id where u.is_active and u.id = p_id $$;


--
-- Name: srv_credencial(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.srv_credencial(p_login text) RETURNS TABLE(id uuid, email text, username text, name text, role text, avatar_url text, versao integer, resumo text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  select u.id, u.email, u.username, u.name, u.role, u.avatar_url, u.versao, s.resumo from admin_users u join privado.senhas s on s.user_id = u.id
  where u.is_active and (lower(u.email) = lower(p_login) or lower(u.username) = lower(p_login)) limit 1 $$;


--
-- Name: srv_entrou(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.srv_entrou(p_id uuid) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  update admin_users set last_login = now(), last_login_at = now(), login_count = coalesce(login_count, 0) + 1 where id = p_id $$;


--
-- Name: srv_senha(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.srv_senha(p_id uuid, p_resumo text) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
  insert into privado.senhas(user_id, resumo) values (p_id, p_resumo) on conflict (user_id) do update set resumo = excluded.resumo, trocada_em = now();
  update admin_users set versao = versao + 1 where id = p_id; $$;


--
-- Name: sync_daily_financial_summary_to_financial(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sync_daily_financial_summary_to_financial() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
BEGIN
    -- Atualiza ou cria registro em financial_data
    INSERT INTO financial_data (full_day, amount, total, created_at, updated_at)
    VALUES (
        TO_CHAR(NEW.summary_date, 'DD/MM/YYYY'),
        NEW.total_garcom_percentage,
        NEW.total_revenue,
        CURRENT_TIMESTAMP,
        CURRENT_TIMESTAMP
    )
    ON CONFLICT (full_day)
    DO UPDATE SET
        amount = EXCLUDED.amount,
        total = EXCLUDED.total,
        updated_at = CURRENT_TIMESTAMP;

    RETURN NEW;
END;
$$;


--
-- Name: sync_financial_to_employee_payments(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sync_financial_to_employee_payments() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
DECLARE
    v_date DATE;
    v_employee RECORD;
    v_base_salary DECIMAL(10, 2);
    v_garcom_count INTEGER;
    v_garcom_total DECIMAL(10, 2);
BEGIN
    -- Converte DD/MM/YYYY para DATE
    BEGIN
        v_date := TO_DATE(NEW.full_day, 'DD/MM/YYYY');
    EXCEPTION WHEN OTHERS THEN
        -- Se falhar, tenta formato ISO
        v_date := NEW.full_day::DATE;
    END;

    -- Conta quantos garçons ativos existem
    SELECT COUNT(*) INTO v_garcom_count
    FROM employees
    WHERE position = 'garcom' AND status = 'ativo';

    IF v_garcom_count = 0 THEN
        v_garcom_count := 1; -- Evita divisão por zero
    END IF;

    -- Calcula o total para garçons (10% dividido)
    v_garcom_total := (NEW.total * 0.10) / v_garcom_count;

    -- Para cada funcionário ativo, cria ou atualiza o pagamento
    FOR v_employee IN
        SELECT e.id, e.name, e.position,
               COALESCE(sc.calculation_type, 'fixed') as calculation_type,
               COALESCE(sc.fixed_daily_amount, 0) as fixed_daily_amount,
               COALESCE(sc.percentage_rate, 0) as percentage_rate,
               COALESCE(sc.min_daily_guarantee, 0) as min_daily_guarantee,
               sc.max_daily_limit
        FROM employees e
        LEFT JOIN salary_configs sc ON e.position = sc.position
        WHERE e.status = 'ativo'
    LOOP
        -- Calcula o salário base conforme a configuração
        IF v_employee.calculation_type = 'fixed' THEN
            v_base_salary := v_employee.fixed_daily_amount;

        ELSIF v_employee.calculation_type = 'percentage' THEN
            IF v_employee.position = 'garcom' THEN
                v_base_salary := v_garcom_total;
            ELSE
                v_base_salary := NEW.total * (v_employee.percentage_rate / 100);
            END IF;

            -- Aplica garantia mínima
            IF v_base_salary < v_employee.min_daily_guarantee THEN
                v_base_salary := v_employee.min_daily_guarantee;
            END IF;

        ELSIF v_employee.calculation_type = 'mixed' THEN
            v_base_salary := GREATEST(
                v_employee.fixed_daily_amount,
                NEW.total * (v_employee.percentage_rate / 100)
            );

            -- Aplica garantia mínima
            IF v_base_salary < v_employee.min_daily_guarantee THEN
                v_base_salary := v_employee.min_daily_guarantee;
            END IF;
        ELSE
            v_base_salary := 0;
        END IF;

        -- Aplica limite máximo se configurado
        IF v_employee.max_daily_limit IS NOT NULL AND v_base_salary > v_employee.max_daily_limit THEN
            v_base_salary := v_employee.max_daily_limit;
        END IF;

        -- Insere ou atualiza o pagamento
        INSERT INTO daily_payments (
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
                'employee_name', v_employee.name,
                'position', v_employee.position,
                'calculation_type', v_employee.calculation_type,
                'daily_revenue', NEW.total,
                'garcom_count', v_garcom_count,
                'auto_calculated', true,
                'source', 'financial_data',
                'synced_at', CURRENT_TIMESTAMP
            ),
            'pendente',
            CURRENT_TIMESTAMP,
            CURRENT_TIMESTAMP
        )
        ON CONFLICT (employee_id, payment_date)
        DO UPDATE SET
            daily_revenue = EXCLUDED.daily_revenue,
            base_salary = EXCLUDED.base_salary,
            final_amount = EXCLUDED.final_amount,
            calculation_details = daily_payments.calculation_details || EXCLUDED.calculation_details,
            updated_at = CURRENT_TIMESTAMP;
    END LOOP;

    -- Atualiza ou cria o resumo diário
    INSERT INTO daily_financial_summary (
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
        (SELECT COUNT(*) FROM employees WHERE status = 'ativo'),
        v_garcom_count,
        jsonb_build_object(
            'auto_synced', true,
            'source', 'financial_data',
            'synced_at', CURRENT_TIMESTAMP,
            'original_full_day', NEW.full_day
        ),
        true,
        NEW.id,
        CURRENT_TIMESTAMP,
        CURRENT_TIMESTAMP
    FROM daily_payments dp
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
$$;


--
-- Name: update_daily_payments_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_daily_payments_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;


--
-- Name: update_employee_bank_accounts_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_employee_bank_accounts_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;


--
-- Name: update_employees_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_employees_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;


--
-- Name: update_salary_configs_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_salary_configs_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$;


--
-- Name: update_system_alerts_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_system_alerts_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;


--
-- Name: update_updated_at_column(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_updated_at_column() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: senhas; Type: TABLE; Schema: privado; Owner: -
--

CREATE TABLE privado.senhas (
    user_id uuid NOT NULL,
    resumo text NOT NULL,
    trocada_em timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: admin_users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_users (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    email character varying NOT NULL,
    username character varying,
    name character varying,
    nome character varying,
    role character varying DEFAULT 'admin'::character varying,
    cargo character varying,
    is_active boolean DEFAULT true,
    ativo boolean DEFAULT true,
    last_login timestamp with time zone,
    ultimo_acesso timestamp with time zone,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    preferences jsonb DEFAULT '{"darkMode": false, "language": "pt-BR", "pushNotifications": true, "emailNotifications": true}'::jsonb,
    avatar_url text,
    login_count integer DEFAULT 0,
    last_login_at timestamp with time zone,
    versao integer DEFAULT 1 NOT NULL
);


--
-- Name: api_keys; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_keys (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name character varying NOT NULL,
    key character varying NOT NULL,
    description text,
    status character varying DEFAULT 'active'::character varying,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    last_used timestamp with time zone,
    request_count integer DEFAULT 0,
    rate_limit integer DEFAULT 1000,
    allowed_origins jsonb DEFAULT '[]'::jsonb,
    permissions jsonb DEFAULT '["read"]'::jsonb,
    CONSTRAINT api_keys_status_check CHECK (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('inactive'::character varying)::text])))
);


--
-- Name: api_metrics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_metrics (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    api_key_id uuid,
    date_hour timestamp with time zone NOT NULL,
    request_count integer DEFAULT 0,
    error_count integer DEFAULT 0,
    avg_response_time integer DEFAULT 0,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: api_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    api_key_id uuid,
    method character varying NOT NULL,
    endpoint character varying NOT NULL,
    status_code integer NOT NULL,
    response_time integer DEFAULT 0,
    ip_address inet,
    user_agent text,
    request_body jsonb,
    response_body jsonb,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: app_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.app_settings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    section character varying(100) NOT NULL,
    settings jsonb NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: banks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.banks (
    id integer NOT NULL,
    code character varying(10) NOT NULL,
    name character varying(255) NOT NULL,
    icon_url text,
    color character varying(20),
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: TABLE banks; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.banks IS 'Lista de bancos suportados para pagamentos';


--
-- Name: banks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.banks_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: banks_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.banks_id_seq OWNED BY public.banks.id;


--
-- Name: categorias; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.categorias (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    nome character varying NOT NULL,
    icone character varying DEFAULT '📦'::character varying,
    ativo boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: daily_financial_summary; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.daily_financial_summary (
    id integer NOT NULL,
    summary_date date NOT NULL,
    total_revenue numeric(12,2) NOT NULL,
    total_employee_payments numeric(12,2) NOT NULL,
    total_garcom_percentage numeric(12,2) NOT NULL,
    num_active_employees integer DEFAULT 0 NOT NULL,
    num_garcom_on_duty integer DEFAULT 0 NOT NULL,
    calculation_details jsonb,
    synced_with_financial_data boolean DEFAULT false,
    financial_data_id integer,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: TABLE daily_financial_summary; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.daily_financial_summary IS 'Resumo financeiro diário integrado com a tabela financial_data';


--
-- Name: daily_financial_summary_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.daily_financial_summary_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: daily_financial_summary_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.daily_financial_summary_id_seq OWNED BY public.daily_financial_summary.id;


--
-- Name: daily_payments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.daily_payments (
    id integer NOT NULL,
    employee_id integer NOT NULL,
    payment_date date NOT NULL,
    daily_revenue numeric(12,2) DEFAULT 0.00 NOT NULL,
    base_salary numeric(10,2) NOT NULL,
    bonus numeric(10,2) DEFAULT 0.00,
    deductions numeric(10,2) DEFAULT 0.00,
    final_amount numeric(10,2) NOT NULL,
    calculation_details jsonb,
    payment_status character varying(20) DEFAULT 'pendente'::character varying NOT NULL,
    payment_method character varying(20),
    paid_at timestamp with time zone,
    notes text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT daily_payments_payment_method_check CHECK (((payment_method)::text = ANY ((ARRAY['pix'::character varying, 'transferencia'::character varying, 'dinheiro'::character varying, 'cheque'::character varying])::text[]))),
    CONSTRAINT daily_payments_payment_status_check CHECK (((payment_status)::text = ANY ((ARRAY['pendente'::character varying, 'processando'::character varying, 'pago'::character varying, 'cancelado'::character varying])::text[])))
);


--
-- Name: TABLE daily_payments; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.daily_payments IS 'Registro de pagamentos diários realizados aos funcionários';


--
-- Name: daily_payments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.daily_payments_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: daily_payments_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.daily_payments_id_seq OWNED BY public.daily_payments.id;


--
-- Name: employee_attendance; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employee_attendance (
    id integer NOT NULL,
    employee_id integer NOT NULL,
    attendance_date date NOT NULL,
    check_in time without time zone,
    check_out time without time zone,
    hours_worked numeric(5,2),
    status character varying(20) DEFAULT 'presente'::character varying NOT NULL,
    notes text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT employee_attendance_status_check CHECK (((status)::text = ANY ((ARRAY['presente'::character varying, 'ausente'::character varying, 'falta'::character varying, 'ferias'::character varying, 'folga'::character varying, 'atestado'::character varying])::text[])))
);


--
-- Name: TABLE employee_attendance; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.employee_attendance IS 'Controle de presença e horas trabalhadas dos funcionários';


--
-- Name: employee_attendance_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.employee_attendance_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: employee_attendance_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.employee_attendance_id_seq OWNED BY public.employee_attendance.id;


--
-- Name: employee_bank_accounts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employee_bank_accounts (
    id integer NOT NULL,
    employee_id integer NOT NULL,
    bank_id integer NOT NULL,
    account_type character varying(20) NOT NULL,
    agency character varying(10) NOT NULL,
    account_number character varying(20) NOT NULL,
    account_digit character varying(2),
    pix_key_type character varying(20),
    pix_key character varying(255),
    qr_code_pix text,
    is_primary boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT employee_bank_accounts_account_type_check CHECK (((account_type)::text = ANY ((ARRAY['corrente'::character varying, 'poupanca'::character varying, 'salario'::character varying])::text[]))),
    CONSTRAINT employee_bank_accounts_pix_key_type_check CHECK (((pix_key_type)::text = ANY ((ARRAY['cpf'::character varying, 'email'::character varying, 'telefone'::character varying, 'chave_aleatoria'::character varying, 'qrcode'::character varying])::text[])))
);


--
-- Name: TABLE employee_bank_accounts; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.employee_bank_accounts IS 'Dados bancários dos funcionários para pagamentos';


--
-- Name: employee_bank_accounts_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.employee_bank_accounts_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: employee_bank_accounts_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.employee_bank_accounts_id_seq OWNED BY public.employee_bank_accounts.id;


--
-- Name: employee_performance_metrics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employee_performance_metrics (
    id integer NOT NULL,
    employee_id integer NOT NULL,
    metric_date date NOT NULL,
    total_earnings numeric(12,2) DEFAULT 0.00,
    days_worked integer DEFAULT 0,
    average_daily_earnings numeric(10,2) DEFAULT 0.00,
    total_bonus numeric(10,2) DEFAULT 0.00,
    total_deductions numeric(10,2) DEFAULT 0.00,
    performance_score numeric(5,2),
    metrics_details jsonb,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: TABLE employee_performance_metrics; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.employee_performance_metrics IS 'Métricas de performance e produtividade dos funcionários';


--
-- Name: employee_performance_metrics_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.employee_performance_metrics_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: employee_performance_metrics_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.employee_performance_metrics_id_seq OWNED BY public.employee_performance_metrics.id;


--
-- Name: employees; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.employees (
    id integer NOT NULL,
    name character varying(255) NOT NULL,
    email character varying(255) NOT NULL,
    phone character varying(20),
    photo_url text,
    "position" character varying(50) NOT NULL,
    hire_date date DEFAULT CURRENT_DATE NOT NULL,
    status character varying(20) DEFAULT 'ativo'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT employees_position_check CHECK ((("position")::text = ANY ((ARRAY['garcom'::character varying, 'balconista'::character varying, 'barmen'::character varying, 'cozinheiro'::character varying, 'cozinheiro_chef'::character varying])::text[]))),
    CONSTRAINT employees_status_check CHECK (((status)::text = ANY ((ARRAY['ativo'::character varying, 'inativo'::character varying, 'ferias'::character varying, 'afastado'::character varying])::text[])))
);


--
-- Name: TABLE employees; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.employees IS 'Cadastro de funcionários do estabelecimento';


--
-- Name: employees_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.employees_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: employees_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.employees_id_seq OWNED BY public.employees.id;


--
-- Name: financial_data; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.financial_data (
    id bigint NOT NULL,
    full_day character varying(10) NOT NULL,
    amount numeric(10,2) NOT NULL,
    total numeric(10,2) NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: TABLE financial_data; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.financial_data IS 'Tabela para armazenar dados financeiros diários do restaurante';


--
-- Name: COLUMN financial_data.full_day; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.financial_data.full_day IS 'Data do registro no formato DD/MM/YYYY';


--
-- Name: COLUMN financial_data.amount; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.financial_data.amount IS 'Valor do salário do garçom (10% da receita total)';


--
-- Name: COLUMN financial_data.total; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.financial_data.total IS 'Receita total do dia';


--
-- Name: COLUMN financial_data.created_at; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.financial_data.created_at IS 'Data de criação do registro';


--
-- Name: COLUMN financial_data.updated_at; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.financial_data.updated_at IS 'Data da última atualização do registro';


--
-- Name: financial_data_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.financial_data_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: financial_data_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.financial_data_id_seq OWNED BY public.financial_data.id;


--
-- Name: logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.logs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid,
    action character varying NOT NULL,
    entity_type character varying,
    entity_id uuid,
    description text,
    ip_address inet,
    user_agent text,
    metadata jsonb,
    created_at timestamp with time zone DEFAULT now(),
    username text DEFAULT 'system'::text NOT NULL,
    resource text DEFAULT 'system'::text NOT NULL,
    resource_id text,
    details jsonb DEFAULT '{}'::jsonb,
    severity text DEFAULT 'info'::text NOT NULL,
    category text DEFAULT 'system'::text NOT NULL,
    session_id text,
    execution_time integer,
    status text DEFAULT 'success'::text,
    error_message text,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: menu_diario; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.menu_diario (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    planejamento_semanal_id uuid NOT NULL,
    menu_item_id uuid NOT NULL,
    data_planejada date NOT NULL,
    periodo_refeicao character varying DEFAULT 'almoco'::character varying NOT NULL,
    quantidade_estimada integer DEFAULT 1 NOT NULL,
    receita_estimada numeric DEFAULT 0,
    status character varying DEFAULT 'planejado'::character varying,
    observacoes text,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT menu_diario_periodo_refeicao_check CHECK (((periodo_refeicao)::text = ANY (ARRAY[('cafe_manha'::character varying)::text, ('almoco'::character varying)::text, ('jantar'::character varying)::text]))),
    CONSTRAINT menu_diario_status_check CHECK (((status)::text = ANY (ARRAY[('planejado'::character varying)::text, ('preparando'::character varying)::text, ('pronto'::character varying)::text, ('cancelado'::character varying)::text])))
);


--
-- Name: menu_item_ingredientes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.menu_item_ingredientes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    menu_item_id uuid NOT NULL,
    produto_id uuid NOT NULL,
    quantidade numeric NOT NULL,
    unidade character varying DEFAULT 'unidade'::character varying NOT NULL,
    opcional boolean DEFAULT false,
    observacoes text,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT menu_item_ingredientes_quantidade_check CHECK ((quantidade > (0)::numeric))
);


--
-- Name: menu_items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.menu_items (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    nome character varying NOT NULL,
    descricao text,
    categoria_id uuid,
    preco_venda numeric NOT NULL,
    custo_ingredientes numeric DEFAULT 0 NOT NULL,
    tempo_preparo integer DEFAULT 0 NOT NULL,
    dificuldade character varying DEFAULT 'medium'::character varying,
    porcoes integer DEFAULT 1,
    score_popularidade integer DEFAULT 0,
    disponivel boolean DEFAULT true,
    destaque boolean DEFAULT false,
    calorias integer,
    proteina_g numeric,
    carboidratos_g numeric,
    gordura_g numeric,
    tags text[],
    criado_por uuid,
    ativo boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    CONSTRAINT menu_items_dificuldade_check CHECK (((dificuldade)::text = ANY (ARRAY[('easy'::character varying)::text, ('medium'::character varying)::text, ('hard'::character varying)::text]))),
    CONSTRAINT menu_items_score_popularidade_check CHECK (((score_popularidade >= 0) AND (score_popularidade <= 100)))
);


--
-- Name: movements; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.movements (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    product_id uuid NOT NULL,
    type character varying NOT NULL,
    quantity integer NOT NULL,
    previous_stock integer,
    new_stock integer,
    unit_cost numeric,
    total_cost numeric,
    notes text,
    supplier character varying,
    invoice_number character varying,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: payment_audit_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payment_audit_log (
    id integer NOT NULL,
    payment_id integer,
    employee_id integer NOT NULL,
    action character varying(50) NOT NULL,
    old_values jsonb,
    new_values jsonb,
    changed_by uuid,
    ip_address inet,
    user_agent text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: TABLE payment_audit_log; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.payment_audit_log IS 'Log de auditoria de todas as alterações em pagamentos';


--
-- Name: payment_audit_log_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.payment_audit_log_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: payment_audit_log_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.payment_audit_log_id_seq OWNED BY public.payment_audit_log.id;


--
-- Name: permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permissions (
    id character varying(50) NOT NULL,
    name character varying(255) NOT NULL,
    description text,
    category character varying(100) DEFAULT 'sistema'::character varying NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: planejamento_semanal; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.planejamento_semanal (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    data_inicio date NOT NULL,
    data_fim date NOT NULL,
    status character varying DEFAULT 'ativo'::character varying,
    observacoes text,
    receita_estimada numeric DEFAULT 0,
    criado_por uuid,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    CONSTRAINT planejamento_semanal_status_check CHECK (((status)::text = ANY (ARRAY[('rascunho'::character varying)::text, ('planejado'::character varying)::text, ('ativo'::character varying)::text, ('concluido'::character varying)::text])))
);


--
-- Name: produtos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.produtos (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    nome character varying NOT NULL,
    categoria_id uuid,
    preco numeric DEFAULT 0 NOT NULL,
    custo numeric DEFAULT 0,
    current_stock integer DEFAULT 0,
    estoque_atual integer DEFAULT 0,
    min_stock integer DEFAULT 0,
    estoque_minimo integer DEFAULT 0,
    max_stock integer,
    unidade character varying DEFAULT 'unidade'::character varying,
    descricao text,
    codigo_barras character varying,
    ativo boolean DEFAULT true,
    created_by uuid,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now(),
    abaixo_minimo boolean GENERATED ALWAYS AS ((COALESCE(current_stock, 0) <= COALESCE(min_stock, 0))) STORED,
    acima_maximo boolean GENERATED ALWAYS AS (((COALESCE(max_stock, 0) > 0) AND (COALESCE(current_stock, 0) > max_stock))) STORED
);


--
-- Name: reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reports (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    title character varying NOT NULL,
    type character varying,
    filters jsonb,
    data jsonb,
    generated_by uuid,
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: role_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_permissions (
    role_id character varying(50) NOT NULL,
    permission_id character varying(50) NOT NULL,
    granted boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: salary_configs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.salary_configs (
    id integer NOT NULL,
    "position" character varying(50) NOT NULL,
    calculation_type character varying(20) NOT NULL,
    fixed_daily_amount numeric(10,2) DEFAULT 0.00,
    percentage_rate numeric(5,2) DEFAULT 0.00,
    min_daily_guarantee numeric(10,2) DEFAULT 0.00,
    max_daily_limit numeric(10,2),
    description text,
    active boolean DEFAULT true,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT salary_configs_calculation_type_check CHECK (((calculation_type)::text = ANY ((ARRAY['percentage'::character varying, 'fixed'::character varying, 'mixed'::character varying])::text[]))),
    CONSTRAINT salary_configs_position_check CHECK ((("position")::text = ANY ((ARRAY['garcom'::character varying, 'balconista'::character varying, 'barmen'::character varying, 'cozinheiro'::character varying, 'cozinheiro_chef'::character varying])::text[])))
);


--
-- Name: TABLE salary_configs; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.salary_configs IS 'Configurações de cálculo de salário por função';


--
-- Name: salary_configs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.salary_configs_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: salary_configs_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.salary_configs_id_seq OWNED BY public.salary_configs.id;


--
-- Name: suppliers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.suppliers (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    name character varying NOT NULL,
    contact character varying,
    phone character varying,
    email character varying,
    address text,
    category character varying,
    status character varying DEFAULT 'active'::character varying,
    last_order timestamp with time zone,
    products_count integer DEFAULT 0,
    created_at timestamp with time zone DEFAULT timezone('utc'::text, now()),
    updated_at timestamp with time zone DEFAULT timezone('utc'::text, now()),
    CONSTRAINT suppliers_status_check CHECK (((status)::text = ANY (ARRAY[('active'::character varying)::text, ('inactive'::character varying)::text])))
);


--
-- Name: support_conversations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_conversations (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    subject text NOT NULL,
    status text DEFAULT 'open'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT support_conversations_status_check CHECK ((status = ANY (ARRAY['open'::text, 'closed'::text])))
);


--
-- Name: support_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    conversation_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    sender_role text NOT NULL,
    content text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT support_messages_sender_role_check CHECK ((sender_role = ANY (ARRAY['admin'::text, 'support'::text])))
);


--
-- Name: support_participants; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.support_participants (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    conversation_id uuid NOT NULL,
    user_id uuid NOT NULL,
    role text NOT NULL,
    created_at timestamp with time zone DEFAULT now(),
    CONSTRAINT support_participants_role_check CHECK ((role = ANY (ARRAY['admin'::text, 'support'::text])))
);


--
-- Name: system_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.system_alerts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    type character varying NOT NULL,
    category character varying NOT NULL,
    title character varying NOT NULL,
    description text NOT NULL,
    details text,
    icon character varying NOT NULL,
    resolved boolean DEFAULT false NOT NULL,
    resolved_at timestamp with time zone,
    auto_generated boolean DEFAULT true NOT NULL,
    priority integer DEFAULT 1 NOT NULL,
    affected_entity character varying,
    entity_id character varying,
    action_required boolean DEFAULT false,
    suggested_actions jsonb,
    metadata jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT system_alerts_type_check CHECK (((type)::text = ANY ((ARRAY['critical'::character varying, 'warning'::character varying, 'info'::character varying, 'success'::character varying])::text[])))
);


--
-- Name: TABLE system_alerts; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.system_alerts IS 'Tabela para armazenar alertas automáticos do sistema';


--
-- Name: COLUMN system_alerts.type; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.system_alerts.type IS 'Tipo do alerta: critical, warning, info, success';


--
-- Name: COLUMN system_alerts.category; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.system_alerts.category IS 'Categoria: estoque, sistema, backup, performance, seguranca, dados';


--
-- Name: COLUMN system_alerts.auto_generated; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.system_alerts.auto_generated IS 'Se o alerta foi gerado automaticamente pelo sistema';


--
-- Name: COLUMN system_alerts.priority; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.system_alerts.priority IS 'Prioridade: 1=baixa, 2=média, 3=alta';


--
-- Name: COLUMN system_alerts.suggested_actions; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.system_alerts.suggested_actions IS 'Array JSON com ações sugeridas para resolver o alerta';


--
-- Name: COLUMN system_alerts.metadata; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.system_alerts.metadata IS 'Metadados JSON com informações adicionais do alerta';


--
-- Name: user_roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.user_roles (
    id character varying(50) NOT NULL,
    name character varying(255) NOT NULL,
    description text,
    created_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    updated_at timestamp with time zone DEFAULT CURRENT_TIMESTAMP
);


--
-- Name: vw_active_employees_summary; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_active_employees_summary WITH (security_invoker='true') AS
 SELECT e.id,
    e.name,
    e.email,
    e."position",
    sc.calculation_type,
    sc.fixed_daily_amount,
    sc.percentage_rate,
    count(DISTINCT dp.id) AS total_payments,
    COALESCE(sum(dp.final_amount), (0)::numeric) AS total_earned,
    COALESCE(avg(dp.final_amount), (0)::numeric) AS average_daily_earning
   FROM ((public.employees e
     LEFT JOIN public.salary_configs sc ON (((e."position")::text = (sc."position")::text)))
     LEFT JOIN public.daily_payments dp ON (((e.id = dp.employee_id) AND ((dp.payment_status)::text = 'pago'::text))))
  WHERE ((e.status)::text = 'ativo'::text)
  GROUP BY e.id, e.name, e.email, e."position", sc.calculation_type, sc.fixed_daily_amount, sc.percentage_rate;


--
-- Name: vw_garcom_performance; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_garcom_performance WITH (security_invoker='true') AS
 SELECT e.id,
    e.name,
    e.photo_url,
    count(DISTINCT dp.payment_date) AS days_worked_this_month,
    COALESCE(sum(dp.final_amount), (0)::numeric) AS total_earned_this_month,
    COALESCE(avg(dp.final_amount), (0)::numeric) AS average_daily_earning,
    COALESCE(max(dp.final_amount), (0)::numeric) AS best_day_earning,
    COALESCE(min(dp.final_amount), (0)::numeric) AS worst_day_earning
   FROM (public.employees e
     LEFT JOIN public.daily_payments dp ON (((e.id = dp.employee_id) AND ((dp.payment_status)::text = 'pago'::text) AND (date_trunc('month'::text, (dp.payment_date)::timestamp with time zone) = date_trunc('month'::text, (CURRENT_DATE)::timestamp with time zone)))))
  WHERE (((e."position")::text = 'garcom'::text) AND ((e.status)::text = 'ativo'::text))
  GROUP BY e.id, e.name, e.photo_url
  ORDER BY COALESCE(sum(dp.final_amount), (0)::numeric) DESC;


--
-- Name: vw_monthly_payment_analysis; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_monthly_payment_analysis WITH (security_invoker='true') AS
 SELECT date_trunc('month'::text, (dp.payment_date)::timestamp with time zone) AS month,
    e."position",
    count(DISTINCT e.id) AS num_employees,
    count(dp.id) AS total_payments,
    sum(dp.final_amount) AS total_amount,
    avg(dp.final_amount) AS average_payment,
    sum(dp.daily_revenue) AS total_revenue
   FROM (public.daily_payments dp
     JOIN public.employees e ON ((dp.employee_id = e.id)))
  WHERE ((dp.payment_status)::text = 'pago'::text)
  GROUP BY (date_trunc('month'::text, (dp.payment_date)::timestamp with time zone)), e."position"
  ORDER BY (date_trunc('month'::text, (dp.payment_date)::timestamp with time zone)) DESC, e."position";


--
-- Name: vw_pending_payments; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.vw_pending_payments WITH (security_invoker='true') AS
 SELECT dp.id,
    dp.employee_id,
    e.name AS employee_name,
    e."position",
    dp.payment_date,
    dp.final_amount,
    dp.payment_status,
    dp.created_at
   FROM (public.daily_payments dp
     JOIN public.employees e ON ((dp.employee_id = e.id)))
  WHERE ((dp.payment_status)::text = ANY ((ARRAY['pendente'::character varying, 'processando'::character varying])::text[]))
  ORDER BY dp.payment_date DESC;


--
-- Name: banks id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.banks ALTER COLUMN id SET DEFAULT nextval('public.banks_id_seq'::regclass);


--
-- Name: daily_financial_summary id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_financial_summary ALTER COLUMN id SET DEFAULT nextval('public.daily_financial_summary_id_seq'::regclass);


--
-- Name: daily_payments id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_payments ALTER COLUMN id SET DEFAULT nextval('public.daily_payments_id_seq'::regclass);


--
-- Name: employee_attendance id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_attendance ALTER COLUMN id SET DEFAULT nextval('public.employee_attendance_id_seq'::regclass);


--
-- Name: employee_bank_accounts id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_bank_accounts ALTER COLUMN id SET DEFAULT nextval('public.employee_bank_accounts_id_seq'::regclass);


--
-- Name: employee_performance_metrics id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_performance_metrics ALTER COLUMN id SET DEFAULT nextval('public.employee_performance_metrics_id_seq'::regclass);


--
-- Name: employees id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees ALTER COLUMN id SET DEFAULT nextval('public.employees_id_seq'::regclass);


--
-- Name: financial_data id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financial_data ALTER COLUMN id SET DEFAULT nextval('public.financial_data_id_seq'::regclass);


--
-- Name: payment_audit_log id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_audit_log ALTER COLUMN id SET DEFAULT nextval('public.payment_audit_log_id_seq'::regclass);


--
-- Name: salary_configs id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_configs ALTER COLUMN id SET DEFAULT nextval('public.salary_configs_id_seq'::regclass);


--
-- Data for Name: senhas; Type: TABLE DATA; Schema: privado; Owner: -
--

COPY privado.senhas (user_id, resumo, trocada_em) FROM stdin;
\.


--
-- Data for Name: admin_users; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.admin_users (id, email, username, name, nome, role, cargo, is_active, ativo, last_login, ultimo_acesso, created_at, updated_at, preferences, avatar_url, login_count, last_login_at, versao) FROM stdin;
\.


--
-- Data for Name: api_keys; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.api_keys (id, name, key, description, status, created_at, updated_at, last_used, request_count, rate_limit, allowed_origins, permissions) FROM stdin;
\.


--
-- Data for Name: api_metrics; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.api_metrics (id, api_key_id, date_hour, request_count, error_count, avg_response_time, created_at) FROM stdin;
\.


--
-- Data for Name: api_requests; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.api_requests (id, api_key_id, method, endpoint, status_code, response_time, ip_address, user_agent, request_body, response_body, created_at) FROM stdin;
\.


--
-- Data for Name: app_settings; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.app_settings (id, user_id, section, settings, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: banks; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.banks (id, code, name, icon_url, color, created_at) FROM stdin;
1	260	Nubank	/icons/banks/nubank.svg	#8A05BE	2026-12-30 05:47:10.255807-03
2	655	Neon	/icons/banks/neon.svg	#00D964	2026-12-30 05:47:10.255807-03
3	102	XP Investimentos	/icons/banks/xp.svg	#000000	2026-12-30 05:47:10.255807-03
4	208	BTG Pactual	/icons/banks/btg.svg	#0C2461	2026-12-30 05:47:10.255807-03
5	323	PicPay	/icons/banks/picpay.svg	#21C25E	2026-12-30 05:47:10.255807-03
7	077	Banco Inter	/icons/banks/inter.svg	#FF7A00	2026-12-30 05:47:10.255807-03
8	001	Banco do Brasil	/icons/banks/bb.svg	#FFED00	2026-12-30 05:47:10.255807-03
9	104	Caixa Econômica	/icons/banks/caixa.svg	#0D5CA8	2026-12-30 05:47:10.255807-03
10	341	Itaú	/icons/banks/itau.svg	#EC7000	2026-12-30 05:47:10.255807-03
11	033	Santander	/icons/banks/santander.svg	#EC0000	2026-12-30 05:47:10.255807-03
12	237	Bradesco	/icons/banks/bradesco.svg	#CC092F	2026-12-30 05:47:10.255807-03
\.


--
-- Data for Name: categorias; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.categorias (id, nome, icone, ativo, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: daily_financial_summary; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.daily_financial_summary (id, summary_date, total_revenue, total_employee_payments, total_garcom_percentage, num_active_employees, num_garcom_on_duty, calculation_details, synced_with_financial_data, financial_data_id, created_at, updated_at) FROM stdin;
1	2020-09-26	5598.70	0.00	494.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/09/2020"}	t	1	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
2	2020-09-27	31948.78	0.00	266.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/09/2020"}	t	2	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
3	2020-09-29	1246.80	0.00	96.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/09/2020"}	t	3	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
4	2020-10-01	1997.60	0.00	209.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/10/2020"}	t	4	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
5	2020-10-02	686.00	0.00	52.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/10/2020"}	t	5	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
6	2020-10-03	295.80	0.00	18.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/10/2020"}	t	6	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
7	2020-10-04	495.83	0.00	35.98	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/10/2020"}	t	7	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
8	2020-10-07	397.70	0.00	35.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/10/2020"}	t	8	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
9	2020-10-09	643.50	0.00	58.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/10/2020"}	t	9	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
10	2020-10-10	3805.78	0.00	360.98	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/10/2020"}	t	10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
11	2020-10-11	13956.45	0.00	1067.27	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/10/2020"}	t	11	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
12	2020-10-12	7636.23	0.00	678.13	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/10/2020"}	t	12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
13	2020-10-13	178.70	0.00	11.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/10/2020"}	t	13	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
14	2020-10-17	3823.96	0.00	331.71	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/10/2020"}	t	14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
15	2020-10-18	6414.54	0.00	553.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/10/2020"}	t	15	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
16	2020-10-19	758.34	0.00	68.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/10/2020"}	t	16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
17	2020-10-20	2576.80	0.00	227.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/10/2020"}	t	17	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
18	2020-10-21	342.90	0.00	29.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/10/2020"}	t	18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
19	2020-10-22	246.40	0.00	22.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/10/2020"}	t	19	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
20	2020-10-23	606.85	0.00	61.85	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/10/2020"}	t	20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
21	2020-10-24	3824.65	0.00	335.85	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/10/2020"}	t	21	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
22	2020-10-25	3214.36	0.00	265.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/10/2020"}	t	22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
23	2020-10-26	922.97	0.00	83.97	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/10/2020"}	t	23	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
24	2020-10-27	778.10	0.00	68.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/10/2020"}	t	24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
25	2020-10-28	3337.86	0.00	301.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/10/2020"}	t	25	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
26	2020-10-29	1326.92	0.00	117.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/10/2020"}	t	26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
27	2020-10-30	3492.30	0.00	82.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/10/2020"}	t	27	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
28	2020-10-31	2590.02	0.00	208.82	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/10/2020"}	t	28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
29	2020-11-01	3848.40	0.00	347.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/11/2020"}	t	29	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
30	2020-11-02	7242.09	0.00	638.19	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/11/2020"}	t	30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
31	2020-11-03	381.70	0.00	34.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/11/2020"}	t	31	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
32	2020-11-05	412.50	0.00	37.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/11/2020"}	t	32	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
33	2020-11-06	764.88	0.00	69.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/11/2020"}	t	33	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
34	2020-11-07	7738.53	0.00	681.23	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/11/2020"}	t	34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
35	2020-11-08	10042.60	0.00	856.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/11/2020"}	t	35	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
36	2020-11-11	1222.80	0.00	45.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/11/2020"}	t	36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
37	2020-11-12	142.34	0.00	12.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/11/2020"}	t	37	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
38	2020-11-13	341.90	0.00	28.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/11/2020"}	t	38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
39	2020-11-14	6753.46	0.00	586.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/11/2020"}	t	39	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
40	2020-11-15	6356.99	0.00	549.09	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/11/2020"}	t	40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
41	2020-11-16	733.43	0.00	66.43	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/11/2020"}	t	41	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
42	2020-11-20	1021.47	0.00	87.77	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/11/2020"}	t	42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
43	2020-11-21	3564.64	0.00	295.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/11/2020"}	t	43	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
44	2020-11-22	5792.57	0.00	504.87	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/11/2020"}	t	44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
45	2020-11-23	1068.03	0.00	104.03	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/11/2020"}	t	45	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
46	2020-11-27	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/11/2020"}	t	46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
47	2020-11-28	6143.50	0.00	517.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/11/2020"}	t	47	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
48	2020-11-29	5244.04	0.00	467.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/11/2020"}	t	48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
49	2020-11-30	5341.60	0.00	485.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/11/2020"}	t	49	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
50	2020-12-01	229.90	0.00	20.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/12/2020"}	t	50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
51	2020-12-02	463.98	0.00	42.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/12/2020"}	t	51	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
52	2020-12-03	1186.00	0.00	110.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/12/2020"}	t	52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
53	2020-12-04	1554.00	0.00	123.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/12/2020"}	t	53	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
54	2020-12-05	1120.68	0.00	101.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/12/2020"}	t	54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
55	2020-12-11	1122.55	0.00	102.05	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/12/2020"}	t	55	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
56	2020-12-12	5590.69	0.00	508.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/12/2020"}	t	56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
57	2020-12-13	8783.62	0.00	768.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/12/2020"}	t	57	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
58	2020-12-20	1508.03	0.00	137.09	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/12/2020"}	t	58	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
59	2020-12-26	7976.28	0.00	680.75	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/12/2020"}	t	59	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
60	2020-12-27	1783.08	0.00	162.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/12/2020"}	t	60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
61	2020-12-28	5663.50	0.00	512.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/12/2020"}	t	61	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
62	2020-12-29	6804.36	0.00	603.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/12/2020"}	t	62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
63	2020-12-30	10614.94	0.00	939.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/12/2020"}	t	63	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
64	2020-12-31	11978.78	0.00	691.98	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/12/2020"}	t	64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
65	2021-01-01	7979.13	0.00	716.65	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/01/2021"}	t	65	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
66	2021-01-02	16549.75	0.00	1445.43	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/01/2021"}	t	66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
67	2021-01-03	15306.41	0.00	1383.31	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/01/2021"}	t	67	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
68	2021-01-04	6351.50	0.00	534.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/01/2021"}	t	68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
69	2021-01-05	5595.44	0.00	516.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/01/2021"}	t	69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
70	2021-01-06	1644.49	0.00	149.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/01/2021"}	t	70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
71	2021-01-07	4767.49	0.00	433.41	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/01/2021"}	t	71	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
72	2021-01-08	6810.50	0.00	616.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/01/2021"}	t	72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
73	2021-01-09	9943.22	0.00	870.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/01/2021"}	t	73	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
74	2021-01-10	11459.12	0.00	955.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/01/2021"}	t	74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
75	2021-01-11	3338.94	0.00	303.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/01/2021"}	t	75	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
76	2021-01-12	4785.64	0.00	424.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/01/2021"}	t	76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
77	2021-01-13	360.80	0.00	32.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/01/2021"}	t	77	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
78	2021-01-14	4064.98	0.00	364.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/01/2021"}	t	78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
79	2021-01-15	6000.18	0.00	539.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/01/2021"}	t	79	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
80	2021-01-16	10267.43	0.00	893.95	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/01/2021"}	t	80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
81	2021-01-19	493.90	0.00	44.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/01/2021"}	t	81	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
82	2021-01-23	1597.28	0.00	143.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/01/2021"}	t	82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
83	2021-01-26	2686.75	0.00	244.25	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/01/2021"}	t	83	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
84	2021-01-27	4148.76	0.00	377.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/01/2021"}	t	84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
85	2021-01-28	2981.00	0.00	271.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/01/2021"}	t	85	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
86	2021-01-29	2747.80	0.00	249.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/01/2021"}	t	86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
87	2021-01-30	4138.96	0.00	364.36	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/01/2021"}	t	87	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
88	2021-01-31	9687.37	0.00	880.67	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/01/2021"}	t	88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
89	2021-02-02	6176.11	0.00	557.37	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/02/2021"}	t	89	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
90	2021-02-03	1404.04	0.00	127.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/02/2021"}	t	90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
91	2021-02-05	3268.69	0.00	294.79	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/02/2021"}	t	91	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
92	2021-02-06	4611.80	0.00	382.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/02/2021"}	t	92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
93	2021-02-07	10462.04	0.00	951.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/02/2021"}	t	93	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
94	2021-02-08	2681.90	0.00	242.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/02/2021"}	t	94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
95	2021-02-10	2055.70	0.00	181.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/02/2021"}	t	95	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
96	2021-02-12	685.30	0.00	62.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/02/2021"}	t	96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
97	2021-02-13	9835.84	0.00	837.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/02/2021"}	t	97	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
98	2021-02-14	11456.08	0.00	1034.68	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/02/2021"}	t	98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
99	2021-02-15	5831.89	0.00	525.37	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/02/2021"}	t	99	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
100	2021-02-16	8700.50	0.00	780.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/02/2021"}	t	100	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
101	2021-02-17	3646.10	0.00	305.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/02/2021"}	t	101	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
102	2021-02-19	2813.16	0.00	254.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/02/2021"}	t	102	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
103	2021-02-20	11157.69	0.00	1014.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/02/2021"}	t	103	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
104	2021-02-21	13430.10	0.00	1197.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/02/2021"}	t	104	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
105	2021-03-28	6979.82	0.00	380.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/03/2021"}	t	105	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
106	2021-04-02	2802.13	0.00	241.19	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/04/2021"}	t	106	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
107	2021-04-03	2155.44	0.00	195.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/04/2021"}	t	107	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
108	2021-04-04	2741.00	0.00	245.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/04/2021"}	t	108	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
109	2021-04-10	5848.99	0.00	524.09	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/04/2021"}	t	109	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
110	2021-04-11	7593.60	0.00	674.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/04/2021"}	t	110	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
111	2021-04-16	1379.48	0.00	125.41	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/04/2021"}	t	111	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
112	2021-04-17	1738.84	0.00	148.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/04/2021"}	t	112	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
113	2021-04-18	972.84	0.00	88.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/04/2021"}	t	113	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
114	2021-04-21	876.70	0.00	79.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/04/2021"}	t	114	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
115	2021-04-23	613.50	0.00	52.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/04/2021"}	t	115	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
116	2021-04-24	7510.16	0.00	670.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/04/2021"}	t	116	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
117	2021-04-25	2304.50	0.00	209.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/04/2021"}	t	117	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
118	2021-04-30	1369.06	0.00	124.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/04/2021"}	t	118	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
119	2021-05-01	4101.46	0.00	372.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/05/2021"}	t	119	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
120	2021-05-02	7486.94	0.00	625.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/05/2021"}	t	120	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
121	2021-05-07	314.60	0.00	28.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/05/2021"}	t	121	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
122	2021-05-08	2421.00	0.00	219.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/05/2021"}	t	122	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
123	2021-05-09	2147.09	0.00	195.19	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/05/2021"}	t	123	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
124	2021-05-15	4863.31	0.00	442.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/05/2021"}	t	124	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
125	2021-05-16	6204.44	0.00	564.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/05/2021"}	t	125	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
126	2021-05-22	2743.30	0.00	235.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/05/2021"}	t	126	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
127	2021-05-23	7514.54	0.00	683.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/05/2021"}	t	127	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
128	2021-05-29	1876.05	0.00	170.55	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/05/2021"}	t	128	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
129	2021-05-30	2306.70	0.00	209.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/05/2021"}	t	129	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
130	2021-06-03	4591.40	0.00	417.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/06/2021"}	t	130	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
131	2021-06-04	3309.60	0.00	297.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/06/2021"}	t	131	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
132	2021-06-05	5446.76	0.00	495.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/06/2021"}	t	132	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
133	2021-06-06	1223.24	0.00	106.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/06/2021"}	t	133	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
134	2021-06-12	5590.69	0.00	508.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/06/2021"}	t	134	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
135	2021-06-13	8783.62	0.00	768.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/06/2021"}	t	135	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
136	2021-06-20	1508.03	0.00	137.09	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/06/2021"}	t	136	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
137	2021-06-26	2950.99	0.00	268.27	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/06/2021"}	t	137	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
138	2021-06-27	5236.04	0.00	462.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/06/2021"}	t	138	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
139	2021-07-03	3153.86	0.00	269.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/07/2021"}	t	139	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
140	2021-07-04	6422.46	0.00	583.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/07/2021"}	t	140	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
141	2021-07-10	5809.98	0.00	528.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/07/2021"}	t	141	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
142	2021-07-11	8885.58	0.00	798.78	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/07/2021"}	t	142	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
143	2021-07-17	2666.48	0.00	242.41	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/07/2021"}	t	143	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
144	2021-07-18	5680.40	0.00	516.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/07/2021"}	t	144	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
145	2021-07-24	6361.96	0.00	578.36	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/07/2021"}	t	145	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
146	2021-07-25	9157.25	0.00	832.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/07/2021"}	t	146	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
147	2021-07-31	3172.84	0.00	288.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/07/2021"}	t	147	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
148	2021-08-01	1827.10	0.00	166.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/08/2021"}	t	148	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
149	2021-08-07	2335.08	0.00	212.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/08/2021"}	t	149	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
150	2021-08-08	8426.00	0.00	766.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/08/2021"}	t	150	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
151	2021-08-14	1815.88	0.00	165.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/08/2021"}	t	151	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
152	2021-08-15	4072.55	0.00	351.05	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/08/2021"}	t	152	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
153	2021-08-21	5109.06	0.00	464.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/08/2021"}	t	153	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
154	2021-08-22	9907.38	0.00	892.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/08/2021"}	t	154	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
155	2021-08-28	1906.74	0.00	173.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/08/2021"}	t	155	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
156	2021-08-29	3956.58	0.00	343.78	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/08/2021"}	t	156	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
157	2021-09-04	1899.38	0.00	165.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/09/2021"}	t	157	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
158	2021-09-05	11608.91	0.00	1053.63	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/09/2021"}	t	158	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
159	2021-09-06	1235.30	0.00	112.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/09/2021"}	t	159	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
160	2021-09-11	4512.50	0.00	396.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/09/2021"}	t	160	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
161	2021-09-12	5834.40	0.00	530.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/09/2021"}	t	161	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
162	2021-09-18	3982.22	0.00	362.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/09/2021"}	t	162	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
163	2021-09-19	7136.12	0.00	622.92	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/09/2021"}	t	163	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
164	2021-09-25	5327.74	0.00	484.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/09/2021"}	t	164	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
165	2021-09-26	14094.29	0.00	1279.39	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/09/2021"}	t	165	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
166	2021-09-30	5750.80	0.00	522.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/09/2021"}	t	166	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
167	2021-10-02	3368.64	0.00	306.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/10/2021"}	t	167	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
168	2021-10-03	2866.33	0.00	239.03	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/10/2021"}	t	168	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
169	2021-10-09	335.50	0.00	30.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/10/2021"}	t	169	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
170	2021-10-10	5904.95	0.00	536.81	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/10/2021"}	t	170	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
171	2021-10-11	2119.34	0.00	192.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/10/2021"}	t	171	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
172	2021-10-16	5214.44	0.00	474.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/10/2021"}	t	172	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
173	2021-10-17	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/10/2021"}	t	173	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
174	2021-10-22	5290.12	0.00	480.92	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/10/2021"}	t	174	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
175	2021-10-23	5167.80	0.00	469.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/10/2021"}	t	175	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
176	2021-10-24	2186.80	0.00	198.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/10/2021"}	t	176	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
177	2021-10-26	2626.80	0.00	238.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/10/2021"}	t	177	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
178	2021-10-30	437.80	0.00	39.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/10/2021"}	t	178	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
179	2021-10-31	13804.12	0.00	390.92	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/10/2021"}	t	179	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
180	2021-11-02	11631.04	0.00	1018.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/11/2021"}	t	180	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
181	2021-11-06	1653.30	0.00	150.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/11/2021"}	t	181	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
182	2021-11-07	4748.26	0.00	431.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/11/2021"}	t	182	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
183	2021-11-13	4178.90	0.00	379.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/11/2021"}	t	183	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
184	2021-11-14	11322.04	0.00	995.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/11/2021"}	t	184	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
185	2021-11-15	6046.26	0.00	549.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/11/2021"}	t	185	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
186	2021-11-20	9160.06	0.00	759.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/11/2021"}	t	186	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
187	2021-11-21	17729.91	0.00	1611.81	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/11/2021"}	t	187	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
188	2021-11-27	5593.59	0.00	403.33	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/11/2021"}	t	188	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
189	2021-11-28	8365.85	0.00	753.35	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/11/2021"}	t	189	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
190	2021-11-29	2867.54	0.00	259.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/11/2021"}	t	190	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
191	2021-11-30	16366.20	0.00	215.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/11/2021"}	t	191	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
192	2021-12-03	1205.60	0.00	109.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/12/2021"}	t	192	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
193	2021-12-04	7680.18	0.00	698.21	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/12/2021"}	t	193	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
194	2021-12-05	9742.92	0.00	885.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/12/2021"}	t	194	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
195	2021-12-11	7672.01	0.00	696.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/12/2021"}	t	195	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
196	2021-12-12	6537.23	0.00	594.29	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/12/2021"}	t	196	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
197	2021-12-17	1397.00	0.00	127.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/12/2021"}	t	197	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
198	2021-12-18	4016.10	0.00	365.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/12/2021"}	t	198	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
199	2021-12-19	12962.11	0.00	1178.37	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/12/2021"}	t	199	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
200	2021-12-21	2377.03	0.00	216.09	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/12/2021"}	t	200	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
201	2021-12-24	4541.76	0.00	412.89	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/12/2021"}	t	201	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
202	2021-12-25	11236.99	0.00	1021.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/12/2021"}	t	202	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
203	2021-12-26	10686.10	0.00	941.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/12/2021"}	t	203	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
204	2021-12-27	9273.20	0.00	834.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/12/2021"}	t	204	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
205	2021-12-28	10537.60	0.00	964.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/12/2021"}	t	205	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
206	2021-12-29	10403.58	0.00	945.78	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/12/2021"}	t	206	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
207	2021-12-30	10614.94	0.00	939.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/12/2021"}	t	207	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
208	2021-12-31	14102.45	0.00	647.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/12/2021"}	t	208	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
209	2022-01-01	17522.04	0.00	1581.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/01/2022"}	t	209	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
210	2022-01-02	20527.95	0.00	1850.45	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/01/2022"}	t	210	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
211	2022-01-03	8121.80	0.00	734.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/01/2022"}	t	211	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
212	2022-01-04	3445.42	0.00	313.22	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/01/2022"}	t	212	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
213	2022-01-05	4694.28	0.00	411.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/01/2022"}	t	213	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
214	2022-01-06	785.40	0.00	71.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/01/2022"}	t	214	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
215	2022-01-07	5248.54	0.00	477.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/01/2022"}	t	215	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
216	2022-01-08	7757.44	0.00	703.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/01/2022"}	t	216	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
217	2022-01-09	5801.80	0.00	527.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/01/2022"}	t	217	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
218	2022-01-10	4958.14	0.00	450.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/01/2022"}	t	218	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
219	2022-01-11	4892.78	0.00	444.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/01/2022"}	t	219	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
220	2022-01-12	6090.04	0.00	547.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/01/2022"}	t	220	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
221	2022-01-13	4577.10	0.00	416.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/01/2022"}	t	221	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
222	2022-01-14	5787.54	0.00	511.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/01/2022"}	t	222	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
223	2022-01-15	9596.77	0.00	845.43	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/01/2022"}	t	223	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
224	2022-01-16	11694.20	0.00	1049.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/01/2022"}	t	224	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
225	2022-01-17	3421.14	0.00	274.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/01/2022"}	t	225	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
226	2022-01-18	3514.94	0.00	319.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/01/2022"}	t	226	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
227	2022-01-20	3811.70	0.00	309.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/01/2022"}	t	227	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
228	2022-01-21	4279.00	0.00	389.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/01/2022"}	t	228	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
229	2022-01-22	11476.52	0.00	1043.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/01/2022"}	t	229	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
230	2022-01-23	10092.42	0.00	873.22	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/01/2022"}	t	230	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
231	2022-01-25	2462.46	0.00	223.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/01/2022"}	t	231	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
232	2022-01-26	2530.00	0.00	230.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/01/2022"}	t	232	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
233	2022-01-27	1519.54	0.00	138.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/01/2022"}	t	233	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
234	2022-01-28	643.50	0.00	58.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/01/2022"}	t	234	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
235	2022-01-29	2922.70	0.00	265.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/01/2022"}	t	235	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
236	2022-01-30	4006.00	0.00	358.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/01/2022"}	t	236	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
237	2022-01-31	2304.00	0.00	203.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/01/2022"}	t	237	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
238	2022-02-01	1981.10	0.00	180.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/02/2022"}	t	238	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
239	2022-02-02	3836.54	0.00	345.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/02/2022"}	t	239	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
240	2022-02-03	1659.24	0.00	150.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/02/2022"}	t	240	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
241	2022-02-04	800.80	0.00	72.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/02/2022"}	t	241	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
242	2022-02-05	7376.82	0.00	670.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/02/2022"}	t	242	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
243	2022-02-06	8547.70	0.00	772.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/02/2022"}	t	243	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
244	2022-02-07	2077.90	0.00	188.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/02/2022"}	t	244	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
245	2022-02-08	1795.40	0.00	160.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/02/2022"}	t	245	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
246	2022-02-09	1697.30	0.00	154.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/02/2022"}	t	246	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
247	2022-02-10	2946.00	0.00	264.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/02/2022"}	t	247	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
248	2022-02-11	2822.82	0.00	256.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/02/2022"}	t	248	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
249	2022-02-12	9663.76	0.00	860.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/02/2022"}	t	249	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
250	2022-02-13	15367.10	0.00	1368.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/02/2022"}	t	250	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
251	2022-02-14	529.10	0.00	48.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/02/2022"}	t	251	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
252	2022-02-15	2990.56	0.00	257.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/02/2022"}	t	252	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
253	2022-02-16	3193.74	0.00	290.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/02/2022"}	t	253	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
254	2022-02-17	2438.70	0.00	221.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/02/2022"}	t	254	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
255	2022-02-18	2391.84	0.00	217.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/02/2022"}	t	255	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
256	2022-02-19	9121.62	0.00	814.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/02/2022"}	t	256	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
257	2022-02-20	12606.84	0.00	1141.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/02/2022"}	t	257	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
258	2022-02-21	2780.80	0.00	252.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/02/2022"}	t	258	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
259	2022-02-22	2618.44	0.00	238.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/02/2022"}	t	259	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
260	2022-02-23	1348.60	0.00	122.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/02/2022"}	t	260	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
261	2022-02-24	3819.34	0.00	343.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/02/2022"}	t	261	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
262	2022-02-25	3452.68	0.00	313.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/02/2022"}	t	262	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
263	2022-02-26	11441.86	0.00	1036.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/02/2022"}	t	263	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
264	2022-02-27	17261.20	0.00	1551.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/02/2022"}	t	264	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
265	2022-02-28	8646.83	0.00	773.53	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/02/2022"}	t	265	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
266	2022-03-01	8193.56	0.00	733.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/03/2022"}	t	266	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
267	2022-03-02	3782.90	0.00	343.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/03/2022"}	t	267	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
268	2022-03-04	5677.62	0.00	504.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/03/2022"}	t	268	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
269	2022-03-05	8327.00	0.00	699.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/03/2022"}	t	269	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
270	2022-03-06	9879.06	0.00	896.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/03/2022"}	t	270	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
271	2022-03-07	1461.24	0.00	132.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/03/2022"}	t	271	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
272	2022-03-08	1240.14	0.00	112.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/03/2022"}	t	272	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
273	2022-03-09	1514.42	0.00	137.67	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/03/2022"}	t	273	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
274	2022-03-10	2770.50	0.00	239.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/03/2022"}	t	274	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
275	2022-03-11	1691.06	0.00	151.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/03/2022"}	t	275	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
276	2022-03-13	1005.40	0.00	91.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/03/2022"}	t	276	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
277	2022-03-20	6141.08	0.00	558.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/03/2022"}	t	277	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
278	2022-03-23	2168.10	0.00	197.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/03/2022"}	t	278	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
279	2022-03-25	2711.74	0.00	244.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/03/2022"}	t	279	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
280	2022-03-26	5866.52	0.00	533.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/03/2022"}	t	280	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
281	2022-03-27	9840.16	0.00	894.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/03/2022"}	t	281	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
282	2022-03-28	1640.10	0.00	149.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/03/2022"}	t	282	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
283	2022-04-02	1413.50	0.00	128.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/04/2022"}	t	283	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
284	2022-04-03	1899.04	0.00	172.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/04/2022"}	t	284	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
285	2022-04-05	1133.00	0.00	103.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/04/2022"}	t	285	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
286	2022-04-06	927.30	0.00	84.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/04/2022"}	t	286	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
287	2022-04-08	781.00	0.00	71.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/04/2022"}	t	287	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
288	2022-04-09	2227.49	0.00	202.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/04/2022"}	t	288	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
289	2022-04-10	8614.80	0.00	758.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/04/2022"}	t	289	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
290	2022-04-13	404.80	0.00	36.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/04/2022"}	t	290	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
291	2022-04-14	202.40	0.00	18.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/04/2022"}	t	291	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
292	2022-04-15	3633.38	0.00	317.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/04/2022"}	t	292	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
293	2022-04-16	3216.62	0.00	292.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/04/2022"}	t	293	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
294	2022-04-17	1844.48	0.00	167.68	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/04/2022"}	t	294	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
295	2022-04-19	1823.80	0.00	165.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/04/2022"}	t	295	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
296	2022-04-20	1598.52	0.00	145.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/04/2022"}	t	296	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
297	2022-04-21	8177.84	0.00	743.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/04/2022"}	t	297	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
298	2022-04-22	1819.40	0.00	165.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/04/2022"}	t	298	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
299	2022-04-23	3319.80	0.00	301.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/04/2022"}	t	299	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
300	2022-04-24	10400.72	0.00	945.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/04/2022"}	t	300	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
301	2022-04-25	2282.50	0.00	207.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/04/2022"}	t	301	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
302	2022-04-27	1096.70	0.00	99.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/04/2022"}	t	302	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
303	2022-04-30	2154.46	0.00	195.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/04/2022"}	t	303	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
304	2022-05-01	1034.88	0.00	94.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/05/2022"}	t	304	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
305	2022-05-06	1102.20	0.00	100.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/05/2022"}	t	305	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
306	2022-05-07	5697.01	0.00	517.91	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/05/2022"}	t	306	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
307	2022-05-08	10056.98	0.00	896.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/05/2022"}	t	307	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
308	2022-05-09	1090.10	0.00	99.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/05/2022"}	t	308	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
309	2022-05-10	1513.60	0.00	137.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/05/2022"}	t	309	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
310	2022-05-11	125.40	0.00	11.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/05/2022"}	t	310	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
311	2022-05-13	283.80	0.00	25.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/05/2022"}	t	311	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
312	2022-05-14	3624.50	0.00	329.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/05/2022"}	t	312	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
313	2022-05-15	2500.74	0.00	227.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/05/2022"}	t	313	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
314	2022-05-21	4174.50	0.00	379.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/05/2022"}	t	314	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
315	2022-05-22	5393.71	0.00	495.71	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/05/2022"}	t	315	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
316	2022-05-28	2852.74	0.00	259.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/05/2022"}	t	316	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
317	2022-06-04	3217.94	0.00	292.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/06/2022"}	t	317	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
318	2022-06-05	420.75	0.00	38.25	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/06/2022"}	t	318	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
319	2022-06-11	1455.18	0.00	103.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/06/2022"}	t	319	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
320	2022-06-12	2089.30	0.00	189.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/06/2022"}	t	320	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
321	2022-06-14	294.80	0.00	26.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/06/2022"}	t	321	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
322	2022-06-16	6831.98	0.00	620.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/06/2022"}	t	322	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
323	2022-06-17	951.50	0.00	86.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/06/2022"}	t	323	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
324	2022-06-18	2082.30	0.00	189.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/06/2022"}	t	324	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
325	2022-06-19	2859.34	0.00	259.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/06/2022"}	t	325	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
326	2022-06-24	328.90	0.00	29.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/06/2022"}	t	326	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
327	2022-06-25	1262.36	0.00	114.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/06/2022"}	t	327	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
328	2022-06-26	2270.40	0.00	206.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/06/2022"}	t	328	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
329	2022-06-28	675.40	0.00	61.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/06/2022"}	t	329	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
330	2022-06-29	474.10	0.00	43.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/06/2022"}	t	330	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
331	2022-06-30	1160.50	0.00	105.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/06/2022"}	t	331	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
332	2022-07-01	295.90	0.00	26.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/07/2022"}	t	332	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
333	2022-07-02	2110.20	0.00	187.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/07/2022"}	t	333	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
334	2022-07-03	5661.66	0.00	514.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/07/2022"}	t	334	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
335	2022-07-09	3362.70	0.00	305.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/07/2022"}	t	335	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
336	2022-07-10	5080.24	0.00	461.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/07/2022"}	t	336	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
337	2022-07-15	525.80	0.00	47.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/07/2022"}	t	337	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
338	2022-07-16	2130.70	0.00	193.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/07/2022"}	t	338	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
339	2022-07-17	3099.80	0.00	281.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/07/2022"}	t	339	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
340	2022-07-22	1105.94	0.00	100.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/07/2022"}	t	340	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
341	2022-07-23	6098.62	0.00	554.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/07/2022"}	t	341	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
342	2022-07-24	10401.38	0.00	1074.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/07/2022"}	t	342	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
343	2022-07-26	2143.02	0.00	194.82	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/07/2022"}	t	343	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
344	2022-07-28	3778.28	0.00	343.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/07/2022"}	t	344	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
345	2022-07-29	689.70	0.00	62.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/07/2022"}	t	345	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
346	2022-07-30	3429.14	0.00	311.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/07/2022"}	t	346	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
347	2022-07-31	18386.94	0.00	853.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/07/2022"}	t	347	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
348	2022-08-05	922.90	0.00	83.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/08/2022"}	t	348	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
349	2022-08-06	3751.22	0.00	341.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/08/2022"}	t	349	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
350	2022-08-07	1215.50	0.00	110.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/08/2022"}	t	350	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
351	2022-08-12	334.84	0.00	30.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/08/2022"}	t	351	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
352	2022-08-13	1412.40	0.00	128.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/08/2022"}	t	352	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
353	2022-08-14	8587.09	0.00	774.19	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/08/2022"}	t	353	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
354	2022-08-20	4225.98	0.00	384.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/08/2022"}	t	354	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
355	2022-08-21	6120.40	0.00	556.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/08/2022"}	t	355	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
356	2022-08-26	2882.44	0.00	262.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/08/2022"}	t	356	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
357	2022-08-27	9010.05	0.00	806.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/08/2022"}	t	357	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
358	2022-08-31	2654.50	0.00	42.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/08/2022"}	t	358	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
359	2022-09-02	413.60	0.00	37.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/09/2022"}	t	359	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
360	2022-09-03	970.20	0.00	88.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/09/2022"}	t	360	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
361	2022-09-04	6359.14	0.00	562.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/09/2022"}	t	361	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
362	2022-09-09	3194.84	0.00	290.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/09/2022"}	t	362	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
363	2022-09-11	3773.88	0.00	343.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/09/2022"}	t	363	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
364	2022-09-16	1361.80	0.00	123.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/09/2022"}	t	364	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
365	2022-09-17	4291.54	0.00	390.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/09/2022"}	t	365	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
366	2022-09-18	5997.20	0.00	545.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/09/2022"}	t	366	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
367	2022-09-23	1150.49	0.00	104.59	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/09/2022"}	t	367	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
368	2022-09-24	9505.64	0.00	863.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/09/2022"}	t	368	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
369	2022-09-25	5858.27	0.00	528.57	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/09/2022"}	t	369	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
370	2022-09-30	117.70	0.00	10.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/09/2022"}	t	370	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
371	2022-10-01	3825.58	0.00	347.78	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/10/2022"}	t	371	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
372	2022-10-02	2412.08	0.00	219.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/10/2022"}	t	372	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
373	2022-10-08	10975.80	0.00	997.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/10/2022"}	t	373	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
374	2022-10-09	1373.90	0.00	124.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/10/2022"}	t	374	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
375	2022-10-12	4015.99	0.00	365.09	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/10/2022"}	t	375	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
376	2022-10-15	1556.94	0.00	141.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/10/2022"}	t	376	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
377	2022-10-21	997.70	0.00	90.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/10/2022"}	t	377	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
378	2022-10-22	4942.30	0.00	449.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/10/2022"}	t	378	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
379	2022-10-23	12139.28	0.00	1099.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/10/2022"}	t	379	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
380	2022-10-28	2888.82	0.00	262.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/10/2022"}	t	380	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
381	2022-10-29	6731.41	0.00	611.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/10/2022"}	t	381	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
382	2022-10-30	8685.48	0.00	788.68	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/10/2022"}	t	382	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
383	2022-10-31	1043.90	0.00	94.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/10/2022"}	t	383	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
384	2022-11-01	3950.10	0.00	359.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/11/2022"}	t	384	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
385	2022-11-02	3186.70	0.00	289.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/11/2022"}	t	385	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
386	2022-11-04	879.34	0.00	79.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/11/2022"}	t	386	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
387	2022-11-05	4080.34	0.00	370.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/11/2022"}	t	387	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
388	2022-11-06	6454.54	0.00	585.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/11/2022"}	t	388	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
389	2022-11-12	9930.36	0.00	902.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/11/2022"}	t	389	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
390	2022-11-13	14757.05	0.00	1330.91	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/11/2022"}	t	390	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
391	2022-11-14	3334.32	0.00	303.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/11/2022"}	t	391	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
392	2022-12-09	1901.18	0.00	172.85	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/12/2022"}	t	392	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
393	2022-12-10	8304.34	0.00	754.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/12/2022"}	t	393	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
394	2022-12-11	6836.95	0.00	621.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/12/2022"}	t	394	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
395	2022-12-12	3685.00	0.00	335.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/12/2022"}	t	395	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
396	2022-12-14	3681.72	0.00	309.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/12/2022"}	t	396	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
397	2022-12-15	3175.32	0.00	284.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/12/2022"}	t	397	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
398	2022-12-16	2204.62	0.00	200.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/12/2022"}	t	398	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
399	2022-12-17	4834.40	0.00	434.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/12/2022"}	t	399	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
400	2022-12-22	5458.20	0.00	496.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/12/2022"}	t	400	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
401	2022-12-23	7474.94	0.00	679.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/12/2022"}	t	401	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
402	2022-12-24	7002.60	0.00	636.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/12/2022"}	t	402	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
403	2022-12-25	9273.44	0.00	843.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/12/2022"}	t	403	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
404	2022-12-26	7165.54	0.00	636.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/12/2022"}	t	404	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
405	2022-12-27	7557.00	0.00	687.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/12/2022"}	t	405	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
406	2022-12-28	3475.62	0.00	313.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/12/2022"}	t	406	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
407	2022-12-29	16423.88	0.00	1487.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/12/2022"}	t	407	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
408	2022-12-30	16553.80	0.00	1469.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/12/2022"}	t	408	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
409	2022-12-31	12351.68	0.00	1122.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/12/2022"}	t	409	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
410	2023-01-01	22973.50	0.00	2088.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/01/2023"}	t	410	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
411	2023-01-02	14209.74	0.00	1282.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/01/2023"}	t	411	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
412	2023-01-03	5100.60	0.00	438.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/01/2023"}	t	412	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
413	2023-01-04	3644.52	0.00	331.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/01/2023"}	t	413	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
414	2023-01-05	16706.80	0.00	1518.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/01/2023"}	t	414	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
415	2023-01-06	10453.92	0.00	950.36	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/01/2023"}	t	415	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
416	2023-01-07	13703.14	0.00	1245.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/01/2023"}	t	416	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
417	2023-01-08	19432.98	0.00	1740.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/01/2023"}	t	417	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
418	2023-01-09	11122.26	0.00	999.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/01/2023"}	t	418	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
419	2023-01-10	9671.01	0.00	864.91	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/01/2023"}	t	419	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
420	2023-01-11	6891.86	0.00	620.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/01/2023"}	t	420	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
421	2023-01-12	10372.12	0.00	942.92	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/01/2023"}	t	421	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
422	2023-01-13	9780.98	0.00	889.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/01/2023"}	t	422	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
423	2023-01-14	13724.26	0.00	1313.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/01/2023"}	t	423	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
424	2023-01-15	5578.80	0.00	483.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/01/2023"}	t	424	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
425	2023-01-16	4303.72	0.00	359.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/01/2023"}	t	425	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
426	2023-01-17	4794.90	0.00	435.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/01/2023"}	t	426	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
427	2023-01-18	3457.10	0.00	312.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/01/2023"}	t	427	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
428	2023-02-24	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/02/2023"}	t	428	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
429	2023-05-06	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/05/2023"}	t	429	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
430	2023-05-25	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/05/2023"}	t	430	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
431	2023-06-02	1725.70	0.00	123.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/06/2023"}	t	431	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
432	2023-06-03	3751.38	0.00	340.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/06/2023"}	t	432	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
433	2023-06-04	11037.24	0.00	1001.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/06/2023"}	t	433	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
434	2023-06-07	311.30	0.00	28.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/06/2023"}	t	434	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
435	2023-06-08	9070.84	0.00	818.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/06/2023"}	t	435	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
436	2023-06-10	12829.30	0.00	1145.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/06/2023"}	t	436	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
437	2023-06-17	1588.40	0.00	144.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/06/2023"}	t	437	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
438	2023-06-18	3817.44	0.00	313.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/06/2023"}	t	438	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
439	2023-06-19	515.90	0.00	46.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/06/2023"}	t	439	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
440	2023-06-20	838.20	0.00	76.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/06/2023"}	t	440	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
441	2023-06-21	877.58	0.00	79.78	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/06/2023"}	t	441	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
442	2023-06-22	377.30	0.00	34.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/06/2023"}	t	442	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
443	2023-06-25	11799.04	0.00	1072.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/06/2023"}	t	443	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
444	2023-06-26	591.80	0.00	53.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/06/2023"}	t	444	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
445	2023-06-27	2722.94	0.00	247.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/06/2023"}	t	445	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
446	2023-06-28	400.40	0.00	36.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/06/2023"}	t	446	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
447	2023-07-01	3525.50	0.00	320.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/07/2023"}	t	447	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
448	2023-07-02	5136.34	0.00	466.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/07/2023"}	t	448	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
449	2023-07-04	1095.60	0.00	99.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/07/2023"}	t	449	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
450	2023-07-05	1706.66	0.00	153.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/07/2023"}	t	450	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
451	2023-07-06	1791.24	0.00	162.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/07/2023"}	t	451	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
452	2023-07-07	4212.20	0.00	381.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/07/2023"}	t	452	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
453	2023-07-08	853.60	0.00	77.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/07/2023"}	t	453	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
454	2023-07-09	6697.46	0.00	608.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/07/2023"}	t	454	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
455	2023-07-11	5053.59	0.00	460.57	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/07/2023"}	t	455	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
456	2023-07-12	1756.80	0.00	156.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/07/2023"}	t	456	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
457	2023-07-15	5012.90	0.00	451.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/07/2023"}	t	457	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
458	2023-07-16	4202.13	0.00	377.37	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/07/2023"}	t	458	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
459	2023-07-22	5561.16	0.00	505.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/07/2023"}	t	459	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
460	2023-07-23	10042.56	0.00	912.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/07/2023"}	t	460	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
461	2023-07-24	2803.60	0.00	243.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/07/2023"}	t	461	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
462	2023-07-25	3954.28	0.00	359.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/07/2023"}	t	462	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
463	2023-07-26	2736.80	0.00	248.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/07/2023"}	t	463	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
464	2023-07-29	2877.16	0.00	261.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/07/2023"}	t	464	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
465	2023-07-30	7120.52	0.00	647.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/07/2023"}	t	465	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
466	2023-07-31	1376.10	0.00	125.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/07/2023"}	t	466	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
467	2023-08-01	804.10	0.00	73.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/08/2023"}	t	467	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
468	2023-08-02	565.40	0.00	51.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/08/2023"}	t	468	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
469	2023-08-03	563.20	0.00	51.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/08/2023"}	t	469	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
470	2023-08-04	1366.20	0.00	124.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/08/2023"}	t	470	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
471	2023-08-05	3565.56	0.00	318.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/08/2023"}	t	471	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
472	2023-08-06	9776.90	0.00	880.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/08/2023"}	t	472	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
473	2023-08-11	15.40	0.00	1.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/08/2023"}	t	473	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
474	2023-08-13	2935.46	0.00	266.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/08/2023"}	t	474	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
475	2023-08-14	814.00	0.00	74.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/08/2023"}	t	475	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
476	2023-08-15	2439.69	0.00	221.79	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/08/2023"}	t	476	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
477	2023-08-16	417.34	0.00	37.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/08/2023"}	t	477	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
478	2023-08-17	1853.50	0.00	168.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/08/2023"}	t	478	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
479	2023-08-20	7005.24	0.00	636.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/08/2023"}	t	479	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
480	2023-08-21	848.10	0.00	77.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/08/2023"}	t	480	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
481	2023-08-22	998.80	0.00	90.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/08/2023"}	t	481	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
482	2023-08-23	2121.00	0.00	172.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/08/2023"}	t	482	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
483	2023-08-26	1604.90	0.00	145.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/08/2023"}	t	483	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
484	2023-08-27	2956.80	0.00	268.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/08/2023"}	t	484	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
485	2023-08-30	732.60	0.00	66.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/08/2023"}	t	485	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
486	2023-08-31	1712.70	0.00	155.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/08/2023"}	t	486	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
487	2023-09-01	842.60	0.00	76.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/09/2023"}	t	487	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
488	2023-09-02	220.44	0.00	20.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/09/2023"}	t	488	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
489	2023-09-03	715.00	0.00	65.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/09/2023"}	t	489	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
490	2023-09-20	2807.53	0.00	255.23	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/09/2023"}	t	490	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
491	2023-09-21	894.30	0.00	81.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/09/2023"}	t	491	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
492	2023-09-23	4926.46	0.00	447.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/09/2023"}	t	492	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
493	2023-09-24	4557.30	0.00	414.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/09/2023"}	t	493	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
494	2023-09-30	1285.90	0.00	116.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/09/2023"}	t	494	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
495	2023-10-01	3579.84	0.00	325.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/10/2023"}	t	495	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
496	2023-10-03	1931.60	0.00	175.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/10/2023"}	t	496	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
497	2023-10-10	2137.30	0.00	194.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/10/2023"}	t	497	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
498	2023-10-11	2062.72	0.00	187.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/10/2023"}	t	498	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
499	2023-10-13	552.20	0.00	50.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/10/2023"}	t	499	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
500	2023-10-14	3146.44	0.00	286.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/10/2023"}	t	500	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
501	2023-10-15	4124.78	0.00	374.98	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/10/2023"}	t	501	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
502	2023-10-17	524.70	0.00	47.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/10/2023"}	t	502	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
503	2023-10-21	2383.70	0.00	216.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/10/2023"}	t	503	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
504	2023-10-22	5257.34	0.00	477.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/10/2023"}	t	504	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
505	2023-10-23	663.74	0.00	60.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/10/2023"}	t	505	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
506	2023-10-24	3094.08	0.00	281.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/10/2023"}	t	506	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
507	2023-10-25	1227.38	0.00	111.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/10/2023"}	t	507	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
508	2023-10-27	336.60	0.00	30.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/10/2023"}	t	508	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
509	2023-10-29	10729.14	0.00	899.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/10/2023"}	t	509	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
510	2023-10-30	243.40	0.00	5.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/10/2023"}	t	510	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
511	2023-11-01	564.30	0.00	51.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/11/2023"}	t	511	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
512	2023-11-02	489.50	0.00	44.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/11/2023"}	t	512	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
513	2023-11-03	1104.40	0.00	100.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/11/2023"}	t	513	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
514	2023-11-04	12173.40	0.00	1005.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/11/2023"}	t	514	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
515	2023-11-05	4566.98	0.00	415.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/11/2023"}	t	515	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
516	2023-11-06	802.34	0.00	72.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/11/2023"}	t	516	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
517	2023-11-07	1195.70	0.00	108.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/11/2023"}	t	517	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
518	2023-11-08	2109.80	0.00	191.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/11/2023"}	t	518	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
519	2023-11-09	257.40	0.00	23.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/11/2023"}	t	519	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
520	2023-11-10	3191.98	0.00	290.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/11/2023"}	t	520	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
521	2023-11-11	4195.18	0.00	381.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/11/2023"}	t	521	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
522	2023-11-12	12772.84	0.00	1152.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/11/2023"}	t	522	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
523	2023-11-13	172.70	0.00	15.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/11/2023"}	t	523	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
524	2023-11-15	6165.06	0.00	560.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/11/2023"}	t	524	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
525	2023-11-18	5053.09	0.00	449.19	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/11/2023"}	t	525	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
526	2023-11-19	6512.44	0.00	592.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/11/2023"}	t	526	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
527	2023-11-20	2564.10	0.00	233.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/11/2023"}	t	527	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
528	2023-11-21	2827.66	0.00	257.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/11/2023"}	t	528	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
529	2023-11-22	1495.56	0.00	135.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/11/2023"}	t	529	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
530	2023-11-24	1058.20	0.00	96.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/11/2023"}	t	530	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
531	2023-11-25	9433.25	0.00	833.75	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/11/2023"}	t	531	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
532	2023-11-26	7467.52	0.00	643.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/11/2023"}	t	532	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
533	2023-11-30	1271.60	0.00	115.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/11/2023"}	t	533	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
534	2023-12-01	1896.40	0.00	172.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/12/2023"}	t	534	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
535	2023-12-02	12438.60	0.00	1105.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/12/2023"}	t	535	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
536	2023-12-03	6255.04	0.00	568.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/12/2023"}	t	536	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
537	2023-12-07	1025.20	0.00	93.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/12/2023"}	t	537	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
538	2023-12-09	1352.70	0.00	119.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/12/2023"}	t	538	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
539	2023-12-10	5122.74	0.00	461.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/12/2023"}	t	539	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
540	2023-12-12	2204.40	0.00	200.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/12/2023"}	t	540	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
541	2023-12-13	2844.60	0.00	258.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/12/2023"}	t	541	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
542	2023-12-14	814.00	0.00	74.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/12/2023"}	t	542	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
543	2023-12-15	3968.36	0.00	331.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/12/2023"}	t	543	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
544	2023-12-16	5592.78	0.00	505.98	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/12/2023"}	t	544	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
545	2023-12-17	6894.88	0.00	621.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/12/2023"}	t	545	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
546	2023-12-18	2404.38	0.00	218.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/12/2023"}	t	546	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
547	2023-12-19	4775.88	0.00	397.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/12/2023"}	t	547	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
548	2023-12-20	5155.26	0.00	468.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/12/2023"}	t	548	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
549	2023-12-21	3875.70	0.00	347.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/12/2023"}	t	549	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
550	2023-12-22	5614.44	0.00	509.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/12/2023"}	t	550	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
551	2023-12-23	3431.12	0.00	311.92	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/12/2023"}	t	551	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
552	2023-12-24	6810.44	0.00	609.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/12/2023"}	t	552	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
553	2023-12-25	12089.00	0.00	1099.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/12/2023"}	t	553	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
554	2023-12-26	6158.02	0.00	551.82	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/12/2023"}	t	554	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
555	2023-12-27	11386.12	0.00	1012.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/12/2023"}	t	555	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
556	2023-12-28	14460.76	0.00	1310.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/12/2023"}	t	556	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
557	2023-12-29	13644.07	0.00	1240.37	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/12/2023"}	t	557	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
558	2023-12-30	15293.28	0.00	1370.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/12/2023"}	t	558	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
559	2023-12-31	14598.98	0.00	1327.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/12/2023"}	t	559	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
560	2024-01-01	10082.89	0.00	905.69	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/01/2024"}	t	560	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
561	2024-01-02	3511.86	0.00	319.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/01/2024"}	t	561	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
562	2024-01-03	9200.59	0.00	827.23	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/01/2024"}	t	562	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
563	2024-01-04	10896.08	0.00	955.93	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/01/2024"}	t	563	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
564	2024-01-05	4783.68	0.00	434.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/01/2024"}	t	564	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
565	2024-01-06	11990.76	0.00	1073.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/01/2024"}	t	565	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
566	2024-01-07	23482.57	0.00	2119.87	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/01/2024"}	t	566	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
567	2024-01-08	7627.06	0.00	691.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/01/2024"}	t	567	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
568	2024-01-09	11978.22	0.00	1068.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/01/2024"}	t	568	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
569	2024-01-10	7438.42	0.00	676.22	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/01/2024"}	t	569	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
570	2024-01-11	4423.98	0.00	402.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/01/2024"}	t	570	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
571	2024-01-12	2521.20	0.00	229.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/01/2024"}	t	571	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
572	2024-01-13	11265.10	0.00	1024.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/01/2024"}	t	572	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
573	2024-01-14	20300.79	0.00	1798.49	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/01/2024"}	t	573	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
574	2024-01-15	4029.74	0.00	366.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/01/2024"}	t	574	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
575	2024-01-16	9238.42	0.00	836.22	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/01/2024"}	t	575	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
576	2024-01-17	6859.72	0.00	616.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/01/2024"}	t	576	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
577	2024-01-18	259.16	0.00	23.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/01/2024"}	t	577	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
578	2024-01-19	4925.56	0.00	437.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/01/2024"}	t	578	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
579	2024-01-20	6934.76	0.00	628.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/01/2024"}	t	579	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
580	2024-01-21	738.10	0.00	67.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/01/2024"}	t	580	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
581	2024-01-22	1320.00	0.00	120.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/01/2024"}	t	581	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
582	2024-01-23	5299.96	0.00	473.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/01/2024"}	t	582	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
583	2024-01-24	1781.34	0.00	161.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/01/2024"}	t	583	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
584	2024-01-25	2385.79	0.00	216.89	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/01/2024"}	t	584	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
585	2024-01-26	2450.69	0.00	190.79	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/01/2024"}	t	585	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
586	2024-01-27	4802.38	0.00	436.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/01/2024"}	t	586	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
587	2024-01-28	11509.19	0.00	1046.29	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/01/2024"}	t	587	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
588	2024-01-29	5690.08	0.00	517.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/01/2024"}	t	588	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
589	2024-01-30	4994.00	0.00	454.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/01/2024"}	t	589	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
590	2024-01-31	4258.76	0.00	387.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/01/2024"}	t	590	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
591	2024-02-01	4428.16	0.00	402.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/02/2024"}	t	591	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
592	2024-02-02	4549.94	0.00	411.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/02/2024"}	t	592	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
593	2024-02-03	14232.89	0.00	1272.49	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/02/2024"}	t	593	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
594	2024-02-04	15812.72	0.00	1395.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/02/2024"}	t	594	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
595	2024-02-05	3174.60	0.00	288.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/02/2024"}	t	595	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
596	2024-02-06	3688.08	0.00	335.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/02/2024"}	t	596	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
597	2024-02-07	3829.98	0.00	348.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/02/2024"}	t	597	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
598	2024-02-08	4915.02	0.00	446.82	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/02/2024"}	t	598	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
599	2024-02-09	7042.14	0.00	626.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/02/2024"}	t	599	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
600	2024-02-10	8732.72	0.00	787.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/02/2024"}	t	600	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
601	2024-02-11	17069.42	0.00	1494.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/02/2024"}	t	601	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
602	2024-02-12	13409.68	0.00	1212.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/02/2024"}	t	602	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
603	2024-02-13	10495.87	0.00	954.17	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/02/2024"}	t	603	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
604	2024-02-16	3209.80	0.00	291.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/02/2024"}	t	604	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
605	2024-02-17	6576.24	0.00	597.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/02/2024"}	t	605	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
606	2024-02-18	7887.66	0.00	717.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/02/2024"}	t	606	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
607	2024-02-19	1075.80	0.00	97.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/02/2024"}	t	607	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
608	2024-02-20	4288.24	0.00	389.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/02/2024"}	t	608	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
609	2024-02-21	1864.06	0.00	169.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/02/2024"}	t	609	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
610	2024-02-22	4440.24	0.00	372.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/02/2024"}	t	610	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
611	2024-02-23	5461.96	0.00	480.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/02/2024"}	t	611	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
612	2024-02-24	10440.70	0.00	946.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/02/2024"}	t	612	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
613	2024-02-25	6752.68	0.00	613.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/02/2024"}	t	613	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
614	2024-02-29	2585.00	0.00	235.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/02/2024"}	t	614	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
615	2024-03-01	1802.10	0.00	160.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/03/2024"}	t	615	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
616	2024-03-02	10100.00	0.00	905.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/03/2024"}	t	616	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
617	2024-03-03	12770.34	0.00	1160.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/03/2024"}	t	617	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
618	2024-03-04	671.00	0.00	61.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/03/2024"}	t	618	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
619	2024-03-05	541.20	0.00	49.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/03/2024"}	t	619	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
620	2024-03-06	4180.96	0.00	379.36	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/03/2024"}	t	620	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
621	2024-03-07	1849.98	0.00	168.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/03/2024"}	t	621	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
622	2024-03-08	63.80	0.00	5.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/03/2024"}	t	622	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
623	2024-03-09	4371.28	0.00	387.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/03/2024"}	t	623	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
624	2024-03-10	11881.06	0.00	1017.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/03/2024"}	t	624	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
625	2024-03-12	4401.76	0.00	400.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/03/2024"}	t	625	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
626	2024-03-13	2036.10	0.00	185.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/03/2024"}	t	626	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
627	2024-03-14	3518.02	0.00	319.82	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/03/2024"}	t	627	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
628	2024-03-15	1409.76	0.00	128.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/03/2024"}	t	628	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
629	2024-03-16	7516.76	0.00	674.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/03/2024"}	t	629	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
630	2024-03-17	9878.22	0.00	893.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/03/2024"}	t	630	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
631	2024-03-20	3493.84	0.00	307.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/03/2024"}	t	631	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
632	2024-03-21	345.40	0.00	31.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/03/2024"}	t	632	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
633	2024-03-23	1749.00	0.00	159.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/03/2024"}	t	633	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
634	2024-03-24	4488.44	0.00	408.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/03/2024"}	t	634	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
635	2024-03-25	1744.82	0.00	158.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/03/2024"}	t	635	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
636	2024-03-26	6000.14	0.00	542.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/03/2024"}	t	636	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
637	2024-03-27	1065.68	0.00	96.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/03/2024"}	t	637	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
638	2024-03-28	3344.22	0.00	304.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/03/2024"}	t	638	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
639	2024-03-29	11277.48	0.00	1013.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/03/2024"}	t	639	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
640	2024-03-30	10737.72	0.00	947.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/03/2024"}	t	640	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
641	2024-03-31	8348.84	0.00	743.29	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/03/2024"}	t	641	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
642	2024-04-01	193.60	0.00	17.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/04/2024"}	t	642	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
643	2024-04-03	597.30	0.00	54.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/04/2024"}	t	643	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
644	2024-04-04	1634.60	0.00	148.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/04/2024"}	t	644	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
645	2024-04-06	4049.54	0.00	368.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/04/2024"}	t	645	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
646	2024-04-07	3198.80	0.00	290.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/04/2024"}	t	646	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
647	2024-04-09	2661.76	0.00	239.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/04/2024"}	t	647	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
648	2024-04-10	2987.16	0.00	271.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/04/2024"}	t	648	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
649	2024-04-14	1532.30	0.00	139.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/04/2024"}	t	649	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
650	2024-04-18	1795.20	0.00	163.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/04/2024"}	t	650	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
651	2024-04-19	2445.52	0.00	222.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/04/2024"}	t	651	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
652	2024-04-20	6517.06	0.00	592.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/04/2024"}	t	652	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
653	2024-04-21	11787.60	0.00	1071.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/04/2024"}	t	653	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
654	2024-04-22	2543.64	0.00	231.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/04/2024"}	t	654	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
655	2024-04-23	793.10	0.00	72.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/04/2024"}	t	655	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
656	2024-04-24	805.64	0.00	73.24	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/04/2024"}	t	656	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
657	2024-04-26	510.40	0.00	46.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/04/2024"}	t	657	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
658	2024-04-27	7689.84	0.00	696.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/04/2024"}	t	658	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
659	2024-04-28	2231.24	0.00	202.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/04/2024"}	t	659	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
660	2024-04-30	902.00	0.00	82.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/04/2024"}	t	660	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
661	2024-05-01	7801.39	0.00	709.21	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/05/2024"}	t	661	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
662	2024-05-04	5633.32	0.00	512.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/05/2024"}	t	662	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
663	2024-05-05	10608.88	0.00	963.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/05/2024"}	t	663	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
664	2024-05-06	1850.42	0.00	161.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/05/2024"}	t	664	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
665	2024-05-07	3509.00	0.00	319.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/05/2024"}	t	665	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
666	2024-05-08	2636.92	0.00	239.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/05/2024"}	t	666	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
667	2024-05-11	5414.90	0.00	482.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/05/2024"}	t	667	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
668	2024-05-12	11432.26	0.00	1004.66	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/05/2024"}	t	668	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
669	2024-05-15	682.00	0.00	62.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/05/2024"}	t	669	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
670	2024-05-20	688.60	0.00	62.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/05/2024"}	t	670	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
671	2024-05-21	1947.00	0.00	177.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/05/2024"}	t	671	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
672	2024-05-23	2600.84	0.00	236.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/05/2024"}	t	672	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
673	2024-05-25	1038.18	0.00	94.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/05/2024"}	t	673	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
674	2024-05-26	2887.04	0.00	262.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/05/2024"}	t	674	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
675	2024-05-28	741.40	0.00	67.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/05/2024"}	t	675	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
676	2024-05-30	8973.91	0.00	815.81	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/05/2024"}	t	676	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
677	2024-05-31	5965.30	0.00	542.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/05/2024"}	t	677	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
678	2024-06-01	4553.60	0.00	411.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/06/2024"}	t	678	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
679	2024-06-02	9184.78	0.00	789.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/06/2024"}	t	679	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
680	2024-06-05	399.30	0.00	36.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/06/2024"}	t	680	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
681	2024-06-06	737.00	0.00	67.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/06/2024"}	t	681	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
682	2024-06-07	860.20	0.00	78.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/06/2024"}	t	682	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
683	2024-06-08	3953.50	0.00	357.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/06/2024"}	t	683	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
684	2024-06-09	7852.46	0.00	713.86	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/06/2024"}	t	684	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
685	2024-06-10	1281.94	0.00	116.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/06/2024"}	t	685	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
686	2024-06-11	1389.30	0.00	126.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/06/2024"}	t	686	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
687	2024-06-12	2137.74	0.00	194.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/06/2024"}	t	687	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
688	2024-06-13	559.90	0.00	50.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/06/2024"}	t	688	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
689	2024-06-14	1021.90	0.00	92.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/06/2024"}	t	689	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
690	2024-06-15	7547.54	0.00	686.14	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/06/2024"}	t	690	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
691	2024-06-16	4277.36	0.00	329.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/06/2024"}	t	691	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
692	2024-06-21	496.98	0.00	45.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/06/2024"}	t	692	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
693	2024-06-22	5272.30	0.00	479.30	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/06/2024"}	t	693	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
694	2024-06-23	12971.45	0.00	1163.75	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/06/2024"}	t	694	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
695	2024-06-29	1140.70	0.00	103.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/06/2024"}	t	695	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
696	2024-07-18	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/07/2024"}	t	696	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
697	2024-07-20	2346.83	0.00	207.13	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/07/2024"}	t	697	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
698	2024-07-21	7825.73	0.00	711.43	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/07/2024"}	t	698	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
699	2024-07-22	3261.28	0.00	296.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/07/2024"}	t	699	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
700	2024-07-23	2123.00	0.00	193.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/07/2024"}	t	700	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
701	2024-07-24	2563.00	0.00	233.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/07/2024"}	t	701	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
702	2024-07-25	2313.08	0.00	210.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/07/2024"}	t	702	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
703	2024-07-26	1914.00	0.00	174.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/07/2024"}	t	703	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
704	2024-07-27	6728.73	0.00	608.33	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/07/2024"}	t	704	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
705	2024-07-28	1208.90	0.00	109.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/07/2024"}	t	705	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
706	2024-08-02	924.00	0.00	84.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/08/2024"}	t	706	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
707	2024-08-03	3821.40	0.00	347.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/08/2024"}	t	707	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
708	2024-08-04	4674.23	0.00	424.93	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/08/2024"}	t	708	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
709	2024-08-06	401.50	0.00	36.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/08/2024"}	t	709	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
710	2024-08-09	2572.90	0.00	233.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/08/2024"}	t	710	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
711	2024-08-10	4877.40	0.00	443.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/08/2024"}	t	711	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
712	2024-08-11	7748.18	0.00	704.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/08/2024"}	t	712	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
713	2024-08-14	353.10	0.00	32.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/08/2024"}	t	713	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
714	2024-08-16	853.60	0.00	77.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/08/2024"}	t	714	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
715	2024-08-17	2239.16	0.00	203.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/08/2024"}	t	715	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
716	2024-08-18	3841.20	0.00	349.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/08/2024"}	t	716	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
717	2024-08-19	368.50	0.00	33.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/08/2024"}	t	717	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
718	2024-08-24	1626.90	0.00	147.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/08/2024"}	t	718	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
719	2024-08-25	6209.66	0.00	564.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/08/2024"}	t	719	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
720	2024-08-26	1633.50	0.00	148.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/08/2024"}	t	720	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
721	2024-08-27	349.80	0.00	31.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/08/2024"}	t	721	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
722	2024-08-28	49.50	0.00	4.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/08/2024"}	t	722	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
723	2024-08-29	0.00	0.00	0.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/08/2024"}	t	723	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
724	2024-08-31	2371.76	0.00	215.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/08/2024"}	t	724	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
725	2024-09-01	4964.52	0.00	451.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/09/2024"}	t	725	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
726	2024-09-04	1140.04	0.00	103.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/09/2024"}	t	726	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
727	2024-09-06	420.20	0.00	38.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/09/2024"}	t	727	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
728	2024-09-07	4246.22	0.00	386.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/09/2024"}	t	728	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
729	2024-09-08	13073.72	0.00	1188.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/09/2024"}	t	729	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
730	2024-09-11	2119.92	0.00	192.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/09/2024"}	t	730	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
731	2024-09-12	148.50	0.00	13.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/09/2024"}	t	731	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
732	2024-09-14	813.34	0.00	73.94	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/09/2024"}	t	732	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
733	2024-09-15	214.50	0.00	19.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/09/2024"}	t	733	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
734	2024-09-16	1052.70	0.00	95.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/09/2024"}	t	734	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
735	2024-09-17	2160.40	0.00	196.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/09/2024"}	t	735	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
736	2024-09-18	1194.60	0.00	108.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/09/2024"}	t	736	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
737	2024-09-19	2110.24	0.00	191.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/09/2024"}	t	737	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
738	2024-09-21	2763.86	0.00	251.26	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/09/2024"}	t	738	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
739	2024-09-22	11831.74	0.00	1002.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/09/2024"}	t	739	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
740	2024-09-23	904.20	0.00	82.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/09/2024"}	t	740	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
741	2024-09-24	2042.48	0.00	185.68	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/09/2024"}	t	741	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
742	2024-09-25	790.90	0.00	71.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/09/2024"}	t	742	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
743	2024-09-26	756.36	0.00	68.76	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/09/2024"}	t	743	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
744	2024-09-28	8314.32	0.00	755.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/09/2024"}	t	744	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
745	2024-09-29	12551.92	0.00	1081.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/09/2024"}	t	745	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
746	2024-10-04	420.20	0.00	38.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/10/2024"}	t	746	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
747	2024-10-05	4473.70	0.00	406.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/10/2024"}	t	747	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
748	2024-10-06	13371.84	0.00	1059.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/10/2024"}	t	748	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
749	2024-10-08	539.00	0.00	49.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/10/2024"}	t	749	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
750	2024-10-12	5500.00	0.00	500.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/10/2024"}	t	750	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
751	2024-10-13	12157.20	0.00	1105.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/10/2024"}	t	751	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
752	2024-10-14	447.70	0.00	40.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/10/2024"}	t	752	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
753	2024-10-16	2364.56	0.00	214.96	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/10/2024"}	t	753	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
754	2024-10-17	896.50	0.00	81.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/10/2024"}	t	754	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
755	2024-10-18	392.20	0.00	35.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/10/2024"}	t	755	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
756	2024-10-19	2289.98	0.00	208.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/10/2024"}	t	756	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
757	2024-10-20	6891.72	0.00	626.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/10/2024"}	t	757	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
758	2024-10-22	3532.76	0.00	321.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/10/2024"}	t	758	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
759	2024-10-23	1807.60	0.00	162.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/10/2024"}	t	759	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
760	2024-10-25	3386.24	0.00	307.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/10/2024"}	t	760	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
761	2024-10-26	1595.44	0.00	145.04	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/10/2024"}	t	761	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
762	2024-10-27	2082.74	0.00	189.34	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/10/2024"}	t	762	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
763	2024-10-28	2090.22	0.00	190.02	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/10/2024"}	t	763	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
764	2024-10-29	1511.84	0.00	137.44	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/10/2024"}	t	764	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
765	2024-10-31	1643.40	0.00	149.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/10/2024"}	t	765	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
766	2024-11-01	732.16	0.00	66.56	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/11/2024"}	t	766	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
767	2024-11-02	5573.94	0.00	524.54	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/11/2024"}	t	767	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
768	2024-11-03	671.00	0.00	61.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/11/2024"}	t	768	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
769	2024-11-06	1865.60	0.00	169.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/11/2024"}	t	769	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
770	2024-11-08	314.60	0.00	28.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/11/2024"}	t	770	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
771	2024-11-09	1607.10	0.00	146.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/11/2024"}	t	771	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
772	2024-11-10	15420.20	0.00	1389.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/11/2024"}	t	772	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
773	2024-11-11	3799.40	0.00	345.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/11/2024"}	t	773	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
774	2024-11-13	2725.14	0.00	247.74	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/11/2024"}	t	774	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
775	2024-11-14	3163.60	0.00	287.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/11/2024"}	t	775	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
776	2024-11-15	12083.50	0.00	1098.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/11/2024"}	t	776	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
777	2024-11-16	3947.24	0.00	358.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/11/2024"}	t	777	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
778	2024-11-17	20010.98	0.00	1819.18	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/11/2024"}	t	778	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
779	2024-11-18	5034.92	0.00	457.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/11/2024"}	t	779	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
780	2024-11-19	1140.70	0.00	103.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/11/2024"}	t	780	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
781	2024-11-23	910.80	0.00	82.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/11/2024"}	t	781	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
782	2024-11-24	4912.80	0.00	443.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/11/2024"}	t	782	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
783	2024-11-25	1390.40	0.00	126.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/11/2024"}	t	783	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
784	2024-11-26	33.00	0.00	3.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/11/2024"}	t	784	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
785	2024-11-30	716.10	0.00	65.10	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/11/2024"}	t	785	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
786	2024-12-01	4628.42	0.00	409.22	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/12/2024"}	t	786	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
787	2024-12-05	2357.08	0.00	214.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/12/2024"}	t	787	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
788	2024-12-06	1482.80	0.00	134.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/12/2024"}	t	788	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
789	2024-12-07	1313.40	0.00	119.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/12/2024"}	t	789	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
790	2024-12-08	426.80	0.00	38.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/12/2024"}	t	790	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
791	2024-12-11	2272.60	0.00	206.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/12/2024"}	t	791	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
792	2024-12-12	2161.72	0.00	196.52	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/12/2024"}	t	792	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
793	2024-12-13	1929.62	0.00	175.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/12/2024"}	t	793	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
794	2024-12-14	2248.40	0.00	204.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/12/2024"}	t	794	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
795	2024-12-15	23966.42	0.00	2130.22	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/12/2024"}	t	795	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
796	2024-12-16	3001.68	0.00	272.88	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/12/2024"}	t	796	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
797	2024-12-17	2030.60	0.00	184.60	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/12/2024"}	t	797	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
798	2024-12-18	5419.70	0.00	492.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/12/2024"}	t	798	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
799	2024-12-19	6192.74	0.00	561.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/12/2024"}	t	799	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
800	2024-12-20	6066.06	0.00	551.46	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/12/2024"}	t	800	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
801	2024-12-21	14108.82	0.00	1282.62	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/12/2024"}	t	801	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
802	2024-12-22	757.90	0.00	68.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/12/2024"}	t	802	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
803	2024-12-23	6763.00	0.00	610.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/12/2024"}	t	803	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
804	2024-12-24	1430.00	0.00	130.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/12/2024"}	t	804	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
805	2024-12-25	7096.04	0.00	626.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/12/2024"}	t	805	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
806	2024-12-26	8326.50	0.00	732.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/12/2024"}	t	806	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
807	2024-12-27	25981.39	0.00	2276.49	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/12/2024"}	t	807	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
808	2024-12-28	24374.66	0.00	2153.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/12/2024"}	t	808	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
809	2024-12-29	25304.18	0.00	2263.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/12/2024"}	t	809	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
810	2024-12-30	9969.50	0.00	897.50	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "30/12/2024"}	t	810	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
811	2024-12-31	10191.20	0.00	928.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "31/12/2024"}	t	811	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
812	2025-01-01	21245.92	0.00	1924.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "01/01/2025"}	t	812	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
813	2025-01-02	10761.08	0.00	978.28	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "02/01/2025"}	t	813	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
814	2025-01-03	19020.32	0.00	1699.12	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "03/01/2025"}	t	814	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
815	2025-01-04	18933.88	0.00	1703.08	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "04/01/2025"}	t	815	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
816	2025-01-05	24759.51	0.00	2211.41	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "05/01/2025"}	t	816	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
817	2025-01-06	10422.28	0.00	947.48	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "06/01/2025"}	t	817	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
818	2025-01-07	14260.92	0.00	1241.72	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "07/01/2025"}	t	818	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
819	2025-01-08	8232.40	0.00	748.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "08/01/2025"}	t	819	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
820	2025-01-09	8698.80	0.00	774.80	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "09/01/2025"}	t	820	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
821	2025-01-10	20348.04	0.00	1829.64	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "10/01/2025"}	t	821	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
822	2025-01-11	10418.76	0.00	947.16	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "11/01/2025"}	t	822	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
823	2025-01-12	20185.52	0.00	1728.92	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "12/01/2025"}	t	823	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
824	2025-01-13	11455.95	0.00	1037.45	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "13/01/2025"}	t	824	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
825	2025-01-14	12059.52	0.00	1096.32	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "14/01/2025"}	t	825	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
826	2025-01-15	11254.00	0.00	997.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "15/01/2025"}	t	826	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
827	2025-01-16	876.70	0.00	79.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "16/01/2025"}	t	827	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
828	2025-01-17	7260.00	0.00	660.00	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "17/01/2025"}	t	828	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
829	2025-01-18	17429.24	0.00	1575.84	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "18/01/2025"}	t	829	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
830	2025-01-19	18549.62	0.00	1634.42	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "19/01/2025"}	t	830	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
831	2025-01-20	5160.70	0.00	465.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "20/01/2025"}	t	831	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
832	2025-01-21	13640.65	0.00	1186.15	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "21/01/2025"}	t	832	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
833	2025-01-22	10319.90	0.00	921.90	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "22/01/2025"}	t	833	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
834	2025-01-23	10336.20	0.00	913.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "23/01/2025"}	t	834	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
835	2025-01-24	5550.38	0.00	504.58	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "24/01/2025"}	t	835	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
836	2025-01-25	10914.46	0.00	958.06	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "25/01/2025"}	t	836	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
837	2025-01-26	19043.18	0.00	1683.38	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "26/01/2025"}	t	837	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
838	2025-01-27	8411.70	0.00	745.70	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "27/01/2025"}	t	838	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
839	2025-01-28	8291.40	0.00	743.40	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "28/01/2025"}	t	839	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
840	2025-01-29	1698.20	0.00	151.20	0	1	{"source": "financial_data", "synced_at": "2026-12-30T05:47:13.813352-03:00", "auto_synced": true, "original_full_day": "29/01/2025"}	t	840	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
\.


--
-- Data for Name: daily_payments; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.daily_payments (id, employee_id, payment_date, daily_revenue, base_salary, bonus, deductions, final_amount, calculation_details, payment_status, payment_method, paid_at, notes, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: employee_attendance; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.employee_attendance (id, employee_id, attendance_date, check_in, check_out, hours_worked, status, notes, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: employee_bank_accounts; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.employee_bank_accounts (id, employee_id, bank_id, account_type, agency, account_number, account_digit, pix_key_type, pix_key, qr_code_pix, is_primary, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: employee_performance_metrics; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.employee_performance_metrics (id, employee_id, metric_date, total_earnings, days_worked, average_daily_earnings, total_bonus, total_deductions, performance_score, metrics_details, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: employees; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.employees (id, name, email, phone, photo_url, "position", hire_date, status, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: financial_data; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.financial_data (id, full_day, amount, total, created_at, updated_at) FROM stdin;
1	26/09/2020	494.70	5598.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
2	27/09/2020	266.62	31948.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
3	29/09/2020	96.80	1246.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
4	01/10/2020	209.60	1997.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
5	02/10/2020	52.00	686.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
6	03/10/2020	18.80	295.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
7	04/10/2020	35.98	495.83	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
8	07/10/2020	35.70	397.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
9	09/10/2020	58.50	643.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
10	10/10/2020	360.98	3805.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
11	11/10/2020	1067.27	13956.45	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
12	12/10/2020	678.13	7636.23	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
13	13/10/2020	11.70	178.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
14	17/10/2020	331.71	3823.96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
15	18/10/2020	553.14	6414.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
16	19/10/2020	68.94	758.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
17	20/10/2020	227.80	2576.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
18	21/10/2020	29.90	342.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
19	22/10/2020	22.40	246.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
20	23/10/2020	61.85	606.85	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
21	24/10/2020	335.85	3824.65	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
22	25/10/2020	265.76	3214.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
23	26/10/2020	83.97	922.97	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
24	27/10/2020	68.10	778.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
25	28/10/2020	301.08	3337.86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
26	29/10/2020	117.72	1326.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
27	30/10/2020	82.30	3492.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
28	31/10/2020	208.82	2590.02	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
29	01/11/2020	347.40	3848.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
30	02/11/2020	638.19	7242.09	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
31	03/11/2020	34.70	381.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
32	05/11/2020	37.50	412.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
33	06/11/2020	69.08	764.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
34	07/11/2020	681.23	7738.53	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
35	08/11/2020	856.60	10042.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
36	11/11/2020	45.80	1222.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
37	12/11/2020	12.94	142.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
38	13/11/2020	28.90	341.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
39	14/11/2020	586.86	6753.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
40	15/11/2020	549.09	6356.99	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
41	16/11/2020	66.43	733.43	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
42	20/11/2020	87.77	1021.47	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
43	21/11/2020	295.24	3564.64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
44	22/11/2020	504.87	5792.57	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
45	23/11/2020	104.03	1068.03	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
46	27/11/2020	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
47	28/11/2020	517.52	6143.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
48	29/11/2020	467.84	5244.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
49	30/11/2020	485.60	5341.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
50	01/12/2020	20.90	229.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
51	02/12/2020	42.18	463.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
52	03/12/2020	110.00	1186.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
53	04/12/2020	123.00	1554.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
54	05/12/2020	101.88	1120.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
55	11/12/2020	102.05	1122.55	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
56	12/12/2020	508.24	5590.69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
57	13/12/2020	768.42	8783.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
58	20/12/2020	137.09	1508.03	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
59	26/12/2020	680.75	7976.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
60	27/12/2020	162.10	1783.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
61	28/12/2020	512.50	5663.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
62	29/12/2020	603.08	6804.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
63	30/12/2020	939.54	10614.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
64	31/12/2020	691.98	11978.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
65	01/01/2021	716.65	7979.13	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
66	02/01/2021	1445.43	16549.75	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
67	03/01/2021	1383.31	15306.41	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
68	04/01/2021	534.50	6351.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
69	05/01/2021	516.76	5595.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
70	06/01/2021	149.50	1644.49	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
71	07/01/2021	433.41	4767.49	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
72	08/01/2021	616.50	6810.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
73	09/01/2021	870.02	9943.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
74	10/01/2021	955.74	11459.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
75	11/01/2021	303.54	3338.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
76	12/01/2021	424.84	4785.64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
77	13/01/2021	32.80	360.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
78	14/01/2021	364.00	4064.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
79	15/01/2021	539.38	6000.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
80	16/01/2021	893.95	10267.43	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
81	19/01/2021	44.90	493.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
82	23/01/2021	143.48	1597.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
83	26/01/2021	244.25	2686.75	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
84	27/01/2021	377.16	4148.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
85	28/01/2021	271.00	2981.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
86	29/01/2021	249.80	2747.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
87	30/01/2021	364.36	4138.96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
88	31/01/2021	880.67	9687.37	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
89	02/02/2021	557.37	6176.11	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
90	03/02/2021	127.64	1404.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
91	05/02/2021	294.79	3268.69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
92	06/02/2021	382.80	4611.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
93	07/02/2021	951.64	10462.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
94	08/02/2021	242.90	2681.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
95	10/02/2021	181.70	2055.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
96	12/02/2021	62.30	685.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
97	13/02/2021	837.44	9835.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
98	14/02/2021	1034.68	11456.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
99	15/02/2021	525.37	5831.89	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
100	16/02/2021	780.70	8700.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
101	17/02/2021	305.10	3646.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
102	19/02/2021	254.56	2813.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
103	20/02/2021	1014.34	11157.69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
104	21/02/2021	1197.10	13430.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
105	28/03/2021	380.62	6979.82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
106	02/04/2021	241.19	2802.13	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
107	03/04/2021	195.04	2155.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
108	04/04/2021	245.00	2741.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
109	10/04/2021	524.09	5848.99	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
110	11/04/2021	674.60	7593.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
111	16/04/2021	125.41	1379.48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
112	17/04/2021	148.26	1738.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
113	18/04/2021	88.44	972.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
114	21/04/2021	79.70	876.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
115	23/04/2021	52.50	613.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
116	24/04/2021	670.56	7510.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
117	25/04/2021	209.50	2304.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
118	30/04/2021	124.46	1369.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
119	01/05/2021	372.86	4101.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
120	02/05/2021	625.54	7486.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
121	07/05/2021	28.60	314.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
122	08/05/2021	219.00	2421.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
123	09/05/2021	195.19	2147.09	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
124	15/05/2021	442.12	4863.31	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
125	16/05/2021	564.04	6204.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
126	22/05/2021	235.30	2743.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
127	23/05/2021	683.14	7514.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
128	29/05/2021	170.55	1876.05	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
129	30/05/2021	209.70	2306.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
130	03/06/2021	417.40	4591.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
131	04/06/2021	297.60	3309.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
132	05/06/2021	495.16	5446.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
133	06/06/2021	106.84	1223.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
134	12/06/2021	508.24	5590.69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
135	13/06/2021	768.42	8783.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
136	20/06/2021	137.09	1508.03	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
137	26/06/2021	268.27	2950.99	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
138	27/06/2021	462.64	5236.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
139	03/07/2021	269.26	3153.86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
140	04/07/2021	583.86	6422.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
141	10/07/2021	528.18	5809.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
142	11/07/2021	798.78	8885.58	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
143	17/07/2021	242.41	2666.48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
144	18/07/2021	516.40	5680.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
145	24/07/2021	578.36	6361.96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
146	25/07/2021	832.48	9157.25	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
147	31/07/2021	288.44	3172.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
148	01/08/2021	166.10	1827.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
149	07/08/2021	212.28	2335.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
150	08/08/2021	766.00	8426.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
151	14/08/2021	165.08	1815.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
152	15/08/2021	351.05	4072.55	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
153	21/08/2021	464.46	5109.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
154	22/08/2021	892.58	9907.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
155	28/08/2021	173.34	1906.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
156	29/08/2021	343.78	3956.58	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
157	04/09/2021	165.58	1899.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
158	05/09/2021	1053.63	11608.91	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
159	06/09/2021	112.30	1235.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
160	11/09/2021	396.50	4512.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
161	12/09/2021	530.40	5834.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
162	18/09/2021	362.02	3982.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
163	19/09/2021	622.92	7136.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
164	25/09/2021	484.34	5327.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
165	26/09/2021	1279.39	14094.29	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
166	30/09/2021	522.80	5750.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
167	02/10/2021	306.24	3368.64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
168	03/10/2021	239.03	2866.33	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
169	09/10/2021	30.50	335.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
170	10/10/2021	536.81	5904.95	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
171	11/10/2021	192.66	2119.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
172	16/10/2021	474.04	5214.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
173	17/10/2021	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
174	22/10/2021	480.92	5290.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
175	23/10/2021	469.80	5167.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
176	24/10/2021	198.80	2186.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
177	26/10/2021	238.80	2626.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
178	30/10/2021	39.80	437.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
179	31/10/2021	390.92	13804.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
180	02/11/2021	1018.32	11631.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
181	06/11/2021	150.30	1653.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
182	07/11/2021	431.66	4748.26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
183	13/11/2021	379.90	4178.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
184	14/11/2021	995.04	11322.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
185	15/11/2021	549.66	6046.26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
186	20/11/2021	759.46	9160.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
187	21/11/2021	1611.81	17729.91	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
188	27/11/2021	403.33	5593.59	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
189	28/11/2021	753.35	8365.85	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
190	29/11/2021	259.14	2867.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
191	30/11/2021	215.20	16366.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
192	03/12/2021	109.60	1205.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
193	04/12/2021	698.21	7680.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
194	05/12/2021	885.72	9742.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
195	11/12/2021	696.00	7672.01	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
196	12/12/2021	594.29	6537.23	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
197	17/12/2021	127.00	1397.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
198	18/12/2021	365.10	4016.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
199	19/12/2021	1178.37	12962.11	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
200	21/12/2021	216.09	2377.03	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
201	24/12/2021	412.89	4541.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
202	25/12/2021	1021.54	11236.99	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
203	26/12/2021	941.10	10686.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
204	27/12/2021	834.40	9273.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
205	28/12/2021	964.60	10537.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
206	29/12/2021	945.78	10403.58	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
207	30/12/2021	939.54	10614.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
208	31/12/2021	647.50	14102.45	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
209	01/01/2022	1581.64	17522.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
210	02/01/2022	1850.45	20527.95	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
211	03/01/2022	734.80	8121.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
212	04/01/2022	313.22	3445.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
213	05/01/2022	411.48	4694.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
214	06/01/2022	71.40	785.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
215	07/01/2022	477.14	5248.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
216	08/01/2022	703.04	7757.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
217	09/01/2022	527.44	5801.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
218	10/01/2022	450.74	4958.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
219	11/01/2022	444.80	4892.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
220	12/01/2022	547.64	6090.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
221	13/01/2022	416.10	4577.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
222	14/01/2022	511.14	5787.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
223	15/01/2022	845.43	9596.77	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
224	16/01/2022	1049.20	11694.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
225	17/01/2022	274.74	3421.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
226	18/01/2022	319.54	3514.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
227	20/01/2022	309.70	3811.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
228	21/01/2022	389.00	4279.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
229	22/01/2022	1043.32	11476.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
230	23/01/2022	873.22	10092.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
231	25/01/2022	223.86	2462.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
232	26/01/2022	230.00	2530.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
233	27/01/2022	138.14	1519.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
234	28/01/2022	58.50	643.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
235	29/01/2022	265.70	2922.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
236	30/01/2022	358.00	4006.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
237	31/01/2022	203.00	2304.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
238	01/02/2022	180.10	1981.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
239	02/02/2022	345.14	3836.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
240	03/02/2022	150.84	1659.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
241	04/02/2022	72.80	800.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
242	05/02/2022	670.62	7376.82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
243	06/02/2022	772.70	8547.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
244	07/02/2022	188.90	2077.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
245	08/02/2022	160.00	1795.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
246	09/02/2022	154.30	1697.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
247	10/02/2022	264.00	2946.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
248	11/02/2022	256.62	2822.82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
249	12/02/2022	860.16	9663.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
250	13/02/2022	1368.70	15367.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
251	14/02/2022	48.10	529.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
252	15/02/2022	257.96	2990.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
253	16/02/2022	290.34	3193.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
254	17/02/2022	221.70	2438.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
255	18/02/2022	217.44	2391.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
256	19/02/2022	814.42	9121.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
257	20/02/2022	1141.44	12606.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
258	21/02/2022	252.80	2780.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
259	22/02/2022	238.04	2618.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
260	23/02/2022	122.60	1348.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
261	24/02/2022	343.94	3819.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
262	25/02/2022	313.88	3452.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
263	26/02/2022	1036.26	11441.86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
264	27/02/2022	1551.60	17261.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
265	28/02/2022	773.53	8646.83	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
266	01/03/2022	733.96	8193.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
267	02/03/2022	343.90	3782.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
268	04/03/2022	504.42	5677.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
269	05/03/2022	699.00	8327.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
270	06/03/2022	896.46	9879.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
271	07/03/2022	132.84	1461.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
272	08/03/2022	112.74	1240.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
273	09/03/2022	137.67	1514.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
274	10/03/2022	239.50	2770.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
275	11/03/2022	151.46	1691.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
276	13/03/2022	91.40	1005.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
277	20/03/2022	558.28	6141.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
278	23/03/2022	197.10	2168.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
279	25/03/2022	244.34	2711.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
280	26/03/2022	533.32	5866.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
281	27/03/2022	894.56	9840.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
282	28/03/2022	149.10	1640.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
283	02/04/2022	128.50	1413.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
284	03/04/2022	172.64	1899.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
285	05/04/2022	103.00	1133.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
286	06/04/2022	84.30	927.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
287	08/04/2022	71.00	781.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
288	09/04/2022	202.50	2227.49	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
289	10/04/2022	758.80	8614.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
290	13/04/2022	36.80	404.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
291	14/04/2022	18.40	202.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
292	15/04/2022	317.58	3633.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
293	16/04/2022	292.42	3216.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
294	17/04/2022	167.68	1844.48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
295	19/04/2022	165.80	1823.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
296	20/04/2022	145.32	1598.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
297	21/04/2022	743.44	8177.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
298	22/04/2022	165.40	1819.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
299	23/04/2022	301.80	3319.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
300	24/04/2022	945.52	10400.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
301	25/04/2022	207.50	2282.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
302	27/04/2022	99.70	1096.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
303	30/04/2022	195.86	2154.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
304	01/05/2022	94.08	1034.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
305	06/05/2022	100.20	1102.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
306	07/05/2022	517.91	5697.01	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
307	08/05/2022	896.18	10056.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
308	09/05/2022	99.10	1090.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
309	10/05/2022	137.60	1513.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
310	11/05/2022	11.40	125.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
311	13/05/2022	25.80	283.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
312	14/05/2022	329.50	3624.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
313	15/05/2022	227.34	2500.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
314	21/05/2022	379.50	4174.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
315	22/05/2022	495.71	5393.71	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
316	28/05/2022	259.34	2852.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
317	04/06/2022	292.54	3217.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
318	05/06/2022	38.25	420.75	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
319	11/06/2022	103.38	1455.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
320	12/06/2022	189.30	2089.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
321	14/06/2022	26.80	294.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
322	16/06/2022	620.18	6831.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
323	17/06/2022	86.50	951.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
324	18/06/2022	189.30	2082.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
325	19/06/2022	259.94	2859.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
326	24/06/2022	29.90	328.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
327	25/06/2022	114.76	1262.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
328	26/06/2022	206.40	2270.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
329	28/06/2022	61.40	675.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
330	29/06/2022	43.10	474.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
331	30/06/2022	105.50	1160.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
332	01/07/2022	26.90	295.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
333	02/07/2022	187.20	2110.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
334	03/07/2022	514.70	5661.66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
335	09/07/2022	305.70	3362.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
336	10/07/2022	461.84	5080.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
337	15/07/2022	47.80	525.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
338	16/07/2022	193.70	2130.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
339	17/07/2022	281.80	3099.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
340	22/07/2022	100.54	1105.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
341	23/07/2022	554.42	6098.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
342	24/07/2022	1074.58	10401.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
343	26/07/2022	194.82	2143.02	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
344	28/07/2022	343.48	3778.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
345	29/07/2022	62.70	689.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
346	30/07/2022	311.74	3429.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
347	31/07/2022	853.54	18386.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
348	05/08/2022	83.90	922.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
349	06/08/2022	341.02	3751.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
350	07/08/2022	110.50	1215.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
351	12/08/2022	30.44	334.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
352	13/08/2022	128.40	1412.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
353	14/08/2022	774.19	8587.09	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
354	20/08/2022	384.18	4225.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
355	21/08/2022	556.40	6120.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
356	26/08/2022	262.04	2882.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
357	27/08/2022	806.28	9010.05	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
358	31/08/2022	42.50	2654.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
359	02/09/2022	37.60	413.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
360	03/09/2022	88.20	970.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
361	04/09/2022	562.74	6359.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
362	09/09/2022	290.44	3194.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
363	11/09/2022	343.08	3773.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
364	16/09/2022	123.80	1361.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
365	17/09/2022	390.14	4291.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
366	18/09/2022	545.20	5997.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
367	23/09/2022	104.59	1150.49	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
368	24/09/2022	863.24	9505.64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
369	25/09/2022	528.57	5858.27	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
370	30/09/2022	10.70	117.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
371	01/10/2022	347.78	3825.58	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
372	02/10/2022	219.28	2412.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
373	08/10/2022	997.80	10975.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
374	09/10/2022	124.90	1373.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
375	12/10/2022	365.09	4015.99	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
376	15/10/2022	141.54	1556.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
377	21/10/2022	90.70	997.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
378	22/10/2022	449.30	4942.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
379	23/10/2022	1099.48	12139.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
380	28/10/2022	262.62	2888.82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
381	29/10/2022	611.94	6731.41	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
382	30/10/2022	788.68	8685.48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
383	31/10/2022	94.90	1043.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
384	01/11/2022	359.10	3950.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
385	02/11/2022	289.70	3186.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
386	04/11/2022	79.94	879.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
387	05/11/2022	370.94	4080.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
388	06/11/2022	585.14	6454.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
389	12/11/2022	902.76	9930.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
390	13/11/2022	1330.91	14757.05	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
391	14/11/2022	303.12	3334.32	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
392	09/12/2022	172.85	1901.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
393	10/12/2022	754.94	8304.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
394	11/12/2022	621.54	6836.95	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
395	12/12/2022	335.00	3685.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
396	14/12/2022	309.52	3681.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
397	15/12/2022	284.12	3175.32	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
398	16/12/2022	200.42	2204.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
399	17/12/2022	434.40	4834.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
400	22/12/2022	496.20	5458.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
401	23/12/2022	679.54	7474.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
402	24/12/2022	636.60	7002.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
403	25/12/2022	843.04	9273.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
404	26/12/2022	636.14	7165.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
405	27/12/2022	687.00	7557.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
406	28/12/2022	313.42	3475.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
407	29/12/2022	1487.32	16423.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
408	30/12/2022	1469.80	16553.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
409	31/12/2022	1122.88	12351.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
410	01/01/2023	2088.50	22973.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
411	02/01/2023	1282.34	14209.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
412	03/01/2023	438.60	5100.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
413	04/01/2023	331.32	3644.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
414	05/01/2023	1518.80	16706.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
415	06/01/2023	950.36	10453.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
416	07/01/2023	1245.74	13703.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
417	08/01/2023	1740.18	19432.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
418	09/01/2023	999.66	11122.26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
419	10/01/2023	864.91	9671.01	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
420	11/01/2023	620.26	6891.86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
421	12/01/2023	942.92	10372.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
422	13/01/2023	889.18	9780.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
423	14/01/2023	1313.66	13724.26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
424	15/01/2023	483.80	5578.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
425	16/01/2023	359.52	4303.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
426	17/01/2023	435.90	4794.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
427	18/01/2023	312.10	3457.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
428	24/02/2023	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
429	06/05/2023	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
430	25/05/2023	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
431	02/06/2023	123.70	1725.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
432	03/06/2023	340.58	3751.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
433	04/06/2023	1001.84	11037.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
434	07/06/2023	28.30	311.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
435	08/06/2023	818.44	9070.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
436	10/06/2023	1145.30	12829.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
437	17/06/2023	144.40	1588.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
438	18/06/2023	313.04	3817.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
439	19/06/2023	46.90	515.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
440	20/06/2023	76.20	838.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
441	21/06/2023	79.78	877.58	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
442	22/06/2023	34.30	377.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
443	25/06/2023	1072.64	11799.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
444	26/06/2023	53.80	591.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
445	27/06/2023	247.54	2722.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
446	28/06/2023	36.40	400.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
447	01/07/2023	320.50	3525.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
448	02/07/2023	466.94	5136.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
449	04/07/2023	99.60	1095.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
450	05/07/2023	153.06	1706.66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
451	06/07/2023	162.84	1791.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
452	07/07/2023	381.20	4212.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
453	08/07/2023	77.60	853.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
454	09/07/2023	608.86	6697.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
455	11/07/2023	460.57	5053.59	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
456	12/07/2023	156.80	1756.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
457	15/07/2023	451.90	5012.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
458	16/07/2023	377.37	4202.13	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
459	22/07/2023	505.56	5561.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
460	23/07/2023	912.96	10042.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
461	24/07/2023	243.20	2803.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
462	25/07/2023	359.48	3954.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
463	26/07/2023	248.80	2736.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
464	29/07/2023	261.56	2877.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
465	30/07/2023	647.32	7120.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
466	31/07/2023	125.10	1376.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
467	01/08/2023	73.10	804.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
468	02/08/2023	51.40	565.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
469	03/08/2023	51.20	563.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
470	04/08/2023	124.20	1366.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
471	05/08/2023	318.96	3565.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
472	06/08/2023	880.90	9776.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
473	11/08/2023	1.40	15.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
474	13/08/2023	266.86	2935.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
475	14/08/2023	74.00	814.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
476	15/08/2023	221.79	2439.69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
477	16/08/2023	37.94	417.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
478	17/08/2023	168.50	1853.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
479	20/08/2023	636.84	7005.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
480	21/08/2023	77.10	848.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
481	22/08/2023	90.80	998.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
482	23/08/2023	172.00	2121.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
483	26/08/2023	145.90	1604.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
484	27/08/2023	268.80	2956.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
485	30/08/2023	66.60	732.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
486	31/08/2023	155.70	1712.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
487	01/09/2023	76.60	842.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
488	02/09/2023	20.04	220.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
489	03/09/2023	65.00	715.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
490	20/09/2023	255.23	2807.53	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
491	21/09/2023	81.30	894.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
492	23/09/2023	447.86	4926.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
493	24/09/2023	414.30	4557.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
494	30/09/2023	116.90	1285.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
495	01/10/2023	325.44	3579.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
496	03/10/2023	175.60	1931.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
497	10/10/2023	194.30	2137.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
498	11/10/2023	187.52	2062.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
499	13/10/2023	50.20	552.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
500	14/10/2023	286.04	3146.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
501	15/10/2023	374.98	4124.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
502	17/10/2023	47.70	524.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
503	21/10/2023	216.70	2383.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
504	22/10/2023	477.94	5257.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
505	23/10/2023	60.34	663.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
506	24/10/2023	281.28	3094.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
507	25/10/2023	111.58	1227.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
508	27/10/2023	30.60	336.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
509	29/10/2023	899.74	10729.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
510	30/10/2023	5.40	243.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
511	01/11/2023	51.30	564.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
512	02/11/2023	44.50	489.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
513	03/11/2023	100.40	1104.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
514	04/11/2023	1005.40	12173.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
515	05/11/2023	415.18	4566.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
516	06/11/2023	72.94	802.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
517	07/11/2023	108.70	1195.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
518	08/11/2023	191.80	2109.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
519	09/11/2023	23.40	257.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
520	10/11/2023	290.18	3191.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
521	11/11/2023	381.38	4195.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
522	12/11/2023	1152.44	12772.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
523	13/11/2023	15.70	172.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
524	15/11/2023	560.46	6165.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
525	18/11/2023	449.19	5053.09	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
526	19/11/2023	592.04	6512.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
527	20/11/2023	233.10	2564.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
528	21/11/2023	257.06	2827.66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
529	22/11/2023	135.96	1495.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
530	24/11/2023	96.20	1058.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
531	25/11/2023	833.75	9433.25	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
532	26/11/2023	643.32	7467.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
533	30/11/2023	115.60	1271.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
534	01/12/2023	172.40	1896.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
535	02/12/2023	1105.60	12438.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
536	03/12/2023	568.64	6255.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
537	07/12/2023	93.20	1025.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
538	09/12/2023	119.70	1352.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
539	10/12/2023	461.34	5122.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
540	12/12/2023	200.40	2204.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
541	13/12/2023	258.60	2844.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
542	14/12/2023	74.00	814.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
543	15/12/2023	331.76	3968.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
544	16/12/2023	505.98	5592.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
545	17/12/2023	621.08	6894.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
546	18/12/2023	218.58	2404.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
547	19/12/2023	397.08	4775.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
548	20/12/2023	468.66	5155.26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
549	21/12/2023	347.70	3875.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
550	22/12/2023	509.04	5614.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
551	23/12/2023	311.92	3431.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
552	24/12/2023	609.04	6810.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
553	25/12/2023	1099.00	12089.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
554	26/12/2023	551.82	6158.02	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
555	27/12/2023	1012.40	11386.12	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
556	28/12/2023	1310.16	14460.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
557	29/12/2023	1240.37	13644.07	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
558	30/12/2023	1370.26	15293.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
559	31/12/2023	1327.18	14598.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
560	01/01/2024	905.69	10082.89	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
561	02/01/2024	319.26	3511.86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
562	03/01/2024	827.23	9200.59	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
563	04/01/2024	955.93	10896.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
564	05/01/2024	434.88	4783.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
565	06/01/2024	1073.76	11990.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
566	07/01/2024	2119.87	23482.57	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
567	08/01/2024	691.46	7627.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
568	09/01/2024	1068.02	11978.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
569	10/01/2024	676.22	7438.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
570	11/01/2024	402.18	4423.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
571	12/01/2024	229.20	2521.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
572	13/01/2024	1024.10	11265.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
573	14/01/2024	1798.49	20300.79	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
574	15/01/2024	366.34	4029.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
575	16/01/2024	836.22	9238.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
576	17/01/2024	616.12	6859.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
577	18/01/2024	23.56	259.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
578	19/01/2024	437.96	4925.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
579	20/01/2024	628.16	6934.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
580	21/01/2024	67.10	738.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
581	22/01/2024	120.00	1320.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
582	23/01/2024	473.96	5299.96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
583	24/01/2024	161.94	1781.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
584	25/01/2024	216.89	2385.79	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
585	26/01/2024	190.79	2450.69	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
586	27/01/2024	436.58	4802.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
587	28/01/2024	1046.29	11509.19	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
588	29/01/2024	517.28	5690.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
589	30/01/2024	454.00	4994.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
590	31/01/2024	387.16	4258.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
591	01/02/2024	402.56	4428.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
592	02/02/2024	411.54	4549.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
593	03/02/2024	1272.49	14232.89	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
594	04/02/2024	1395.52	15812.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
595	05/02/2024	288.60	3174.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
596	06/02/2024	335.28	3688.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
597	07/02/2024	348.18	3829.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
598	08/02/2024	446.82	4915.02	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
599	09/02/2024	626.74	7042.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
600	10/02/2024	787.52	8732.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
601	11/02/2024	1494.02	17069.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
602	12/02/2024	1212.88	13409.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
603	13/02/2024	954.17	10495.87	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
604	16/02/2024	291.80	3209.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
605	17/02/2024	597.84	6576.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
606	18/02/2024	717.06	7887.66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
607	19/02/2024	97.80	1075.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
608	20/02/2024	389.84	4288.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
609	21/02/2024	169.46	1864.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
610	22/02/2024	372.84	4440.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
611	23/02/2024	480.56	5461.96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
612	24/02/2024	946.70	10440.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
613	25/02/2024	613.88	6752.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
614	29/02/2024	235.00	2585.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
615	01/03/2024	160.10	1802.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
616	02/03/2024	905.00	10100.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
617	03/03/2024	1160.94	12770.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
618	04/03/2024	61.00	671.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
619	05/03/2024	49.20	541.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
620	06/03/2024	379.36	4180.96	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
621	07/03/2024	168.18	1849.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
622	08/03/2024	5.80	63.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
623	09/03/2024	387.48	4371.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
624	10/03/2024	1017.46	11881.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
625	12/03/2024	400.16	4401.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
626	13/03/2024	185.10	2036.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
627	14/03/2024	319.82	3518.02	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
628	15/03/2024	128.16	1409.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
629	16/03/2024	674.16	7516.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
630	17/03/2024	893.94	9878.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
631	20/03/2024	307.44	3493.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
632	21/03/2024	31.40	345.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
633	23/03/2024	159.00	1749.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
634	24/03/2024	408.04	4488.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
635	25/03/2024	158.62	1744.82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
636	26/03/2024	542.74	6000.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
637	27/03/2024	96.88	1065.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
638	28/03/2024	304.02	3344.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
639	29/03/2024	1013.08	11277.48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
640	30/03/2024	947.32	10737.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
641	31/03/2024	743.29	8348.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
642	01/04/2024	17.60	193.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
643	03/04/2024	54.30	597.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
644	04/04/2024	148.60	1634.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
645	06/04/2024	368.14	4049.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
646	07/04/2024	290.80	3198.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
647	09/04/2024	239.16	2661.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
648	10/04/2024	271.56	2987.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
649	14/04/2024	139.30	1532.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
650	18/04/2024	163.20	1795.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
651	19/04/2024	222.32	2445.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
652	20/04/2024	592.46	6517.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
653	21/04/2024	1071.60	11787.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
654	22/04/2024	231.24	2543.64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
655	23/04/2024	72.10	793.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
656	24/04/2024	73.24	805.64	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
657	26/04/2024	46.40	510.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
658	27/04/2024	696.44	7689.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
659	28/04/2024	202.84	2231.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
660	30/04/2024	82.00	902.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
661	01/05/2024	709.21	7801.39	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
662	04/05/2024	512.12	5633.32	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
663	05/05/2024	963.52	10608.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
664	06/05/2024	161.42	1850.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
665	07/05/2024	319.00	3509.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
666	08/05/2024	239.72	2636.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
667	11/05/2024	482.30	5414.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
668	12/05/2024	1004.66	11432.26	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
669	15/05/2024	62.00	682.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
670	20/05/2024	62.60	688.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
671	21/05/2024	177.00	1947.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
672	23/05/2024	236.44	2600.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
673	25/05/2024	94.38	1038.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
674	26/05/2024	262.42	2887.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
675	28/05/2024	67.40	741.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
676	30/05/2024	815.81	8973.91	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
677	31/05/2024	542.30	5965.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
678	01/06/2024	411.60	4553.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
679	02/06/2024	789.70	9184.78	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
680	05/06/2024	36.30	399.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
681	06/06/2024	67.00	737.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
682	07/06/2024	78.20	860.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
683	08/06/2024	357.50	3953.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
684	09/06/2024	713.86	7852.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
685	10/06/2024	116.54	1281.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
686	11/06/2024	126.30	1389.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
687	12/06/2024	194.34	2137.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
688	13/06/2024	50.90	559.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
689	14/06/2024	92.90	1021.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
690	15/06/2024	686.14	7547.54	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
691	16/06/2024	329.76	4277.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
692	21/06/2024	45.18	496.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
693	22/06/2024	479.30	5272.30	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
694	23/06/2024	1163.75	12971.45	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
695	29/06/2024	103.70	1140.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
696	18/07/2024	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
697	20/07/2024	207.13	2346.83	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
698	21/07/2024	711.43	7825.73	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
699	22/07/2024	296.48	3261.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
700	23/07/2024	193.00	2123.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
701	24/07/2024	233.00	2563.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
702	25/07/2024	210.28	2313.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
703	26/07/2024	174.00	1914.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
704	27/07/2024	608.33	6728.73	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
705	28/07/2024	109.90	1208.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
706	02/08/2024	84.00	924.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
707	03/08/2024	347.40	3821.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
708	04/08/2024	424.93	4674.23	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
709	06/08/2024	36.50	401.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
710	09/08/2024	233.90	2572.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
711	10/08/2024	443.40	4877.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
712	11/08/2024	704.38	7748.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
713	14/08/2024	32.10	353.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
714	16/08/2024	77.60	853.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
715	17/08/2024	203.56	2239.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
716	18/08/2024	349.20	3841.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
717	19/08/2024	33.50	368.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
718	24/08/2024	147.90	1626.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
719	25/08/2024	564.06	6209.66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
720	26/08/2024	148.50	1633.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
721	27/08/2024	31.80	349.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
722	28/08/2024	4.50	49.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
723	29/08/2024	0.00	0.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
724	31/08/2024	215.16	2371.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
725	01/09/2024	451.32	4964.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
726	04/09/2024	103.64	1140.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
727	06/09/2024	38.20	420.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
728	07/09/2024	386.02	4246.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
729	08/09/2024	1188.52	13073.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
730	11/09/2024	192.72	2119.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
731	12/09/2024	13.50	148.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
732	14/09/2024	73.94	813.34	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
733	15/09/2024	19.50	214.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
734	16/09/2024	95.70	1052.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
735	17/09/2024	196.40	2160.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
736	18/09/2024	108.60	1194.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
737	19/09/2024	191.84	2110.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
738	21/09/2024	251.26	2763.86	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
739	22/09/2024	1002.06	11831.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
740	23/09/2024	82.20	904.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
741	24/09/2024	185.68	2042.48	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
742	25/09/2024	71.90	790.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
743	26/09/2024	68.76	756.36	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
744	28/09/2024	755.12	8314.32	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
745	29/09/2024	1081.72	12551.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
746	04/10/2024	38.20	420.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
747	05/10/2024	406.70	4473.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
748	06/10/2024	1059.44	13371.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
749	08/10/2024	49.00	539.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
750	12/10/2024	500.00	5500.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
751	13/10/2024	1105.20	12157.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
752	14/10/2024	40.70	447.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
753	16/10/2024	214.96	2364.56	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
754	17/10/2024	81.50	896.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
755	18/10/2024	35.20	392.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
756	19/10/2024	208.18	2289.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
757	20/10/2024	626.52	6891.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
758	22/10/2024	321.16	3532.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
759	23/10/2024	162.60	1807.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
760	25/10/2024	307.84	3386.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
761	26/10/2024	145.04	1595.44	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
762	27/10/2024	189.34	2082.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
763	28/10/2024	190.02	2090.22	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
764	29/10/2024	137.44	1511.84	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
765	31/10/2024	149.40	1643.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
766	01/11/2024	66.56	732.16	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
767	02/11/2024	524.54	5573.94	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
768	03/11/2024	61.00	671.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
769	06/11/2024	169.60	1865.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
770	08/11/2024	28.60	314.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
771	09/11/2024	146.10	1607.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
772	10/11/2024	1389.20	15420.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
773	11/11/2024	345.40	3799.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
774	13/11/2024	247.74	2725.14	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
775	14/11/2024	287.60	3163.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
776	15/11/2024	1098.50	12083.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
777	16/11/2024	358.84	3947.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
778	17/11/2024	1819.18	20010.98	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
779	18/11/2024	457.72	5034.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
780	19/11/2024	103.70	1140.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
781	23/11/2024	82.80	910.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
782	24/11/2024	443.80	4912.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
783	25/11/2024	126.40	1390.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
784	26/11/2024	3.00	33.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
785	30/11/2024	65.10	716.10	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
786	01/12/2024	409.22	4628.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
787	05/12/2024	214.28	2357.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
788	06/12/2024	134.80	1482.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
789	07/12/2024	119.40	1313.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
790	08/12/2024	38.80	426.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
791	11/12/2024	206.60	2272.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
792	12/12/2024	196.52	2161.72	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
793	13/12/2024	175.42	1929.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
794	14/12/2024	204.40	2248.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
795	15/12/2024	2130.22	23966.42	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
796	16/12/2024	272.88	3001.68	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
797	17/12/2024	184.60	2030.60	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
798	18/12/2024	492.70	5419.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
799	19/12/2024	561.32	6192.74	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
800	20/12/2024	551.46	6066.06	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
801	21/12/2024	1282.62	14108.82	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
802	22/12/2024	68.90	757.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
803	23/12/2024	610.00	6763.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
804	24/12/2024	130.00	1430.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
805	25/12/2024	626.64	7096.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
806	26/12/2024	732.50	8326.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
807	27/12/2024	2276.49	25981.39	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
808	28/12/2024	2153.06	24374.66	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
809	29/12/2024	2263.38	25304.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
810	30/12/2024	897.50	9969.50	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
811	31/12/2024	928.20	10191.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
812	01/01/2025	1924.72	21245.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
813	02/01/2025	978.28	10761.08	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
814	03/01/2025	1699.12	19020.32	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
815	04/01/2025	1703.08	18933.88	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
816	05/01/2025	2211.41	24759.51	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
817	06/01/2025	947.48	10422.28	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
818	07/01/2025	1241.72	14260.92	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
819	08/01/2025	748.40	8232.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
820	09/01/2025	774.80	8698.80	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
821	10/01/2025	1829.64	20348.04	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
822	11/01/2025	947.16	10418.76	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
823	12/01/2025	1728.92	20185.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
824	13/01/2025	1037.45	11455.95	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
825	14/01/2025	1096.32	12059.52	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
826	15/01/2025	997.00	11254.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
827	16/01/2025	79.70	876.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
828	17/01/2025	660.00	7260.00	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
829	18/01/2025	1575.84	17429.24	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
830	19/01/2025	1634.42	18549.62	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
831	20/01/2025	465.70	5160.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
832	21/01/2025	1186.15	13640.65	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
833	22/01/2025	921.90	10319.90	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
834	23/01/2025	913.20	10336.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
835	24/01/2025	504.58	5550.38	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
836	25/01/2025	958.06	10914.46	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
837	26/01/2025	1683.38	19043.18	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
838	27/01/2025	745.70	8411.70	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
839	28/01/2025	743.40	8291.40	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
840	29/01/2025	151.20	1698.20	2026-12-30 05:47:13.813352-03	2026-12-30 05:47:13.813352-03
\.


--
-- Data for Name: logs; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.logs (id, user_id, action, entity_type, entity_id, description, ip_address, user_agent, metadata, created_at, username, resource, resource_id, details, severity, category, session_id, execution_time, status, error_message, updated_at) FROM stdin;
\.


--
-- Data for Name: menu_diario; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.menu_diario (id, planejamento_semanal_id, menu_item_id, data_planejada, periodo_refeicao, quantidade_estimada, receita_estimada, status, observacoes, created_at) FROM stdin;
\.


--
-- Data for Name: menu_item_ingredientes; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.menu_item_ingredientes (id, menu_item_id, produto_id, quantidade, unidade, opcional, observacoes, created_at) FROM stdin;
\.


--
-- Data for Name: menu_items; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.menu_items (id, nome, descricao, categoria_id, preco_venda, custo_ingredientes, tempo_preparo, dificuldade, porcoes, score_popularidade, disponivel, destaque, calorias, proteina_g, carboidratos_g, gordura_g, tags, criado_por, ativo, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: movements; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.movements (id, product_id, type, quantity, previous_stock, new_stock, unit_cost, total_cost, notes, supplier, invoice_number, created_by, created_at) FROM stdin;
\.


--
-- Data for Name: payment_audit_log; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.payment_audit_log (id, payment_id, employee_id, action, old_values, new_values, changed_by, ip_address, user_agent, created_at) FROM stdin;
\.


--
-- Data for Name: permissions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.permissions (id, name, description, category, created_at) FROM stdin;
users_view	Ver Usuários	Visualizar lista de usuários	usuarios	2026-12-30 05:47:11.324796-03
users_create	Criar Usuários	Criar novos usuários	usuarios	2026-12-30 05:47:11.324796-03
users_edit	Editar Usuários	Modificar dados dos usuários	usuarios	2026-12-30 05:47:11.324796-03
users_delete	Excluir Usuários	Remover usuários do sistema	usuarios	2026-12-30 05:47:11.324796-03
inventory_view	Ver Estoque	Visualizar produtos e estoque	estoque	2026-12-30 05:47:11.324796-03
inventory_create	Criar Produtos	Adicionar novos produtos	estoque	2026-12-30 05:47:11.324796-03
inventory_edit	Editar Produtos	Modificar dados dos produtos	estoque	2026-12-30 05:47:11.324796-03
inventory_delete	Excluir Produtos	Remover produtos do sistema	estoque	2026-12-30 05:47:11.324796-03
reports_view	Ver Relatórios	Acessar relatórios e análises	relatorios	2026-12-30 05:47:11.324796-03
financial_view	Ver Financeiro	Acessar dados financeiros	financeiro	2026-12-30 05:47:11.324796-03
settings_manage	Gerenciar Config.	Alterar configurações do sistema	sistema	2026-12-30 05:47:11.324796-03
backup_manage	Gerenciar Backup	Criar e restaurar backups	sistema	2026-12-30 05:47:11.324796-03
\.


--
-- Data for Name: planejamento_semanal; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.planejamento_semanal (id, data_inicio, data_fim, status, observacoes, receita_estimada, criado_por, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: produtos; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.produtos (id, nome, categoria_id, preco, custo, current_stock, estoque_atual, min_stock, estoque_minimo, max_stock, unidade, descricao, codigo_barras, ativo, created_by, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: reports; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.reports (id, title, type, filters, data, generated_by, created_at) FROM stdin;
\.


--
-- Data for Name: role_permissions; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.role_permissions (role_id, permission_id, granted, created_at, updated_at) FROM stdin;
admin	users_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	users_create	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	users_edit	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	users_delete	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	inventory_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	inventory_create	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	inventory_edit	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	inventory_delete	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	reports_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	financial_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	settings_manage	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
admin	backup_manage	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	users_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	users_create	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	users_edit	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	users_delete	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	inventory_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	inventory_create	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	inventory_edit	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	inventory_delete	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	reports_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	financial_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	settings_manage	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
manager	backup_manage	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	users_view	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	users_create	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	users_edit	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	users_delete	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	inventory_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	inventory_create	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	inventory_edit	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	inventory_delete	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	reports_view	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	financial_view	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	settings_manage	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
stock_controller	backup_manage	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	users_view	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	users_create	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	users_edit	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	users_delete	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	inventory_view	t	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	inventory_create	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	inventory_edit	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	inventory_delete	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	reports_view	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	financial_view	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	settings_manage	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
user	backup_manage	f	2026-12-30 05:47:11.326997-03	2026-12-30 05:47:11.326997-03
\.


--
-- Data for Name: salary_configs; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.salary_configs (id, "position", calculation_type, fixed_daily_amount, percentage_rate, min_daily_guarantee, max_daily_limit, description, active, created_at, updated_at) FROM stdin;
1	garcom	percentage	0.00	10.00	0.00	\N	Garçons recebem 10% do movimento diário dividido entre todos os garçons ativos	t	2026-12-30 05:47:10.288969-03	2026-12-30 05:47:10.288969-03
2	balconista	percentage	0.00	5.00	80.00	\N	Balconistas recebem 5% do movimento ou R$ 80,00, o que for maior	t	2026-12-30 05:47:10.288969-03	2026-12-30 05:47:10.288969-03
3	barmen	fixed	120.00	0.00	120.00	\N	Barmen recebem salário fixo diário de R$ 120,00	t	2026-12-30 05:47:10.288969-03	2026-12-30 05:47:10.288969-03
4	cozinheiro	fixed	150.00	0.00	150.00	\N	Cozinheiros recebem salário fixo diário de R$ 150,00	t	2026-12-30 05:47:10.288969-03	2026-12-30 05:47:10.288969-03
5	cozinheiro_chef	fixed	250.00	0.00	250.00	\N	Cozinheiro Chef recebe salário fixo diário de R$ 250,00	t	2026-12-30 05:47:10.288969-03	2026-12-30 05:47:10.288969-03
\.


--
-- Data for Name: suppliers; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.suppliers (id, name, contact, phone, email, address, category, status, last_order, products_count, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: support_conversations; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.support_conversations (id, subject, status, created_at) FROM stdin;
\.


--
-- Data for Name: support_messages; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.support_messages (id, conversation_id, sender_id, sender_role, content, created_at) FROM stdin;
\.


--
-- Data for Name: support_participants; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.support_participants (id, conversation_id, user_id, role, created_at) FROM stdin;
\.


--
-- Data for Name: system_alerts; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.system_alerts (id, type, category, title, description, details, icon, resolved, resolved_at, auto_generated, priority, affected_entity, entity_id, action_required, suggested_actions, metadata, created_at, updated_at) FROM stdin;
\.


--
-- Data for Name: user_roles; Type: TABLE DATA; Schema: public; Owner: -
--

COPY public.user_roles (id, name, description, created_at, updated_at) FROM stdin;
admin	Administrador	Acesso total ao sistema	2026-12-30 05:47:11.309506-03	2026-12-30 05:47:11.309506-03
manager	Gerente	Acesso a relatórios e gestão	2026-12-30 05:47:11.309506-03	2026-12-30 05:47:11.309506-03
stock_controller	Controlador de Estoque	Gestão de produtos e estoque	2026-12-30 05:47:11.309506-03	2026-12-30 05:47:11.309506-03
user	Usuário	Acesso básico ao sistema	2026-12-30 05:47:11.309506-03	2026-12-30 05:47:11.309506-03
\.


--
-- Name: banks_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.banks_id_seq', 12, true);


--
-- Name: daily_financial_summary_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.daily_financial_summary_id_seq', 840, true);


--
-- Name: daily_payments_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.daily_payments_id_seq', 1, false);


--
-- Name: employee_attendance_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.employee_attendance_id_seq', 1, false);


--
-- Name: employee_bank_accounts_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.employee_bank_accounts_id_seq', 1, false);


--
-- Name: employee_performance_metrics_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.employee_performance_metrics_id_seq', 1, false);


--
-- Name: employees_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.employees_id_seq', 1, false);


--
-- Name: financial_data_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.financial_data_id_seq', 840, true);


--
-- Name: payment_audit_log_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.payment_audit_log_id_seq', 1, false);


--
-- Name: salary_configs_id_seq; Type: SEQUENCE SET; Schema: public; Owner: -
--

SELECT pg_catalog.setval('public.salary_configs_id_seq', 5, true);


--
-- Name: senhas senhas_pkey; Type: CONSTRAINT; Schema: privado; Owner: -
--

ALTER TABLE ONLY privado.senhas
    ADD CONSTRAINT senhas_pkey PRIMARY KEY (user_id);


--
-- Name: admin_users admin_users_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_users
    ADD CONSTRAINT admin_users_email_key UNIQUE (email);


--
-- Name: admin_users admin_users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_users
    ADD CONSTRAINT admin_users_pkey PRIMARY KEY (id);


--
-- Name: admin_users admin_users_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_users
    ADD CONSTRAINT admin_users_username_key UNIQUE (username);


--
-- Name: api_keys api_keys_key_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_key_key UNIQUE (key);


--
-- Name: api_keys api_keys_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_keys
    ADD CONSTRAINT api_keys_pkey PRIMARY KEY (id);


--
-- Name: api_metrics api_metrics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_metrics
    ADD CONSTRAINT api_metrics_pkey PRIMARY KEY (id);


--
-- Name: api_requests api_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_requests
    ADD CONSTRAINT api_requests_pkey PRIMARY KEY (id);


--
-- Name: app_settings app_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_settings
    ADD CONSTRAINT app_settings_pkey PRIMARY KEY (id);


--
-- Name: app_settings app_settings_user_id_section_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.app_settings
    ADD CONSTRAINT app_settings_user_id_section_key UNIQUE (user_id, section);


--
-- Name: banks banks_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.banks
    ADD CONSTRAINT banks_code_key UNIQUE (code);


--
-- Name: banks banks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.banks
    ADD CONSTRAINT banks_pkey PRIMARY KEY (id);


--
-- Name: categorias categorias_nome_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categorias
    ADD CONSTRAINT categorias_nome_key UNIQUE (nome);


--
-- Name: categorias categorias_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.categorias
    ADD CONSTRAINT categorias_pkey PRIMARY KEY (id);


--
-- Name: daily_financial_summary daily_financial_summary_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_financial_summary
    ADD CONSTRAINT daily_financial_summary_pkey PRIMARY KEY (id);


--
-- Name: daily_financial_summary daily_financial_summary_summary_date_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_financial_summary
    ADD CONSTRAINT daily_financial_summary_summary_date_key UNIQUE (summary_date);


--
-- Name: daily_payments daily_payments_employee_id_payment_date_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_payments
    ADD CONSTRAINT daily_payments_employee_id_payment_date_key UNIQUE (employee_id, payment_date);


--
-- Name: daily_payments daily_payments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_payments
    ADD CONSTRAINT daily_payments_pkey PRIMARY KEY (id);


--
-- Name: employee_attendance employee_attendance_employee_id_attendance_date_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_attendance
    ADD CONSTRAINT employee_attendance_employee_id_attendance_date_key UNIQUE (employee_id, attendance_date);


--
-- Name: employee_attendance employee_attendance_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_attendance
    ADD CONSTRAINT employee_attendance_pkey PRIMARY KEY (id);


--
-- Name: employee_bank_accounts employee_bank_accounts_employee_id_bank_id_agency_account_n_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_bank_accounts
    ADD CONSTRAINT employee_bank_accounts_employee_id_bank_id_agency_account_n_key UNIQUE (employee_id, bank_id, agency, account_number);


--
-- Name: employee_bank_accounts employee_bank_accounts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_bank_accounts
    ADD CONSTRAINT employee_bank_accounts_pkey PRIMARY KEY (id);


--
-- Name: employee_performance_metrics employee_performance_metrics_employee_id_metric_date_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_performance_metrics
    ADD CONSTRAINT employee_performance_metrics_employee_id_metric_date_key UNIQUE (employee_id, metric_date);


--
-- Name: employee_performance_metrics employee_performance_metrics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_performance_metrics
    ADD CONSTRAINT employee_performance_metrics_pkey PRIMARY KEY (id);


--
-- Name: employees employees_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees
    ADD CONSTRAINT employees_email_key UNIQUE (email);


--
-- Name: employees employees_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employees
    ADD CONSTRAINT employees_pkey PRIMARY KEY (id);


--
-- Name: financial_data financial_data_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.financial_data
    ADD CONSTRAINT financial_data_pkey PRIMARY KEY (id);


--
-- Name: logs logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.logs
    ADD CONSTRAINT logs_pkey PRIMARY KEY (id);


--
-- Name: menu_diario menu_diario_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_diario
    ADD CONSTRAINT menu_diario_pkey PRIMARY KEY (id);


--
-- Name: menu_item_ingredientes menu_item_ingredientes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_item_ingredientes
    ADD CONSTRAINT menu_item_ingredientes_pkey PRIMARY KEY (id);


--
-- Name: menu_items menu_items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_items
    ADD CONSTRAINT menu_items_pkey PRIMARY KEY (id);


--
-- Name: movements movements_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.movements
    ADD CONSTRAINT movements_pkey PRIMARY KEY (id);


--
-- Name: payment_audit_log payment_audit_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_audit_log
    ADD CONSTRAINT payment_audit_log_pkey PRIMARY KEY (id);


--
-- Name: permissions permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT permissions_pkey PRIMARY KEY (id);


--
-- Name: planejamento_semanal planejamento_semanal_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planejamento_semanal
    ADD CONSTRAINT planejamento_semanal_pkey PRIMARY KEY (id);


--
-- Name: produtos produtos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.produtos
    ADD CONSTRAINT produtos_pkey PRIMARY KEY (id);


--
-- Name: reports reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_pkey PRIMARY KEY (id);


--
-- Name: role_permissions role_permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_pkey PRIMARY KEY (role_id, permission_id);


--
-- Name: salary_configs salary_configs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_configs
    ADD CONSTRAINT salary_configs_pkey PRIMARY KEY (id);


--
-- Name: salary_configs salary_configs_position_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.salary_configs
    ADD CONSTRAINT salary_configs_position_key UNIQUE ("position");


--
-- Name: suppliers suppliers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.suppliers
    ADD CONSTRAINT suppliers_pkey PRIMARY KEY (id);


--
-- Name: support_conversations support_conversations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_conversations
    ADD CONSTRAINT support_conversations_pkey PRIMARY KEY (id);


--
-- Name: support_messages support_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_pkey PRIMARY KEY (id);


--
-- Name: support_participants support_participants_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_participants
    ADD CONSTRAINT support_participants_pkey PRIMARY KEY (id);


--
-- Name: system_alerts system_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_alerts
    ADD CONSTRAINT system_alerts_pkey PRIMARY KEY (id);


--
-- Name: user_roles user_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.user_roles
    ADD CONSTRAINT user_roles_pkey PRIMARY KEY (id);


--
-- Name: financial_data_dia; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX financial_data_dia ON public.financial_data USING btree (full_day);


--
-- Name: idx_admin_users_role; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_admin_users_role ON public.admin_users USING btree (role);


--
-- Name: idx_daily_financial_summary_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_daily_financial_summary_date ON public.daily_financial_summary USING btree (summary_date);


--
-- Name: idx_daily_financial_summary_synced; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_daily_financial_summary_synced ON public.daily_financial_summary USING btree (synced_with_financial_data);


--
-- Name: idx_daily_payments_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_daily_payments_date ON public.daily_payments USING btree (payment_date);


--
-- Name: idx_daily_payments_date_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_daily_payments_date_status ON public.daily_payments USING btree (payment_date, payment_status);


--
-- Name: idx_daily_payments_employee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_daily_payments_employee ON public.daily_payments USING btree (employee_id);


--
-- Name: idx_daily_payments_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_daily_payments_status ON public.daily_payments USING btree (payment_status);


--
-- Name: idx_employee_attendance_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_attendance_date ON public.employee_attendance USING btree (attendance_date);


--
-- Name: idx_employee_attendance_employee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_attendance_employee ON public.employee_attendance USING btree (employee_id);


--
-- Name: idx_employee_attendance_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_attendance_status ON public.employee_attendance USING btree (status);


--
-- Name: idx_employee_bank_accounts_bank; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_bank_accounts_bank ON public.employee_bank_accounts USING btree (bank_id);


--
-- Name: idx_employee_bank_accounts_employee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_bank_accounts_employee ON public.employee_bank_accounts USING btree (employee_id);


--
-- Name: idx_employee_performance_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_performance_date ON public.employee_performance_metrics USING btree (metric_date);


--
-- Name: idx_employee_performance_employee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employee_performance_employee ON public.employee_performance_metrics USING btree (employee_id);


--
-- Name: idx_employees_email; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employees_email ON public.employees USING btree (email);


--
-- Name: idx_employees_position; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employees_position ON public.employees USING btree ("position");


--
-- Name: idx_employees_status; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_employees_status ON public.employees USING btree (status);


--
-- Name: idx_financial_data_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_financial_data_created_at ON public.financial_data USING btree (created_at);


--
-- Name: idx_financial_data_full_day; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_financial_data_full_day ON public.financial_data USING btree (full_day);


--
-- Name: idx_payment_audit_log_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_payment_audit_log_date ON public.payment_audit_log USING btree (created_at);


--
-- Name: idx_payment_audit_log_employee; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_payment_audit_log_employee ON public.payment_audit_log USING btree (employee_id);


--
-- Name: idx_payment_audit_log_payment; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_payment_audit_log_payment ON public.payment_audit_log USING btree (payment_id);


--
-- Name: idx_role_permissions_permission; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_role_permissions_permission ON public.role_permissions USING btree (permission_id);


--
-- Name: idx_role_permissions_role; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_role_permissions_role ON public.role_permissions USING btree (role_id);


--
-- Name: idx_support_messages_conv; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_messages_conv ON public.support_messages USING btree (conversation_id);


--
-- Name: idx_support_participants_conv; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_support_participants_conv ON public.support_participants USING btree (conversation_id);


--
-- Name: idx_system_alerts_category; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_system_alerts_category ON public.system_alerts USING btree (category);


--
-- Name: idx_system_alerts_created_at; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_system_alerts_created_at ON public.system_alerts USING btree (created_at);


--
-- Name: idx_system_alerts_priority; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_system_alerts_priority ON public.system_alerts USING btree (priority);


--
-- Name: idx_system_alerts_resolved; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_system_alerts_resolved ON public.system_alerts USING btree (resolved);


--
-- Name: idx_system_alerts_type; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_system_alerts_type ON public.system_alerts USING btree (type);


--
-- Name: admin_users guarda_usuario; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guarda_usuario BEFORE UPDATE ON public.admin_users FOR EACH ROW EXECUTE FUNCTION public.guarda_usuario();


--
-- Name: logs log_de_quem; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER log_de_quem BEFORE INSERT ON public.logs FOR EACH ROW EXECUTE FUNCTION public.log_de_quem();


--
-- Name: movements movimento_muda_saldo; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER movimento_muda_saldo BEFORE INSERT ON public.movements FOR EACH ROW WHEN ((pg_trigger_depth() = 0)) EXECUTE FUNCTION public.movimento_muda_saldo();


--
-- Name: produtos saldo_vira_movimento; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER saldo_vira_movimento AFTER INSERT OR UPDATE OF current_stock ON public.produtos FOR EACH ROW WHEN ((pg_trigger_depth() = 0)) EXECUTE FUNCTION public.saldo_vira_movimento();


--
-- Name: daily_payments trigger_daily_payments_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_daily_payments_updated_at BEFORE UPDATE ON public.daily_payments FOR EACH ROW EXECUTE FUNCTION public.update_daily_payments_updated_at();


--
-- Name: employee_bank_accounts trigger_employee_bank_accounts_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_employee_bank_accounts_updated_at BEFORE UPDATE ON public.employee_bank_accounts FOR EACH ROW EXECUTE FUNCTION public.update_employee_bank_accounts_updated_at();


--
-- Name: employees trigger_employees_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_employees_updated_at BEFORE UPDATE ON public.employees FOR EACH ROW EXECUTE FUNCTION public.update_employees_updated_at();


--
-- Name: salary_configs trigger_salary_configs_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_salary_configs_updated_at BEFORE UPDATE ON public.salary_configs FOR EACH ROW EXECUTE FUNCTION public.update_salary_configs_updated_at();


--
-- Name: financial_data trigger_sync_financial_to_payments; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_sync_financial_to_payments AFTER INSERT OR UPDATE ON public.financial_data FOR EACH ROW WHEN ((pg_trigger_depth() = 0)) EXECUTE FUNCTION public.sync_financial_to_employee_payments();


--
-- Name: daily_financial_summary trigger_sync_summary_to_financial; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trigger_sync_summary_to_financial AFTER INSERT OR UPDATE ON public.daily_financial_summary FOR EACH ROW WHEN ((pg_trigger_depth() = 0)) EXECUTE FUNCTION public.sync_daily_financial_summary_to_financial();


--
-- Name: financial_data update_financial_data_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_financial_data_updated_at BEFORE UPDATE ON public.financial_data FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: system_alerts update_system_alerts_updated_at_trigger; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_system_alerts_updated_at_trigger BEFORE UPDATE ON public.system_alerts FOR EACH ROW EXECUTE FUNCTION public.update_system_alerts_updated_at();


--
-- Name: senhas senhas_user_id_fkey; Type: FK CONSTRAINT; Schema: privado; Owner: -
--

ALTER TABLE ONLY privado.senhas
    ADD CONSTRAINT senhas_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.admin_users(id) ON DELETE CASCADE;


--
-- Name: api_metrics api_metrics_api_key_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_metrics
    ADD CONSTRAINT api_metrics_api_key_id_fkey FOREIGN KEY (api_key_id) REFERENCES public.api_keys(id);


--
-- Name: api_requests api_requests_api_key_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_requests
    ADD CONSTRAINT api_requests_api_key_id_fkey FOREIGN KEY (api_key_id) REFERENCES public.api_keys(id);


--
-- Name: daily_financial_summary daily_financial_summary_financial_data_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_financial_summary
    ADD CONSTRAINT daily_financial_summary_financial_data_id_fkey FOREIGN KEY (financial_data_id) REFERENCES public.financial_data(id);


--
-- Name: daily_payments daily_payments_employee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.daily_payments
    ADD CONSTRAINT daily_payments_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id) ON DELETE CASCADE;


--
-- Name: employee_attendance employee_attendance_employee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_attendance
    ADD CONSTRAINT employee_attendance_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id) ON DELETE CASCADE;


--
-- Name: employee_bank_accounts employee_bank_accounts_bank_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_bank_accounts
    ADD CONSTRAINT employee_bank_accounts_bank_id_fkey FOREIGN KEY (bank_id) REFERENCES public.banks(id) ON DELETE RESTRICT;


--
-- Name: employee_bank_accounts employee_bank_accounts_employee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_bank_accounts
    ADD CONSTRAINT employee_bank_accounts_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id) ON DELETE CASCADE;


--
-- Name: employee_performance_metrics employee_performance_metrics_employee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.employee_performance_metrics
    ADD CONSTRAINT employee_performance_metrics_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id) ON DELETE CASCADE;


--
-- Name: logs logs_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.logs
    ADD CONSTRAINT logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.admin_users(id);


--
-- Name: menu_diario menu_diario_menu_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_diario
    ADD CONSTRAINT menu_diario_menu_item_id_fkey FOREIGN KEY (menu_item_id) REFERENCES public.menu_items(id);


--
-- Name: menu_diario menu_diario_planejamento_semanal_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_diario
    ADD CONSTRAINT menu_diario_planejamento_semanal_id_fkey FOREIGN KEY (planejamento_semanal_id) REFERENCES public.planejamento_semanal(id);


--
-- Name: menu_item_ingredientes menu_item_ingredientes_menu_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_item_ingredientes
    ADD CONSTRAINT menu_item_ingredientes_menu_item_id_fkey FOREIGN KEY (menu_item_id) REFERENCES public.menu_items(id);


--
-- Name: menu_item_ingredientes menu_item_ingredientes_produto_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_item_ingredientes
    ADD CONSTRAINT menu_item_ingredientes_produto_id_fkey FOREIGN KEY (produto_id) REFERENCES public.produtos(id);


--
-- Name: menu_items menu_items_categoria_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_items
    ADD CONSTRAINT menu_items_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES public.categorias(id);


--
-- Name: menu_items menu_items_criado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.menu_items
    ADD CONSTRAINT menu_items_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES public.admin_users(id);


--
-- Name: movements movements_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.movements
    ADD CONSTRAINT movements_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.admin_users(id);


--
-- Name: movements movements_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.movements
    ADD CONSTRAINT movements_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.produtos(id);


--
-- Name: payment_audit_log payment_audit_log_changed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_audit_log
    ADD CONSTRAINT payment_audit_log_changed_by_fkey FOREIGN KEY (changed_by) REFERENCES public.admin_users(id);


--
-- Name: payment_audit_log payment_audit_log_employee_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_audit_log
    ADD CONSTRAINT payment_audit_log_employee_id_fkey FOREIGN KEY (employee_id) REFERENCES public.employees(id) ON DELETE CASCADE;


--
-- Name: payment_audit_log payment_audit_log_payment_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payment_audit_log
    ADD CONSTRAINT payment_audit_log_payment_id_fkey FOREIGN KEY (payment_id) REFERENCES public.daily_payments(id) ON DELETE SET NULL;


--
-- Name: planejamento_semanal planejamento_semanal_criado_por_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.planejamento_semanal
    ADD CONSTRAINT planejamento_semanal_criado_por_fkey FOREIGN KEY (criado_por) REFERENCES public.admin_users(id);


--
-- Name: produtos produtos_categoria_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.produtos
    ADD CONSTRAINT produtos_categoria_id_fkey FOREIGN KEY (categoria_id) REFERENCES public.categorias(id);


--
-- Name: produtos produtos_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.produtos
    ADD CONSTRAINT produtos_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.admin_users(id);


--
-- Name: reports reports_generated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reports
    ADD CONSTRAINT reports_generated_by_fkey FOREIGN KEY (generated_by) REFERENCES public.admin_users(id);


--
-- Name: role_permissions role_permissions_permission_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_permission_id_fkey FOREIGN KEY (permission_id) REFERENCES public.permissions(id) ON DELETE CASCADE;


--
-- Name: role_permissions role_permissions_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.user_roles(id) ON DELETE CASCADE;


--
-- Name: support_messages support_messages_conversation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_messages
    ADD CONSTRAINT support_messages_conversation_id_fkey FOREIGN KEY (conversation_id) REFERENCES public.support_conversations(id) ON DELETE CASCADE;


--
-- Name: support_participants support_participants_conversation_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.support_participants
    ADD CONSTRAINT support_participants_conversation_id_fkey FOREIGN KEY (conversation_id) REFERENCES public.support_conversations(id) ON DELETE CASCADE;


--
-- Name: admin_users; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_users ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_users apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.admin_users FOR DELETE TO gestao_equipe USING (((id <> public.eu()) AND public.pode('users_delete'::text)));


--
-- Name: api_keys apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.api_keys FOR DELETE TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: api_metrics apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.api_metrics FOR DELETE TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: api_requests apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.api_requests FOR DELETE TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: app_settings apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.app_settings FOR DELETE TO gestao_equipe USING ((user_id = public.eu()));


--
-- Name: banks apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.banks FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: categorias apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.categorias FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: daily_financial_summary apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.daily_financial_summary FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: daily_payments apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.daily_payments FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employee_attendance apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.employee_attendance FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employee_bank_accounts apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.employee_bank_accounts FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employee_performance_metrics apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.employee_performance_metrics FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employees apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.employees FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: financial_data apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.financial_data FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: logs apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.logs FOR DELETE TO gestao_equipe USING (public.pode('backup_manage'::text));


--
-- Name: menu_diario apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.menu_diario FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: menu_item_ingredientes apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.menu_item_ingredientes FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: menu_items apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.menu_items FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: permissions apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.permissions FOR DELETE TO gestao_equipe USING (public.pode('users_edit'::text));


--
-- Name: planejamento_semanal apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.planejamento_semanal FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: produtos apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.produtos FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: reports apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.reports FOR DELETE TO gestao_equipe USING (public.pode('reports_view'::text));


--
-- Name: role_permissions apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.role_permissions FOR DELETE TO gestao_equipe USING (public.pode('users_edit'::text));


--
-- Name: salary_configs apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.salary_configs FOR DELETE TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: suppliers apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.suppliers FOR DELETE TO gestao_equipe USING (public.pode('inventory_delete'::text));


--
-- Name: support_conversations apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.support_conversations FOR DELETE TO gestao_equipe USING (public.participo(id));


--
-- Name: system_alerts apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.system_alerts FOR DELETE TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: user_roles apagar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY apagar ON public.user_roles FOR DELETE TO gestao_equipe USING (public.pode('users_edit'::text));


--
-- Name: api_keys; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.api_keys ENABLE ROW LEVEL SECURITY;

--
-- Name: api_metrics; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.api_metrics ENABLE ROW LEVEL SECURITY;

--
-- Name: api_requests; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.api_requests ENABLE ROW LEVEL SECURITY;

--
-- Name: app_settings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.app_settings ENABLE ROW LEVEL SECURITY;

--
-- Name: banks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.banks ENABLE ROW LEVEL SECURITY;

--
-- Name: categorias; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.categorias ENABLE ROW LEVEL SECURITY;

--
-- Name: api_keys criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.api_keys FOR INSERT TO gestao_equipe WITH CHECK (public.pode('settings_manage'::text));


--
-- Name: api_metrics criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.api_metrics FOR INSERT TO gestao_equipe WITH CHECK (public.pode('settings_manage'::text));


--
-- Name: api_requests criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.api_requests FOR INSERT TO gestao_equipe WITH CHECK (public.pode('settings_manage'::text));


--
-- Name: app_settings criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.app_settings FOR INSERT TO gestao_equipe WITH CHECK ((user_id = public.eu()));


--
-- Name: banks criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.banks FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: categorias criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.categorias FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: daily_financial_summary criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.daily_financial_summary FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: daily_payments criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.daily_payments FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employee_attendance criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.employee_attendance FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employee_bank_accounts criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.employee_bank_accounts FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employee_performance_metrics criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.employee_performance_metrics FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employees criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.employees FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: financial_data criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.financial_data FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: logs criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.logs FOR INSERT TO gestao_equipe WITH CHECK (((user_id IS NULL) OR (user_id = public.eu())));


--
-- Name: menu_diario criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.menu_diario FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: menu_item_ingredientes criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.menu_item_ingredientes FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: menu_items criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.menu_items FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: movements criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.movements FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: payment_audit_log criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.payment_audit_log FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: permissions criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.permissions FOR INSERT TO gestao_equipe WITH CHECK (public.pode('users_edit'::text));


--
-- Name: planejamento_semanal criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.planejamento_semanal FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: produtos criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.produtos FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: reports criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.reports FOR INSERT TO gestao_equipe WITH CHECK (public.pode('reports_view'::text));


--
-- Name: role_permissions criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.role_permissions FOR INSERT TO gestao_equipe WITH CHECK (public.pode('users_edit'::text));


--
-- Name: salary_configs criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.salary_configs FOR INSERT TO gestao_equipe WITH CHECK (public.pode('financial_view'::text));


--
-- Name: suppliers criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.suppliers FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_create'::text));


--
-- Name: support_conversations criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.support_conversations FOR INSERT TO gestao_equipe WITH CHECK (true);


--
-- Name: support_messages criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.support_messages FOR INSERT TO gestao_equipe WITH CHECK ((public.participo(conversation_id) AND (sender_id = public.eu())));


--
-- Name: support_participants criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.support_participants FOR INSERT TO gestao_equipe WITH CHECK (((user_id = public.eu()) OR public.participo(conversation_id)));


--
-- Name: system_alerts criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.system_alerts FOR INSERT TO gestao_equipe WITH CHECK (public.pode('inventory_view'::text));


--
-- Name: user_roles criar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY criar ON public.user_roles FOR INSERT TO gestao_equipe WITH CHECK (public.pode('users_edit'::text));


--
-- Name: daily_financial_summary; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.daily_financial_summary ENABLE ROW LEVEL SECURITY;

--
-- Name: daily_payments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.daily_payments ENABLE ROW LEVEL SECURITY;

--
-- Name: employee_attendance; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.employee_attendance ENABLE ROW LEVEL SECURITY;

--
-- Name: employee_bank_accounts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.employee_bank_accounts ENABLE ROW LEVEL SECURITY;

--
-- Name: employee_performance_metrics; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.employee_performance_metrics ENABLE ROW LEVEL SECURITY;

--
-- Name: employees; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.employees ENABLE ROW LEVEL SECURITY;

--
-- Name: financial_data; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.financial_data ENABLE ROW LEVEL SECURITY;

--
-- Name: logs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.logs ENABLE ROW LEVEL SECURITY;

--
-- Name: menu_diario; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.menu_diario ENABLE ROW LEVEL SECURITY;

--
-- Name: menu_item_ingredientes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.menu_item_ingredientes ENABLE ROW LEVEL SECURITY;

--
-- Name: menu_items; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.menu_items ENABLE ROW LEVEL SECURITY;

--
-- Name: movements; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.movements ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_users mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.admin_users FOR UPDATE TO gestao_equipe USING (((id = public.eu()) OR public.pode('users_edit'::text))) WITH CHECK (((id = public.eu()) OR public.pode('users_edit'::text)));


--
-- Name: api_keys mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.api_keys FOR UPDATE TO gestao_equipe USING (public.pode('settings_manage'::text)) WITH CHECK (public.pode('settings_manage'::text));


--
-- Name: api_metrics mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.api_metrics FOR UPDATE TO gestao_equipe USING (public.pode('settings_manage'::text)) WITH CHECK (public.pode('settings_manage'::text));


--
-- Name: api_requests mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.api_requests FOR UPDATE TO gestao_equipe USING (public.pode('settings_manage'::text)) WITH CHECK (public.pode('settings_manage'::text));


--
-- Name: app_settings mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.app_settings FOR UPDATE TO gestao_equipe USING ((user_id = public.eu())) WITH CHECK ((user_id = public.eu()));


--
-- Name: banks mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.banks FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: categorias mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.categorias FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: daily_financial_summary mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.daily_financial_summary FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: daily_payments mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.daily_payments FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employee_attendance mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.employee_attendance FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employee_bank_accounts mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.employee_bank_accounts FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employee_performance_metrics mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.employee_performance_metrics FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: employees mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.employees FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: financial_data mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.financial_data FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: menu_diario mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.menu_diario FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: menu_item_ingredientes mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.menu_item_ingredientes FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: menu_items mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.menu_items FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: permissions mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.permissions FOR UPDATE TO gestao_equipe USING (public.pode('users_edit'::text)) WITH CHECK (public.pode('users_edit'::text));


--
-- Name: planejamento_semanal mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.planejamento_semanal FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: produtos mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.produtos FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: role_permissions mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.role_permissions FOR UPDATE TO gestao_equipe USING (public.pode('users_edit'::text)) WITH CHECK (public.pode('users_edit'::text));


--
-- Name: salary_configs mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.salary_configs FOR UPDATE TO gestao_equipe USING (public.pode('financial_view'::text)) WITH CHECK (public.pode('financial_view'::text));


--
-- Name: suppliers mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.suppliers FOR UPDATE TO gestao_equipe USING (public.pode('inventory_edit'::text)) WITH CHECK (public.pode('inventory_edit'::text));


--
-- Name: support_conversations mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.support_conversations FOR UPDATE TO gestao_equipe USING (public.participo(id)) WITH CHECK (public.participo(id));


--
-- Name: system_alerts mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.system_alerts FOR UPDATE TO gestao_equipe USING (public.pode('inventory_view'::text)) WITH CHECK (public.pode('inventory_view'::text));


--
-- Name: user_roles mudar; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY mudar ON public.user_roles FOR UPDATE TO gestao_equipe USING (public.pode('users_edit'::text)) WITH CHECK (public.pode('users_edit'::text));


--
-- Name: payment_audit_log; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.payment_audit_log ENABLE ROW LEVEL SECURITY;

--
-- Name: permissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.permissions ENABLE ROW LEVEL SECURITY;

--
-- Name: planejamento_semanal; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.planejamento_semanal ENABLE ROW LEVEL SECURITY;

--
-- Name: produtos; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.produtos ENABLE ROW LEVEL SECURITY;

--
-- Name: reports; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.reports ENABLE ROW LEVEL SECURITY;

--
-- Name: role_permissions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.role_permissions ENABLE ROW LEVEL SECURITY;

--
-- Name: salary_configs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.salary_configs ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_users servidor; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY servidor ON public.admin_users TO gestao_servidor USING (true) WITH CHECK (true);


--
-- Name: suppliers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;

--
-- Name: support_conversations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.support_conversations ENABLE ROW LEVEL SECURITY;

--
-- Name: support_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: support_participants; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.support_participants ENABLE ROW LEVEL SECURITY;

--
-- Name: system_alerts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.system_alerts ENABLE ROW LEVEL SECURITY;

--
-- Name: user_roles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_users ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.admin_users FOR SELECT TO gestao_equipe USING (((id = public.eu()) OR public.pode('users_view'::text)));


--
-- Name: api_keys ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.api_keys FOR SELECT TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: api_metrics ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.api_metrics FOR SELECT TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: api_requests ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.api_requests FOR SELECT TO gestao_equipe USING (public.pode('settings_manage'::text));


--
-- Name: app_settings ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.app_settings FOR SELECT TO gestao_equipe USING ((user_id = public.eu()));


--
-- Name: banks ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.banks FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: categorias ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.categorias FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: daily_financial_summary ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.daily_financial_summary FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: daily_payments ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.daily_payments FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employee_attendance ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.employee_attendance FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employee_bank_accounts ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.employee_bank_accounts FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employee_performance_metrics ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.employee_performance_metrics FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: employees ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.employees FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: financial_data ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.financial_data FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: logs ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.logs FOR SELECT TO gestao_equipe USING (public.pode('users_view'::text));


--
-- Name: menu_diario ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.menu_diario FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: menu_item_ingredientes ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.menu_item_ingredientes FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: menu_items ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.menu_items FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: movements ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.movements FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: payment_audit_log ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.payment_audit_log FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: permissions ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.permissions FOR SELECT TO gestao_equipe USING (true);


--
-- Name: planejamento_semanal ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.planejamento_semanal FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: produtos ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.produtos FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: reports ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.reports FOR SELECT TO gestao_equipe USING (public.pode('reports_view'::text));


--
-- Name: role_permissions ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.role_permissions FOR SELECT TO gestao_equipe USING (true);


--
-- Name: salary_configs ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.salary_configs FOR SELECT TO gestao_equipe USING (public.pode('financial_view'::text));


--
-- Name: suppliers ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.suppliers FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: support_conversations ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.support_conversations FOR SELECT TO gestao_equipe USING ((public.participo(id) OR (NOT (EXISTS ( SELECT 1
   FROM public.support_participants p
  WHERE (p.conversation_id = p.id))))));


--
-- Name: support_messages ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.support_messages FOR SELECT TO gestao_equipe USING (public.participo(conversation_id));


--
-- Name: support_participants ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.support_participants FOR SELECT TO gestao_equipe USING (public.participo(conversation_id));


--
-- Name: system_alerts ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.system_alerts FOR SELECT TO gestao_equipe USING (public.pode('inventory_view'::text));


--
-- Name: user_roles ver; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY ver ON public.user_roles FOR SELECT TO gestao_equipe USING (true);


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA public TO gestao_equipe;
GRANT USAGE ON SCHEMA public TO gestao_servidor;


--
-- Name: FUNCTION eu(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.eu() FROM PUBLIC;
GRANT ALL ON FUNCTION public.eu() TO gestao_equipe;


--
-- Name: FUNCTION get_database_size(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_database_size() FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_database_size() TO gestao_equipe;


--
-- Name: FUNCTION get_table_columns(tbl text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_table_columns(tbl text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_table_columns(tbl text) TO gestao_equipe;


--
-- Name: FUNCTION get_table_columns_meta(tbl text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_table_columns_meta(tbl text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_table_columns_meta(tbl text) TO gestao_equipe;


--
-- Name: FUNCTION guarda_usuario(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guarda_usuario() FROM PUBLIC;


--
-- Name: FUNCTION increment_api_key_requests(key_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.increment_api_key_requests(key_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.increment_api_key_requests(key_id uuid) TO gestao_equipe;


--
-- Name: FUNCTION list_tables(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.list_tables() FROM PUBLIC;
GRANT ALL ON FUNCTION public.list_tables() TO gestao_equipe;


--
-- Name: FUNCTION log_de_quem(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.log_de_quem() FROM PUBLIC;


--
-- Name: FUNCTION movimento_muda_saldo(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.movimento_muda_saldo() FROM PUBLIC;


--
-- Name: FUNCTION participo(c uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.participo(c uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.participo(c uuid) TO gestao_equipe;


--
-- Name: FUNCTION pode(p text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.pode(p text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.pode(p text) TO gestao_equipe;


--
-- Name: FUNCTION saldo_vira_movimento(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.saldo_vira_movimento() FROM PUBLIC;


--
-- Name: FUNCTION srv_conta(p_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.srv_conta(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.srv_conta(p_id uuid) TO gestao_servidor;


--
-- Name: FUNCTION srv_credencial(p_login text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.srv_credencial(p_login text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.srv_credencial(p_login text) TO gestao_servidor;


--
-- Name: FUNCTION srv_entrou(p_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.srv_entrou(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.srv_entrou(p_id uuid) TO gestao_servidor;


--
-- Name: FUNCTION srv_senha(p_id uuid, p_resumo text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.srv_senha(p_id uuid, p_resumo text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.srv_senha(p_id uuid, p_resumo text) TO gestao_servidor;


--
-- Name: FUNCTION sync_daily_financial_summary_to_financial(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.sync_daily_financial_summary_to_financial() FROM PUBLIC;


--
-- Name: FUNCTION sync_financial_to_employee_payments(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.sync_financial_to_employee_payments() FROM PUBLIC;


--
-- Name: FUNCTION update_daily_payments_updated_at(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_daily_payments_updated_at() FROM PUBLIC;


--
-- Name: FUNCTION update_employee_bank_accounts_updated_at(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_employee_bank_accounts_updated_at() FROM PUBLIC;


--
-- Name: FUNCTION update_employees_updated_at(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_employees_updated_at() FROM PUBLIC;


--
-- Name: FUNCTION update_salary_configs_updated_at(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_salary_configs_updated_at() FROM PUBLIC;


--
-- Name: FUNCTION update_system_alerts_updated_at(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_system_alerts_updated_at() FROM PUBLIC;


--
-- Name: FUNCTION update_updated_at_column(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.update_updated_at_column() FROM PUBLIC;


--
-- Name: TABLE admin_users; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,DELETE,UPDATE ON TABLE public.admin_users TO gestao_equipe;
GRANT SELECT,INSERT ON TABLE public.admin_users TO gestao_servidor;


--
-- Name: TABLE api_keys; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.api_keys TO gestao_equipe;


--
-- Name: TABLE api_metrics; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.api_metrics TO gestao_equipe;


--
-- Name: TABLE api_requests; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.api_requests TO gestao_equipe;


--
-- Name: TABLE app_settings; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.app_settings TO gestao_equipe;


--
-- Name: TABLE banks; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.banks TO gestao_equipe;


--
-- Name: SEQUENCE banks_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.banks_id_seq TO gestao_equipe;


--
-- Name: TABLE categorias; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.categorias TO gestao_equipe;


--
-- Name: TABLE daily_financial_summary; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.daily_financial_summary TO gestao_equipe;


--
-- Name: SEQUENCE daily_financial_summary_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.daily_financial_summary_id_seq TO gestao_equipe;


--
-- Name: TABLE daily_payments; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.daily_payments TO gestao_equipe;


--
-- Name: SEQUENCE daily_payments_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.daily_payments_id_seq TO gestao_equipe;


--
-- Name: TABLE employee_attendance; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.employee_attendance TO gestao_equipe;


--
-- Name: SEQUENCE employee_attendance_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.employee_attendance_id_seq TO gestao_equipe;


--
-- Name: TABLE employee_bank_accounts; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.employee_bank_accounts TO gestao_equipe;


--
-- Name: SEQUENCE employee_bank_accounts_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.employee_bank_accounts_id_seq TO gestao_equipe;


--
-- Name: TABLE employee_performance_metrics; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.employee_performance_metrics TO gestao_equipe;


--
-- Name: SEQUENCE employee_performance_metrics_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.employee_performance_metrics_id_seq TO gestao_equipe;


--
-- Name: TABLE employees; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.employees TO gestao_equipe;


--
-- Name: SEQUENCE employees_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.employees_id_seq TO gestao_equipe;


--
-- Name: TABLE financial_data; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.financial_data TO gestao_equipe;


--
-- Name: SEQUENCE financial_data_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.financial_data_id_seq TO gestao_equipe;


--
-- Name: TABLE logs; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.logs TO gestao_equipe;


--
-- Name: TABLE menu_diario; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.menu_diario TO gestao_equipe;


--
-- Name: TABLE menu_item_ingredientes; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.menu_item_ingredientes TO gestao_equipe;


--
-- Name: TABLE menu_items; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.menu_items TO gestao_equipe;


--
-- Name: TABLE movements; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.movements TO gestao_equipe;


--
-- Name: TABLE payment_audit_log; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.payment_audit_log TO gestao_equipe;


--
-- Name: SEQUENCE payment_audit_log_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.payment_audit_log_id_seq TO gestao_equipe;


--
-- Name: TABLE permissions; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.permissions TO gestao_equipe;


--
-- Name: TABLE planejamento_semanal; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.planejamento_semanal TO gestao_equipe;


--
-- Name: TABLE produtos; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.produtos TO gestao_equipe;


--
-- Name: TABLE reports; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.reports TO gestao_equipe;


--
-- Name: TABLE role_permissions; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.role_permissions TO gestao_equipe;


--
-- Name: TABLE salary_configs; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.salary_configs TO gestao_equipe;


--
-- Name: SEQUENCE salary_configs_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT USAGE ON SEQUENCE public.salary_configs_id_seq TO gestao_equipe;


--
-- Name: TABLE suppliers; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.suppliers TO gestao_equipe;


--
-- Name: TABLE support_conversations; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.support_conversations TO gestao_equipe;


--
-- Name: TABLE support_messages; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.support_messages TO gestao_equipe;


--
-- Name: TABLE support_participants; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.support_participants TO gestao_equipe;


--
-- Name: TABLE system_alerts; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.system_alerts TO gestao_equipe;


--
-- Name: TABLE user_roles; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.user_roles TO gestao_equipe;


--
-- Name: TABLE vw_active_employees_summary; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.vw_active_employees_summary TO gestao_equipe;


--
-- Name: TABLE vw_garcom_performance; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.vw_garcom_performance TO gestao_equipe;


--
-- Name: TABLE vw_monthly_payment_analysis; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.vw_monthly_payment_analysis TO gestao_equipe;


--
-- Name: TABLE vw_pending_payments; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,INSERT,DELETE,UPDATE ON TABLE public.vw_pending_payments TO gestao_equipe;


--
-- PostgreSQL database dump complete
--


