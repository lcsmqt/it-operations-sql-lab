-- ============================================================================
-- 06_performance.sql  |  IT Operations SQL Lab
-- Tema: leitura de planos de execucao com EXPLAIN / EXPLAIN ANALYZE,
--       indices usados vs ignorados, sargabilidade, estatisticas e
--       diagnostico com as views pg_stat_*.
--
-- Como ler um plano:
--   - leia de dentro para fora / de baixo para cima;
--   - "cost=inicio..total" e uma estimativa em unidades arbitrarias;
--   - "rows" estimado x "actual rows" muito diferentes = estatisticas ruins;
--   - Seq Scan nao e sempre ruim: em tabelas pequenas e mais rapido que indice;
--   - BUFFERS mostra o volume real de I/O (shared hit = cache, read = disco).
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 0) Tamanho dos objetos: contexto antes de otimizar qualquer coisa.
-- ---------------------------------------------------------------------------
SELECT c.relname                                          AS objeto,
       pg_size_pretty(pg_total_relation_size(c.oid))       AS tamanho_total,
       pg_size_pretty(pg_relation_size(c.oid))             AS tamanho_tabela,
       pg_size_pretty(pg_indexes_size(c.oid))              AS tamanho_indices,
       c.reltuples::bigint                                 AS linhas_estimadas
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'it_ops' AND c.relkind = 'r'
ORDER BY pg_total_relation_size(c.oid) DESC;

-- ---------------------------------------------------------------------------
-- 1) EXPLAIN simples - apenas a ESTIMATIVA, sem executar a query.
-- Use quando a query e cara ou destrutiva.
-- ---------------------------------------------------------------------------
EXPLAIN
SELECT * FROM incidents WHERE status = 'aberto';

-- ---------------------------------------------------------------------------
-- 2) EXPLAIN ANALYZE - executa de verdade e mostra o tempo real.
-- Opcoes uteis: BUFFERS (I/O), VERBOSE (colunas), FORMAT TEXT|JSON.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, TIMING)
SELECT i.codigo, i.titulo, i.severidade, i.aberto_em
FROM incidents i
WHERE i.status IN ('aberto', 'em_andamento', 'aguardando_terceiro')
ORDER BY i.aberto_em DESC;
-- ESPERADO: com ix_incidents_status_aberto o planner pode usar Index Scan.
-- Em tabelas pequenas (56 linhas) o Seq Scan vence - isso e correto.

-- ---------------------------------------------------------------------------
-- 3) Indice PARCIAL em acao.
-- A condicao da query precisa "casar" com a condicao WHERE do indice.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT incident_id, codigo, severidade
FROM incidents
WHERE atribuido_para = 6
  AND status IN ('aberto', 'em_andamento', 'aguardando_terceiro');

-- ---------------------------------------------------------------------------
-- 4) SARGABILIDADE - o erro classico de performance.
-- Aplicar funcao na COLUNA impede o uso do indice comum.
-- ---------------------------------------------------------------------------

-- RUIM: a funcao envolve a coluna; o indice em aberto_em nao pode ser usado.
EXPLAIN (ANALYZE)
SELECT count(*) FROM incidents
WHERE EXTRACT(YEAR FROM aberto_em) = EXTRACT(YEAR FROM now());

-- BOM: a mesma pergunta escrita como INTERVALO (sargable).
EXPLAIN (ANALYZE)
SELECT count(*) FROM incidents
WHERE aberto_em >= date_trunc('year', now())
  AND aberto_em <  date_trunc('year', now()) + interval '1 year';

-- RUIM: LIKE com curinga a esquerda nao usa B-tree.
EXPLAIN (ANALYZE)
SELECT patrimonio FROM assets WHERE modelo LIKE '%Pro%';

-- BOM: prefixo fixo permite Index Scan (com collation adequada / text_pattern_ops).
EXPLAIN (ANALYZE)
SELECT patrimonio FROM assets WHERE patrimonio LIKE 'AT-000%';

-- ---------------------------------------------------------------------------
-- 5) Indice de EXPRESSAO: a consulta precisa repetir a expressao indexada.
-- ix_employees_nome_lower foi criado sobre lower(nome || ' ' || sobrenome).
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE)
SELECT matricula, nome, sobrenome
FROM employees
WHERE lower(nome || ' ' || sobrenome) = 'marcos oliveira';

-- ---------------------------------------------------------------------------
-- 6) Busca full-text com indice GIN.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE)
SELECT codigo, titulo
FROM incidents
WHERE to_tsvector('portuguese', titulo || ' ' || coalesce(descricao, ''))
      @@ to_tsquery('portuguese', 'backup | firewall');

-- ---------------------------------------------------------------------------
-- 7) Comparando estrategias de JOIN.
-- O planner escolhe entre Nested Loop, Hash Join e Merge Join conforme
-- o tamanho estimado das relacoes.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS)
SELECT d.nome, count(*) AS incidentes
FROM incidents i
JOIN employees   e ON e.employee_id   = i.reportado_por
JOIN departments d ON d.department_id = e.department_id
GROUP BY d.nome;

-- Forcando o planner a NAO usar hash join, para comparar os tempos.
-- (enable_* sao apenas ferramentas de diagnostico; nunca use em producao.)
SET enable_hashjoin = off;
EXPLAIN (ANALYZE)
SELECT d.nome, count(*) AS incidentes
FROM incidents i
JOIN employees   e ON e.employee_id   = i.reportado_por
JOIN departments d ON d.department_id = e.department_id
GROUP BY d.nome;
RESET enable_hashjoin;

-- ---------------------------------------------------------------------------
-- 8) Seq Scan x Index Scan forcados: provando que indice nem sempre ganha.
-- ---------------------------------------------------------------------------
SET enable_seqscan = off;
EXPLAIN (ANALYZE) SELECT count(*) FROM incidents WHERE severidade = 1;
RESET enable_seqscan;

EXPLAIN (ANALYZE) SELECT count(*) FROM incidents WHERE severidade = 1;

-- ---------------------------------------------------------------------------
-- 9) Estatisticas desatualizadas levam a planos ruins.
-- Demonstracao: o planner depende de pg_statistic, alimentado por ANALYZE.
-- ---------------------------------------------------------------------------
SELECT schemaname, relname, n_live_tup, n_dead_tup,
       last_analyze, last_autoanalyze, last_vacuum, last_autovacuum
FROM pg_stat_user_tables
WHERE schemaname = 'it_ops'
ORDER BY n_live_tup DESC;

ANALYZE incidents;
EXPLAIN (ANALYZE) SELECT * FROM incidents WHERE severidade = 2;

-- ---------------------------------------------------------------------------
-- 10) Uso real dos indices: quais valem o custo de manutencao.
-- idx_scan = 0 depois de um periodo representativo => candidato a DROP.
-- ---------------------------------------------------------------------------
SELECT relname                           AS tabela,
       indexrelname                      AS indice,
       idx_scan                          AS vezes_usado,
       idx_tup_read                      AS tuplas_lidas,
       pg_size_pretty(pg_relation_size(indexrelid)) AS tamanho
FROM pg_stat_user_indexes
WHERE schemaname = 'it_ops'
ORDER BY idx_scan ASC, pg_relation_size(indexrelid) DESC;

-- Cache hit ratio: abaixo de 0.99 em OLTP sugere pouca memoria (shared_buffers).
SELECT relname,
       heap_blks_read  AS blocos_do_disco,
       heap_blks_hit   AS blocos_do_cache,
       round(heap_blks_hit::numeric
             / nullif(heap_blks_hit + heap_blks_read, 0), 4) AS cache_hit_ratio
FROM pg_statio_user_tables
WHERE schemaname = 'it_ops'
ORDER BY heap_blks_read DESC;

-- ---------------------------------------------------------------------------
-- 11) Otimizando uma query pesada: da versao ingenua para a versao boa.
-- ---------------------------------------------------------------------------

-- VERSAO INGENUA: subconsulta escalar correlacionada executada por linha.
EXPLAIN (ANALYZE, BUFFERS)
SELECT a.patrimonio,
       (SELECT count(*) FROM incidents i WHERE i.asset_id = a.asset_id) AS incidentes,
       (SELECT max(i.aberto_em) FROM incidents i WHERE i.asset_id = a.asset_id) AS ultimo
FROM assets a;

-- VERSAO OTIMIZADA: uma unica varredura de incidents com LEFT JOIN agregado.
EXPLAIN (ANALYZE, BUFFERS)
SELECT a.patrimonio,
       coalesce(s.incidentes, 0) AS incidentes,
       s.ultimo
FROM assets a
LEFT JOIN (
    SELECT asset_id, count(*) AS incidentes, max(aberto_em) AS ultimo
    FROM incidents
    WHERE asset_id IS NOT NULL
    GROUP BY asset_id
) s ON s.asset_id = a.asset_id;

-- ---------------------------------------------------------------------------
-- 12) Plano em JSON: formato usado por ferramentas de visualizacao
-- (ex.: explain.dalibo.com, pev2 - ambos gratuitos).
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
SELECT * FROM vw_incidents_sla WHERE status_sla = 'violado';

-- ---------------------------------------------------------------------------
-- 13) MATERIALIZED VIEW: por que materializar.
-- Compare o custo da agregacao ao vivo com a leitura da MV.
-- ---------------------------------------------------------------------------
EXPLAIN (ANALYZE)
SELECT date_trunc('month', aberto_em)::date, categoria, severidade, count(*)
FROM incidents
GROUP BY 1, 2, 3;

EXPLAIN (ANALYZE)
SELECT * FROM mv_monthly_incident_stats;

-- ---------------------------------------------------------------------------
-- 14) pg_stat_statements: as queries mais caras do servidor.
-- A extensao ja e pre-carregada pelo docker-compose.yml deste projeto.
-- ---------------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pg_stat_statements;

SELECT round(total_exec_time::numeric, 2) AS tempo_total_ms,
       calls                              AS execucoes,
       round(mean_exec_time::numeric, 2)  AS tempo_medio_ms,
       round(100.0 * shared_blks_hit
             / nullif(shared_blks_hit + shared_blks_read, 0), 2) AS cache_pct,
       left(query, 90)                    AS consulta
FROM pg_stat_statements
ORDER BY total_exec_time DESC
LIMIT 15;

-- ---------------------------------------------------------------------------
-- 15) Manutencao: bloat e VACUUM.
-- UPDATE/DELETE deixam "tuplas mortas"; o autovacuum limpa, mas em cargas
-- pesadas pode ser necessario agir manualmente.
-- ---------------------------------------------------------------------------
SELECT relname,
       n_live_tup    AS linhas_vivas,
       n_dead_tup    AS linhas_mortas,
       round(100.0 * n_dead_tup / nullif(n_live_tup + n_dead_tup, 0), 2) AS pct_bloat
FROM pg_stat_user_tables
WHERE schemaname = 'it_ops'
ORDER BY n_dead_tup DESC;

-- VACUUM (ANALYZE) it_ops.incidents;   -- limpeza + estatisticas
-- REINDEX INDEX CONCURRENTLY it_ops.ix_incidents_status_aberto;  -- indice inchado
