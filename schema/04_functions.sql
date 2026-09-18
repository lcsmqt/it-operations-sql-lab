-- ============================================================================
-- 04_functions.sql  |  IT Operations SQL Lab
-- Objetivo: funcoes PL/pgSQL, triggers de auditoria e procedures de negocio.
-- Demonstra: trigger genericia com jsonb, trigger de atualizacao de timestamp,
--            funcoes escalares/tabelares, transacoes e tratamento de excecao.
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) fn_set_atualizado_em: mantem a coluna atualizado_em coerente.
-- PORQUE em trigger e nao na aplicacao: garante o dado mesmo em UPDATE manual.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_set_atualizado_em()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    -- clock_timestamp() (e nao now()) porque now() e fixo durante toda a
    -- transacao: em um INSERT + UPDATE na mesma transacao os dois timestamps
    -- ficariam identicos, escondendo a alteracao.
    NEW.atualizado_em := clock_timestamp();
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER tg_employees_atualizado_em
    BEFORE UPDATE ON employees
    FOR EACH ROW EXECUTE FUNCTION fn_set_atualizado_em();

CREATE OR REPLACE TRIGGER tg_assets_atualizado_em
    BEFORE UPDATE ON assets
    FOR EACH ROW EXECUTE FUNCTION fn_set_atualizado_em();

-- ---------------------------------------------------------------------------
-- 2) fn_audit: trigger GENERICA de auditoria.
-- Usa TG_TABLE_NAME / TG_OP para servir a qualquer tabela; o primeiro argumento
-- (TG_ARGV[0]) informa o nome da coluna de chave primaria.
-- SECURITY DEFINER: o analista nao tem INSERT em audit_log, mas a trigger
-- executa com os privilegios do dono do schema e consegue gravar a trilha.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_audit()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = it_ops, pg_temp
AS $$
DECLARE
    v_pk_col   text := TG_ARGV[0];
    v_pk_valor text;
    v_old      jsonb;
    v_new      jsonb;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_old := to_jsonb(OLD);
        v_pk_valor := v_old ->> v_pk_col;
    ELSIF TG_OP = 'INSERT' THEN
        v_new := to_jsonb(NEW);
        v_pk_valor := v_new ->> v_pk_col;
    ELSE
        v_old := to_jsonb(OLD);
        v_new := to_jsonb(NEW);
        v_pk_valor := v_new ->> v_pk_col;

        -- Otimizacao: UPDATE que nao mudou nada nao gera linha de auditoria.
        IF v_old = v_new THEN
            RETURN NULL;
        END IF;
    END IF;

    INSERT INTO audit_log (tabela, operacao, registro_id, dados_antigos, dados_novos)
    VALUES (TG_TABLE_NAME, TG_OP, v_pk_valor, v_old, v_new);

    -- Trigger AFTER: o valor de retorno e ignorado.
    RETURN NULL;
END;
$$;

COMMENT ON FUNCTION fn_audit() IS 'Trigger generica de auditoria; TG_ARGV[0] = nome da coluna PK.';

CREATE OR REPLACE TRIGGER tg_audit_employees
    AFTER INSERT OR UPDATE OR DELETE ON employees
    FOR EACH ROW EXECUTE FUNCTION fn_audit('employee_id');

CREATE OR REPLACE TRIGGER tg_audit_assets
    AFTER INSERT OR UPDATE OR DELETE ON assets
    FOR EACH ROW EXECUTE FUNCTION fn_audit('asset_id');

CREATE OR REPLACE TRIGGER tg_audit_incidents
    AFTER INSERT OR UPDATE OR DELETE ON incidents
    FOR EACH ROW EXECUTE FUNCTION fn_audit('incident_id');

CREATE OR REPLACE TRIGGER tg_audit_changes
    AFTER INSERT OR UPDATE OR DELETE ON changes
    FOR EACH ROW EXECUTE FUNCTION fn_audit('change_id');

-- ---------------------------------------------------------------------------
-- 3) fn_audit_log_imutavel: a trilha de auditoria nao pode ser alterada.
-- Bloqueia UPDATE/DELETE em audit_log mesmo para quem tiver privilegio.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_audit_log_imutavel()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'A trilha de auditoria e imutavel: % nao permitido em audit_log.', TG_OP
        USING ERRCODE = 'insufficient_privilege';
END;
$$;

CREATE OR REPLACE TRIGGER tg_audit_log_imutavel
    BEFORE UPDATE OR DELETE ON audit_log
    FOR EACH ROW EXECUTE FUNCTION fn_audit_log_imutavel();

-- ---------------------------------------------------------------------------
-- 4) fn_incident_status_guard: regras de transicao de status do incidente.
-- Preenche automaticamente resolvido_em / fechado_em e impede reabrir fechado.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_incident_status_guard()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status IN ('resolvido', 'fechado') AND NEW.resolvido_em IS NULL THEN
        NEW.resolvido_em := now();
    END IF;

    IF NEW.status = 'fechado' AND NEW.fechado_em IS NULL THEN
        NEW.fechado_em := now();
    END IF;

    IF TG_OP = 'UPDATE' AND OLD.status = 'fechado' AND NEW.status <> 'fechado' THEN
        RAISE EXCEPTION 'Incidente % ja esta fechado; abra um novo registro.', OLD.codigo
            USING ERRCODE = 'check_violation';
    END IF;

    -- Severidade 1 exige responsavel definido (regra de plantao).
    IF NEW.severidade = 1 AND NEW.atribuido_para IS NULL
       AND NEW.status IN ('em_andamento', 'resolvido', 'fechado') THEN
        RAISE EXCEPTION 'Incidente critico % precisa de responsavel atribuido.', NEW.codigo
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER tg_incident_status_guard
    BEFORE INSERT OR UPDATE ON incidents
    FOR EACH ROW EXECUTE FUNCTION fn_incident_status_guard();

-- ---------------------------------------------------------------------------
-- 5) fn_next_incident_code / fn_next_change_code: geradores de codigo.
-- Sequencias garantem unicidade sem race condition (diferente de MAX()+1).
-- ---------------------------------------------------------------------------
CREATE SEQUENCE IF NOT EXISTS seq_incident_codigo START 1000;
CREATE SEQUENCE IF NOT EXISTS seq_change_codigo   START 1000;

CREATE OR REPLACE FUNCTION fn_next_incident_code()
RETURNS text
LANGUAGE sql
AS $$
    SELECT 'INC-' || lpad(nextval('it_ops.seq_incident_codigo')::text, 6, '0');
$$;

CREATE OR REPLACE FUNCTION fn_next_change_code()
RETURNS text
LANGUAGE sql
AS $$
    SELECT 'CHG-' || lpad(nextval('it_ops.seq_change_codigo')::text, 6, '0');
$$;

-- ---------------------------------------------------------------------------
-- 6) fn_sla_horas: funcao escalar IMMUTABLE com a regra de SLA.
-- IMMUTABLE permite ao planner pre-calcular e ate indexar a expressao.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_sla_horas(p_severidade smallint)
RETURNS integer
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE p_severidade
             WHEN 1 THEN 4
             WHEN 2 THEN 8
             WHEN 3 THEN 24
             ELSE 72
           END;
$$;

COMMENT ON FUNCTION fn_sla_horas(smallint) IS 'SLA de resolucao em horas conforme a severidade.';

-- ---------------------------------------------------------------------------
-- 7) fn_abrir_incidente: API transacional de abertura de incidente.
-- Valida regras, gera codigo e devolve o id criado.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_abrir_incidente(
    p_titulo        text,
    p_descricao     text,
    p_severidade    smallint,
    p_categoria     text,
    p_patrimonio    text,
    p_matricula_reporter text
)
RETURNS integer
LANGUAGE plpgsql
AS $$
DECLARE
    v_asset_id    integer;
    v_reporter_id integer;
    v_incident_id integer;
BEGIN
    SELECT employee_id INTO v_reporter_id
    FROM employees
    WHERE matricula = p_matricula_reporter AND ativo;

    IF v_reporter_id IS NULL THEN
        RAISE EXCEPTION 'Colaborador ativo com matricula % nao encontrado.', p_matricula_reporter
            USING ERRCODE = 'no_data_found';
    END IF;

    IF p_patrimonio IS NOT NULL THEN
        SELECT asset_id INTO v_asset_id FROM assets WHERE patrimonio = p_patrimonio;
        IF v_asset_id IS NULL THEN
            RAISE EXCEPTION 'Ativo % nao encontrado no CMDB.', p_patrimonio
                USING ERRCODE = 'foreign_key_violation';
        END IF;
    END IF;

    INSERT INTO incidents (codigo, titulo, descricao, categoria, severidade, status,
                           asset_id, reportado_por, aberto_em)
    VALUES (fn_next_incident_code(), p_titulo, p_descricao, p_categoria, p_severidade,
            'aberto', v_asset_id, v_reporter_id, now())
    RETURNING incident_id INTO v_incident_id;

    RETURN v_incident_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- 8) fn_transferir_ativo: exemplo de operacao com multiplas escritas.
-- Toda a funcao roda na mesma transacao do chamador: ou tudo, ou nada.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_transferir_ativo(
    p_patrimonio      text,
    p_nova_matricula  text
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
    v_asset_id integer;
    v_emp      record;
BEGIN
    SELECT asset_id INTO v_asset_id FROM assets WHERE patrimonio = p_patrimonio
    FOR UPDATE;  -- lock pessimista: evita duas transferencias concorrentes.

    IF v_asset_id IS NULL THEN
        RAISE EXCEPTION 'Ativo % inexistente.', p_patrimonio USING ERRCODE = 'no_data_found';
    END IF;

    SELECT employee_id, department_id, location_id INTO v_emp
    FROM employees WHERE matricula = p_nova_matricula AND ativo;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Colaborador ativo % inexistente.', p_nova_matricula USING ERRCODE = 'no_data_found';
    END IF;

    UPDATE assets
       SET custodiante_id = v_emp.employee_id,
           department_id  = v_emp.department_id,
           location_id    = v_emp.location_id,
           status         = 'em_uso'
     WHERE asset_id = v_asset_id;
    -- A trigger tg_audit_assets registra o antes/depois automaticamente.
END;
$$;

-- ---------------------------------------------------------------------------
-- 9) fn_equipe_hierarquia: funcao TABELAR com CTE RECURSIVA.
-- Retorna toda a arvore de subordinados de um gestor.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_equipe_hierarquia(p_gestor_id integer)
RETURNS TABLE (
    employee_id integer,
    nome_completo text,
    cargo text,
    nivel integer,
    caminho text
)
LANGUAGE sql
STABLE
AS $$
    WITH RECURSIVE arvore AS (
        SELECT e.employee_id,
               e.nome || ' ' || e.sobrenome AS nome_completo,
               e.cargo,
               0 AS nivel,
               e.nome || ' ' || e.sobrenome AS caminho
        FROM employees e
        WHERE e.employee_id = p_gestor_id

        UNION ALL

        SELECT f.employee_id,
               f.nome || ' ' || f.sobrenome,
               f.cargo,
               a.nivel + 1,
               a.caminho || ' > ' || f.nome || ' ' || f.sobrenome
        FROM employees f
        JOIN arvore a ON a.employee_id = f.gestor_id
        WHERE a.nivel < 10  -- guarda contra ciclos acidentais
    )
    SELECT * FROM arvore ORDER BY nivel, nome_completo;
$$;

-- ---------------------------------------------------------------------------
-- 10) fn_refresh_dashboards: rotina de manutencao.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_refresh_dashboards()
RETURNS text
LANGUAGE plpgsql
AS $$
BEGIN
    REFRESH MATERIALIZED VIEW CONCURRENTLY mv_monthly_incident_stats;
    RETURN 'mv_monthly_incident_stats atualizada em ' || now()::text;
EXCEPTION
    WHEN feature_not_supported THEN
        -- CONCURRENTLY falha se a MV nunca foi populada; faz o refresh normal.
        REFRESH MATERIALIZED VIEW mv_monthly_incident_stats;
        RETURN 'mv_monthly_incident_stats populada (refresh nao concorrente).';
END;
$$;
