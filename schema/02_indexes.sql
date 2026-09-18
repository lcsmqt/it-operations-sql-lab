-- ============================================================================
-- 02_indexes.sql  |  IT Operations SQL Lab
-- Objetivo: criar indices secundarios. Cada indice tem um comentario com o
--           PORQUE (qual consulta ele acelera) e o CUSTO (escrita/espaco).
-- Regra geral: indice so se justifica por um padrao de consulta real.
-- PK e UNIQUE ja criam indices automaticamente - nao duplicar.
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- EMPLOYEES
-- ---------------------------------------------------------------------------

-- PORQUE: praticamente todo relatorio agrega/filtra colaboradores por
-- departamento (JOIN departments -> employees). Sem este indice o planner
-- faz Seq Scan em employees a cada join.
CREATE INDEX ix_employees_department ON employees (department_id);

-- PORQUE: filtros por site (headcount por local, ativos por local).
CREATE INDEX ix_employees_location ON employees (location_id);

-- PORQUE: CTE recursiva de hierarquia navega gestor_id -> employee_id.
-- A FK nao cria indice do lado filho no PostgreSQL; sem ele a recursao
-- degrada para Seq Scan por nivel.
CREATE INDEX ix_employees_gestor ON employees (gestor_id);

-- PORQUE: a maioria das telas lista apenas colaboradores ativos.
-- Indice PARCIAL: ocupa menos espaco e so indexa as linhas relevantes.
CREATE INDEX ix_employees_ativos ON employees (department_id, cargo)
    WHERE ativo;

-- PORQUE: busca case-insensitive por nome completo (ex.: campo de busca da UI).
-- Indice de EXPRESSAO: o planner so o usa se a consulta repetir a expressao.
CREATE INDEX ix_employees_nome_lower ON employees (lower(nome || ' ' || sobrenome));

-- ---------------------------------------------------------------------------
-- ASSETS
-- ---------------------------------------------------------------------------

-- PORQUE: inventario por tipo (quantos notebooks, quantos switches).
CREATE INDEX ix_assets_type ON assets (asset_type_id);

-- PORQUE: consultas de inventario por site combinadas com status
-- ("o que esta em estoque em SPO-01"). Indice COMPOSTO segue a regra
-- da esquerda para a direita: serve para (location_id) e (location_id, status).
CREATE INDEX ix_assets_location_status ON assets (location_id, status);

-- PORQUE: "quais ativos estao com o colaborador X" e joins de devolucao.
CREATE INDEX ix_assets_custodiante ON assets (custodiante_id)
    WHERE custodiante_id IS NOT NULL;

-- PORQUE: alerta de garantia vencendo nos proximos N dias.
-- Parcial: linhas descartadas nao interessam para o alerta.
CREATE INDEX ix_assets_garantia ON assets (garantia_ate)
    WHERE status <> 'descartado';

-- PORQUE: relatorios financeiros ordenam por valor dentro do departamento.
-- DESC evita um passo de sort quando a consulta pede os mais caros primeiro.
CREATE INDEX ix_assets_departamento_valor ON assets (department_id, valor_aquisicao DESC);

-- ---------------------------------------------------------------------------
-- INCIDENTS
-- ---------------------------------------------------------------------------

-- PORQUE: fila operacional = filtrar por status e ordenar por abertura.
-- O indice composto atende WHERE status = ... ORDER BY aberto_em DESC
-- sem Sort adicional.
CREATE INDEX ix_incidents_status_aberto ON incidents (status, aberto_em DESC);

-- PORQUE: historico de incidentes de um ativo (drill-down no CMDB).
CREATE INDEX ix_incidents_asset ON incidents (asset_id);

-- PORQUE: painel do analista ("meus incidentes abertos").
-- Parcial: o painel nunca mostra itens fechados/cancelados.
CREATE INDEX ix_incidents_atribuido_abertos ON incidents (atribuido_para, severidade)
    WHERE status IN ('aberto', 'em_andamento', 'aguardando_terceiro');

-- PORQUE: SLA por severidade em janelas de tempo (MTTR mensal).
CREATE INDEX ix_incidents_severidade_data ON incidents (severidade, aberto_em);

-- PORQUE: agregacoes mensais por mes de abertura.
-- Detalhe importante: date_trunc(text, timestamptz) e STABLE (depende do
-- TimeZone da sessao) e NAO pode ser indexada. Convertendo para timestamp
-- sem fuso com "AT TIME ZONE 'UTC'" a expressao vira IMMUTABLE.
CREATE INDEX ix_incidents_mes ON incidents (date_trunc('month', (aberto_em AT TIME ZONE 'UTC')));

-- PORQUE: busca textual simples em titulo/descricao (full-text em portugues).
-- GIN e o metodo adequado para tsvector.
CREATE INDEX ix_incidents_busca_texto ON incidents
    USING gin (to_tsvector('portuguese', titulo || ' ' || coalesce(descricao, '')));

-- ---------------------------------------------------------------------------
-- CHANGES
-- ---------------------------------------------------------------------------

-- PORQUE: calendario de mudancas (CAB) filtra por janela e status.
CREATE INDEX ix_changes_janela ON changes (janela_inicio, status);

-- PORQUE: rastreabilidade mudanca -> ativo e mudanca -> incidente.
CREATE INDEX ix_changes_asset ON changes (asset_id);
CREATE INDEX ix_changes_incident ON changes (incident_id) WHERE incident_id IS NOT NULL;

-- PORQUE: auditoria de segregacao de funcoes (quem aprovou o que).
CREATE INDEX ix_changes_aprovador ON changes (aprovador_id);

-- ---------------------------------------------------------------------------
-- AUDIT_LOG
-- ---------------------------------------------------------------------------

-- PORQUE: consulta tipica de auditoria = "o que aconteceu na tabela X
-- entre as datas Y e Z", sempre em ordem cronologica reversa.
CREATE INDEX ix_audit_tabela_data ON audit_log (tabela, ocorrido_em DESC);

-- PORQUE: trilha de um registro especifico (ex.: historico do asset 42).
CREATE INDEX ix_audit_registro ON audit_log (tabela, registro_id);

-- PORQUE: investigacao por conteudo do payload JSON (quem mudou o campo status).
-- GIN com jsonb_path_ops e menor e mais rapido para o operador @>.
CREATE INDEX ix_audit_dados_novos ON audit_log USING gin (dados_novos jsonb_path_ops);

-- ---------------------------------------------------------------------------
-- Estatisticas: o planner depende delas para escolher indice vs seq scan.
-- Rodar ANALYZE apos cargas grandes (ver data/01_seed.sql e scripts/load.ps1).
-- ---------------------------------------------------------------------------
ANALYZE locations;
ANALYZE departments;
ANALYZE employees;
ANALYZE asset_types;
ANALYZE assets;
ANALYZE incidents;
ANALYZE changes;
ANALYZE audit_log;

-- Diagnostico util em producao:
--   SELECT relname, indexrelname, idx_scan
--   FROM pg_stat_user_indexes
--   WHERE schemaname = 'it_ops'
--   ORDER BY idx_scan ASC;   -- idx_scan = 0 indica indice candidato a remocao.
