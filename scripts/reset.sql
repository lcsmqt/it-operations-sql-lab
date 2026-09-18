-- ============================================================================
-- reset.sql  |  IT Operations SQL Lab
-- Objetivo: destruir e recriar o schema it_ops do zero.
-- Uso:
--   psql -v ON_ERROR_STOP=1 -U postgres -d it_operations -f scripts/reset.sql
--
-- ATENCAO: apaga TODOS os dados. Nao existe undo.
-- Os papeis (it_analyst, ana_analyst, etc.) NAO sao removidos: eles vivem
-- no cluster, nao no schema, e o 05_roles.sql e idempotente.
-- ============================================================================

\set ON_ERROR_STOP on

\echo '>> Recriando schema it_ops...'
\i schema/01_schema.sql

\echo '>> Recriando indices...'
\i schema/02_indexes.sql

\echo '>> Recriando visoes...'
\i schema/03_views.sql

\echo '>> Recriando funcoes e triggers...'
\i schema/04_functions.sql

\echo '>> Aplicando papeis e privilegios...'
\i schema/05_roles.sql

\echo '>> Carregando dados de demonstracao...'
\i data/01_seed.sql

\echo '>> Reset concluido.'
SELECT 'locations' AS tabela, count(*) FROM it_ops.locations
UNION ALL SELECT 'employees', count(*) FROM it_ops.employees
UNION ALL SELECT 'assets',    count(*) FROM it_ops.assets
UNION ALL SELECT 'incidents', count(*) FROM it_ops.incidents
UNION ALL SELECT 'changes',   count(*) FROM it_ops.changes
UNION ALL SELECT 'audit_log', count(*) FROM it_ops.audit_log
ORDER BY 1;
