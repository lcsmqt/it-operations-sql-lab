-- ============================================================================
-- test_schema.sql  |  IT Operations SQL Lab
-- Suite de testes de integridade executavel com psql:
--
--   psql -v ON_ERROR_STOP=1 -U postgres -d it_operations -f tests/test_schema.sql
--
-- Cada teste chama assert_true(condicao, nome). A funcao levanta excecao
-- quando a condicao e falsa, fazendo o psql sair com codigo != 0 (util em CI).
-- Todos os testes rodam dentro de uma transacao que termina em ROLLBACK,
-- para nao deixar residuos no banco.
-- ============================================================================

\set ON_ERROR_STOP on
SET search_path TO it_ops, public;

BEGIN;

-- Contador de testes executados (tabela temporaria: some no fim da sessao).
CREATE TEMP TABLE _resultados (
    id serial,
    nome text,
    situacao text
);

CREATE OR REPLACE FUNCTION pg_temp.assert_true(p_condicao boolean, p_nome text)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_condicao IS TRUE THEN
        INSERT INTO _resultados (nome, situacao) VALUES (p_nome, 'PASSOU');
        RAISE NOTICE '  [ok]    %', p_nome;
    ELSE
        INSERT INTO _resultados (nome, situacao) VALUES (p_nome, 'FALHOU');
        RAISE EXCEPTION 'TESTE FALHOU: %', p_nome;
    END IF;
END;
$$;

-- Helper: verifica que um comando viola uma constraint (teste negativo).
CREATE OR REPLACE FUNCTION pg_temp.assert_erro(p_sql text, p_nome text)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
    EXCEPTION WHEN others THEN
        INSERT INTO _resultados (nome, situacao) VALUES (p_nome, 'PASSOU');
        RAISE NOTICE '  [ok]    % (bloqueado: %)', p_nome, SQLERRM;
        RETURN;
    END;
    INSERT INTO _resultados (nome, situacao) VALUES (p_nome, 'FALHOU');
    RAISE EXCEPTION 'TESTE FALHOU: % (o comando deveria ter sido rejeitado)', p_nome;
END;
$$;

\echo ''
\echo '== 1. ESTRUTURA =========================================================='

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM information_schema.tables
      WHERE table_schema = 'it_ops' AND table_type = 'BASE TABLE') = 8,
    '1.1 as 8 tabelas do schema it_ops existem');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM information_schema.table_constraints
      WHERE table_schema = 'it_ops' AND constraint_type = 'PRIMARY KEY') = 8,
    '1.2 toda tabela possui chave primaria');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM information_schema.table_constraints
      WHERE table_schema = 'it_ops' AND constraint_type = 'FOREIGN KEY') >= 15,
    '1.3 chaves estrangeiras declaradas');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM pg_indexes WHERE schemaname = 'it_ops') >= 25,
    '1.4 indices criados');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM information_schema.views WHERE table_schema = 'it_ops') >= 5,
    '1.5 views de negocio existem');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM pg_matviews WHERE schemaname = 'it_ops') = 1,
    '1.6 materialized view mv_monthly_incident_stats existe');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM pg_trigger t
       JOIN pg_class c ON c.oid = t.tgrelid
       JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'it_ops' AND NOT t.tgisinternal) >= 8,
    '1.7 triggers de auditoria e negocio ativos');

\echo ''
\echo '== 2. CARGA DE DADOS ====================================================='

SELECT pg_temp.assert_true((SELECT count(*) FROM locations)   >= 6,  '2.1 locais carregados (>= 6)');
SELECT pg_temp.assert_true((SELECT count(*) FROM departments) >= 7,  '2.2 departamentos carregados (>= 7)');
SELECT pg_temp.assert_true((SELECT count(*) FROM employees)   >= 20, '2.3 colaboradores carregados (>= 20)');
SELECT pg_temp.assert_true((SELECT count(*) FROM assets)      >= 40, '2.4 ativos carregados (>= 40)');
SELECT pg_temp.assert_true((SELECT count(*) FROM incidents)   >= 50, '2.5 incidentes carregados (>= 50)');
SELECT pg_temp.assert_true((SELECT count(*) FROM changes)     >= 10, '2.6 mudancas carregadas (>= 10)');

\echo ''
\echo '== 3. INTEGRIDADE REFERENCIAL ==========================================='

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM employees e
                 LEFT JOIN departments d ON d.department_id = e.department_id
                 WHERE d.department_id IS NULL),
    '3.1 todo colaborador aponta para um departamento valido');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM assets a
                 LEFT JOIN asset_types t ON t.asset_type_id = a.asset_type_id
                 WHERE t.asset_type_id IS NULL),
    '3.2 todo ativo aponta para um tipo valido');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM incidents i
                 LEFT JOIN employees e ON e.employee_id = i.reportado_por
                 WHERE e.employee_id IS NULL),
    '3.3 todo incidente tem reporter valido');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM employees WHERE gestor_id = employee_id),
    '3.4 ninguem e gestor de si mesmo');

\echo ''
\echo '== 4. CONSTRAINTS (testes negativos) ===================================='

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.locations (codigo, nome, cidade, uf)
       VALUES ('spo-99', 'Formato invalido', 'Sao Paulo', 'SP')$q$,
    '4.1 CHECK rejeita codigo de local fora do padrao AAA-99');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.employees (matricula, nome, sobrenome, email, cargo,
                                     department_id, location_id, data_admissao, salario)
       VALUES ('EMP-9999', 'Teste', 'Invalido', 'email-invalido', 'Analista',
               1, 1, DATE '2024-01-01', 5000)$q$,
    '4.2 CHECK rejeita e-mail malformado');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.employees (matricula, nome, sobrenome, email, cargo,
                                     department_id, location_id, data_admissao, salario)
       VALUES ('EMP-9998', 'Teste', 'Salario', 'teste.salario@empresa.com.br', 'Analista',
               1, 1, DATE '2024-01-01', -100)$q$,
    '4.3 CHECK rejeita salario negativo');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.employees (matricula, nome, sobrenome, email, cargo,
                                     department_id, location_id, data_admissao, salario)
       SELECT matricula, 'Dup', 'Licata', 'dup.licata@empresa.com.br', 'Analista',
              department_id, location_id, data_admissao, salario
       FROM it_ops.employees LIMIT 1$q$,
    '4.4 UNIQUE rejeita matricula duplicada');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.assets (patrimonio, asset_type_id, fabricante, modelo,
                                  status, criticidade, location_id, data_aquisicao, valor_aquisicao)
       VALUES ('AT-00001', 1, 'Dell', 'Duplicado', 'em_uso', 'baixa', 1, DATE '2024-01-01', 1000)$q$,
    '4.5 UNIQUE rejeita patrimonio duplicado');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.assets (patrimonio, asset_type_id, fabricante, modelo,
                                  status, criticidade, location_id, data_aquisicao, valor_aquisicao)
       VALUES ('AT-99999', 1, 'Dell', 'Status ruim', 'quebrado_total', 'baixa', 1, DATE '2024-01-01', 1000)$q$,
    '4.6 CHECK rejeita status de ativo fora do dominio');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.incidents (codigo, titulo, severidade, status, reportado_por)
       VALUES ('INC-999999', 'Severidade invalida', 9, 'aberto', 1)$q$,
    '4.7 CHECK rejeita severidade fora do intervalo 1-4');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.changes (codigo, titulo, tipo, risco, status, solicitante_id,
                                   aprovador_id, janela_inicio, janela_fim)
       VALUES ('CHG-999999', 'Auto aprovacao', 'normal', 'baixo', 'aprovada', 1, 1,
               now(), now() + interval '2 hours')$q$,
    '4.8 CHECK impede o solicitante de aprovar a propria mudanca');

SELECT pg_temp.assert_erro(
    $q$INSERT INTO it_ops.changes (codigo, titulo, tipo, risco, status, solicitante_id,
                                   janela_inicio, janela_fim)
       VALUES ('CHG-999998', 'Janela invertida', 'normal', 'baixo', 'rascunho', 1,
               now() + interval '2 hours', now())$q$,
    '4.9 CHECK rejeita janela de mudanca com fim antes do inicio');

SELECT pg_temp.assert_erro(
    $q$DELETE FROM it_ops.locations WHERE location_id = 1$q$,
    '4.10 FK ON DELETE RESTRICT protege local em uso');

\echo ''
\echo '== 5. TRIGGERS E AUDITORIA =============================================='

-- INSERT gera linha de auditoria.
DO $$
DECLARE
    v_antes bigint;
    v_depois bigint;
    v_id integer;
BEGIN
    SELECT count(*) INTO v_antes FROM it_ops.audit_log WHERE tabela = 'assets';

    INSERT INTO it_ops.assets (patrimonio, asset_type_id, fabricante, modelo,
                               status, criticidade, location_id, data_aquisicao, valor_aquisicao)
    VALUES ('AT-90001', 1, 'TesteCorp', 'Modelo Teste', 'estoque', 'baixa', 1,
            CURRENT_DATE, 1234.56)
    RETURNING asset_id INTO v_id;

    SELECT count(*) INTO v_depois FROM it_ops.audit_log WHERE tabela = 'assets';
    PERFORM pg_temp.assert_true(v_depois = v_antes + 1, '5.1 trigger registra INSERT em audit_log');

    UPDATE it_ops.assets SET status = 'em_uso' WHERE asset_id = v_id;
    PERFORM pg_temp.assert_true(
        EXISTS (SELECT 1 FROM it_ops.audit_log
                 WHERE tabela = 'assets' AND operacao = 'UPDATE'
                   AND registro_id = v_id::text
                   AND dados_antigos ->> 'status' = 'estoque'
                   AND dados_novos   ->> 'status' = 'em_uso'),
        '5.2 trigger registra UPDATE com valores antigo e novo');

    PERFORM pg_temp.assert_true(
        (SELECT atualizado_em > criado_em FROM it_ops.assets WHERE asset_id = v_id),
        '5.3 trigger atualiza a coluna atualizado_em');

    DELETE FROM it_ops.assets WHERE asset_id = v_id;
    PERFORM pg_temp.assert_true(
        EXISTS (SELECT 1 FROM it_ops.audit_log
                 WHERE tabela = 'assets' AND operacao = 'DELETE' AND registro_id = v_id::text),
        '5.4 trigger registra DELETE em audit_log');
END;
$$;

SELECT pg_temp.assert_erro(
    $q$UPDATE it_ops.audit_log SET operacao = 'INSERT' WHERE audit_id =
       (SELECT min(audit_id) FROM it_ops.audit_log)$q$,
    '5.5 audit_log e imutavel (UPDATE bloqueado)');

SELECT pg_temp.assert_erro(
    $q$DELETE FROM it_ops.audit_log WHERE audit_id =
       (SELECT min(audit_id) FROM it_ops.audit_log)$q$,
    '5.6 audit_log e imutavel (DELETE bloqueado)');

-- Trigger de negocio: status resolvido preenche resolvido_em automaticamente.
DO $$
DECLARE
    v_id integer;
BEGIN
    v_id := it_ops.fn_abrir_incidente('Teste automatizado de trigger',
                                      'Incidente criado pela suite de testes.',
                                      3::smallint, 'infraestrutura', 'AT-00003', 'EMP-0008');
    PERFORM pg_temp.assert_true(v_id IS NOT NULL, '5.7 fn_abrir_incidente cria incidente');

    UPDATE it_ops.incidents SET status = 'resolvido' WHERE incident_id = v_id;
    PERFORM pg_temp.assert_true(
        (SELECT resolvido_em IS NOT NULL FROM it_ops.incidents WHERE incident_id = v_id),
        '5.8 trigger preenche resolvido_em ao resolver');

    UPDATE it_ops.incidents SET status = 'fechado' WHERE incident_id = v_id;
    PERFORM pg_temp.assert_true(
        (SELECT fechado_em IS NOT NULL FROM it_ops.incidents WHERE incident_id = v_id),
        '5.9 trigger preenche fechado_em ao fechar');
END;
$$;

SELECT pg_temp.assert_erro(
    $q$UPDATE it_ops.incidents SET status = 'aberto'
       WHERE codigo = 'INC-000001'$q$,
    '5.10 trigger impede reabrir incidente fechado');

\echo ''
\echo '== 6. FUNCOES ==========================================================='

SELECT pg_temp.assert_true(fn_sla_horas(1::smallint) = 4,  '6.1 fn_sla_horas severidade 1 = 4h');
SELECT pg_temp.assert_true(fn_sla_horas(4::smallint) = 72, '6.2 fn_sla_horas severidade 4 = 72h');

SELECT pg_temp.assert_true(
    fn_next_incident_code() ~ '^INC-[0-9]{6}$',
    '6.3 fn_next_incident_code gera codigo no formato correto');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM fn_equipe_hierarquia(
        (SELECT employee_id FROM employees WHERE matricula = 'EMP-0001'))) > 10,
    '6.4 fn_equipe_hierarquia retorna a arvore do diretor');

DO $$
DECLARE
    v_novo integer;
BEGIN
    PERFORM it_ops.fn_transferir_ativo('AT-00026', 'EMP-0011');
    SELECT custodiante_id INTO v_novo FROM it_ops.assets WHERE patrimonio = 'AT-00026';
    PERFORM pg_temp.assert_true(
        v_novo = (SELECT employee_id FROM it_ops.employees WHERE matricula = 'EMP-0011'),
        '6.5 fn_transferir_ativo troca o custodiante');
END;
$$;

SELECT pg_temp.assert_erro(
    $q$SELECT it_ops.fn_transferir_ativo('AT-00026', 'EMP-9999')$q$,
    '6.6 fn_transferir_ativo rejeita matricula inexistente');

\echo ''
\echo '== 7. VIEWS ============================================================='

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM vw_employees_full) = (SELECT count(*) FROM employees),
    '7.1 vw_employees_full preserva a cardinalidade de employees');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM vw_assets_inventory) = (SELECT count(*) FROM assets),
    '7.2 vw_assets_inventory preserva a cardinalidade de assets');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM vw_incidents_sla WHERE status_sla IS NULL) = 0,
    '7.3 vw_incidents_sla classifica o SLA de todas as linhas');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM vw_open_incidents_queue) > 0,
    '7.4 vw_open_incidents_queue retorna a fila de atendimento');

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM vw_department_dashboard) = (SELECT count(*) FROM departments),
    '7.5 vw_department_dashboard cobre todos os departamentos');

\echo ''
\echo '== 8. REGRAS DE NEGOCIO NOS DADOS ======================================='

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM incidents
                 WHERE status IN ('resolvido', 'fechado') AND resolvido_em IS NULL),
    '8.1 incidente resolvido/fechado sempre tem data de resolucao');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM incidents WHERE resolvido_em < aberto_em),
    '8.2 nenhuma resolucao ocorre antes da abertura');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM changes WHERE janela_fim <= janela_inicio),
    '8.3 toda janela de mudanca e valida');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM changes WHERE aprovador_id = solicitante_id),
    '8.4 segregacao de funcoes respeitada nas mudancas');

SELECT pg_temp.assert_true(
    NOT EXISTS (SELECT 1 FROM assets WHERE garantia_ate < data_aquisicao),
    '8.5 garantia nunca termina antes da aquisicao');

\echo ''
\echo '== 9. SEGURANCA E PAPEIS ================================================'

SELECT pg_temp.assert_true(
    (SELECT count(*) FROM pg_roles WHERE rolname IN ('it_analyst', 'it_operator', 'it_dba')) = 3,
    '9.1 papeis it_analyst, it_operator e it_dba existem');

SELECT pg_temp.assert_true(
    NOT has_table_privilege('it_analyst', 'it_ops.incidents', 'INSERT'),
    '9.2 it_analyst NAO pode inserir incidentes');

SELECT pg_temp.assert_true(
    has_table_privilege('it_analyst', 'it_ops.incidents', 'SELECT'),
    '9.3 it_analyst pode consultar incidentes');

SELECT pg_temp.assert_true(
    NOT has_column_privilege('it_analyst', 'it_ops.employees', 'salario', 'SELECT'),
    '9.4 it_analyst NAO enxerga a coluna salario');

SELECT pg_temp.assert_true(
    has_column_privilege('it_analyst', 'it_ops.employees', 'nome', 'SELECT'),
    '9.5 it_analyst enxerga colunas nao sensiveis de employees');

SELECT pg_temp.assert_true(
    NOT has_table_privilege('it_analyst', 'it_ops.audit_log', 'SELECT'),
    '9.6 it_analyst NAO acessa a trilha de auditoria');

SELECT pg_temp.assert_true(
    has_table_privilege('it_operator', 'it_ops.incidents', 'UPDATE'),
    '9.7 it_operator pode atualizar incidentes');

SELECT pg_temp.assert_true(
    NOT has_table_privilege('it_operator', 'it_ops.incidents', 'DELETE'),
    '9.8 it_operator NAO pode excluir incidentes');

SELECT pg_temp.assert_true(
    has_table_privilege('it_dba', 'it_ops.audit_log', 'SELECT'),
    '9.9 it_dba acessa a trilha de auditoria');

\echo ''
\echo '== RESUMO ==============================================================='

SELECT situacao, count(*) AS total
FROM _resultados
GROUP BY situacao
ORDER BY situacao;

SELECT 'TODOS OS ' || count(*) || ' TESTES PASSARAM' AS resultado
FROM _resultados
WHERE situacao = 'PASSOU';

-- Desfaz tudo o que os testes escreveram.
ROLLBACK;
