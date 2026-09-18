-- ============================================================================
-- 05_roles.sql  |  IT Operations SQL Lab
-- Objetivo: separacao de privilegios (principio do menor privilegio).
--   it_analyst  -> somente leitura (SELECT em views e tabelas)
--   it_operator -> leitura + escrita operacional (incidentes e mudancas)
--   it_dba      -> administracao completa do schema
-- Usuarios de login herdam esses papeis de grupo (roles NOLOGIN).
-- ============================================================================
-- ATENCAO: as senhas abaixo sao apenas para ambiente local de laboratorio.
-- Em producao use autenticacao externa (LDAP/SCRAM) e nunca versione senhas.
-- ============================================================================

\set ON_ERROR_STOP on

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) Papeis de grupo (sem login) - representam funcoes de negocio.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'it_analyst') THEN
        CREATE ROLE it_analyst NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'it_operator') THEN
        CREATE ROLE it_operator NOLOGIN;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'it_dba') THEN
        CREATE ROLE it_dba NOLOGIN;
    END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2) Usuarios de login do laboratorio.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'ana_analyst') THEN
        CREATE ROLE ana_analyst LOGIN PASSWORD 'analyst_lab_2026';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'op_suporte') THEN
        CREATE ROLE op_suporte LOGIN PASSWORD 'operator_lab_2026';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'dba_lucas') THEN
        CREATE ROLE dba_lucas LOGIN PASSWORD 'dba_lab_2026';
    END IF;
END;
$$;

GRANT it_analyst  TO ana_analyst;
GRANT it_operator TO op_suporte;
GRANT it_dba      TO dba_lucas;

-- Operador tambem precisa ler tudo que o analista le.
GRANT it_analyst TO it_operator;

-- ---------------------------------------------------------------------------
-- 3) Conexao e uso do schema.
-- REVOKE em PUBLIC: por padrao qualquer role pode criar objetos em public.
-- ---------------------------------------------------------------------------
REVOKE ALL ON SCHEMA public FROM PUBLIC;

-- O nome do banco vem de current_database() para o script funcionar em
-- qualquer ambiente (lab local, CI, restore com outro nome).
DO $$
DECLARE
    v_db text := quote_ident(current_database());
BEGIN
    EXECUTE format('REVOKE ALL ON DATABASE %s FROM PUBLIC', v_db);
    EXECUTE format('GRANT CONNECT ON DATABASE %s TO it_analyst, it_operator, it_dba', v_db);
END;
$$;

GRANT USAGE ON SCHEMA it_ops TO it_analyst, it_operator;
GRANT ALL   ON SCHEMA it_ops TO it_dba;

-- ---------------------------------------------------------------------------
-- 4) it_analyst: SOMENTE LEITURA.
-- ---------------------------------------------------------------------------
GRANT SELECT ON ALL TABLES    IN SCHEMA it_ops TO it_analyst;
GRANT SELECT ON ALL SEQUENCES IN SCHEMA it_ops TO it_analyst;

-- Dado sensivel: salario nao e visivel para analistas.
REVOKE SELECT ON employees FROM it_analyst;
GRANT  SELECT (employee_id, matricula, nome, sobrenome, email, cargo,
               department_id, location_id, gestor_id, data_admissao,
               data_desligamento, ativo)
    ON employees TO it_analyst;

-- A trilha de auditoria e restrita ao DBA.
REVOKE ALL ON audit_log FROM it_analyst;

-- ---------------------------------------------------------------------------
-- 5) it_operator: escrita operacional controlada.
-- ---------------------------------------------------------------------------
GRANT INSERT, UPDATE ON incidents TO it_operator;
GRANT INSERT, UPDATE ON changes   TO it_operator;
GRANT UPDATE (status, criticidade, custodiante_id, location_id, department_id)
    ON assets TO it_operator;
-- DELETE nunca e concedido: registros operacionais sao cancelados, nao apagados.
GRANT USAGE ON ALL SEQUENCES IN SCHEMA it_ops TO it_operator;
GRANT EXECUTE ON FUNCTION fn_abrir_incidente(text, text, smallint, text, text, text) TO it_operator;
GRANT EXECUTE ON FUNCTION fn_transferir_ativo(text, text) TO it_operator;

-- ---------------------------------------------------------------------------
-- 6) it_dba: administracao completa.
-- ---------------------------------------------------------------------------
GRANT ALL ON ALL TABLES    IN SCHEMA it_ops TO it_dba;
GRANT ALL ON ALL SEQUENCES IN SCHEMA it_ops TO it_dba;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA it_ops TO it_dba;
-- pg_monitor da acesso a estatisticas (pg_stat_*) sem ser superusuario.
GRANT pg_monitor TO it_dba;

-- ---------------------------------------------------------------------------
-- 7) Privilegios padrao: valem para objetos CRIADOS NO FUTURO.
-- Sem isso, toda tabela nova precisaria de GRANT manual.
-- ---------------------------------------------------------------------------
ALTER DEFAULT PRIVILEGES IN SCHEMA it_ops
    GRANT SELECT ON TABLES TO it_analyst;
ALTER DEFAULT PRIVILEGES IN SCHEMA it_ops
    GRANT SELECT, INSERT, UPDATE ON TABLES TO it_operator;
ALTER DEFAULT PRIVILEGES IN SCHEMA it_ops
    GRANT ALL ON TABLES TO it_dba;
ALTER DEFAULT PRIVILEGES IN SCHEMA it_ops
    GRANT USAGE, SELECT ON SEQUENCES TO it_operator;

-- ---------------------------------------------------------------------------
-- 8) Row Level Security (RLS): cada analista ve apenas os proprios incidentes.
-- Demonstracao de isolamento por linha; desabilitado por padrao para nao
-- atrapalhar os exemplos de queries. Ative com o comando indicado no final.
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS pol_incidents_proprios ON incidents;
CREATE POLICY pol_incidents_proprios ON incidents
    FOR SELECT
    TO it_operator
    USING (
        atribuido_para IN (
            SELECT employee_id FROM employees WHERE email = current_setting('app.usuario_email', true)
        )
    );

-- Para ativar o isolamento por linha:
--   ALTER TABLE it_ops.incidents ENABLE ROW LEVEL SECURITY;
--   SET app.usuario_email = 'joao.silva@empresa.com.br';

-- ---------------------------------------------------------------------------
-- 9) Conferencia dos privilegios concedidos.
-- ---------------------------------------------------------------------------
-- SELECT grantee, table_name, privilege_type
-- FROM information_schema.role_table_grants
-- WHERE table_schema = 'it_ops' AND grantee LIKE 'it_%'
-- ORDER BY grantee, table_name, privilege_type;
