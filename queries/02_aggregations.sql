-- ============================================================================
-- 02_aggregations.sql  |  IT Operations SQL Lab
-- Tema: GROUP BY, HAVING, FILTER, ROLLUP/CUBE/GROUPING SETS, agregacoes
--       condicionais, percentis e agregacao de strings/JSON.
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) Headcount e folha por departamento.
-- FILTER (WHERE ...) e a forma padrao SQL de agregacao condicional;
-- mais legivel que SUM(CASE WHEN ... THEN 1 ELSE 0 END).
-- ---------------------------------------------------------------------------
SELECT d.nome                                        AS departamento,
       count(*)                                      AS total_registros,
       count(*) FILTER (WHERE e.ativo)               AS ativos,
       count(*) FILTER (WHERE NOT e.ativo)           AS desligados,
       round(avg(e.salario) FILTER (WHERE e.ativo), 2) AS salario_medio,
       min(e.salario) FILTER (WHERE e.ativo)         AS salario_minimo,
       max(e.salario) FILTER (WHERE e.ativo)         AS salario_maximo,
       sum(e.salario) FILTER (WHERE e.ativo)         AS folha_mensal
FROM employees e
JOIN departments d ON d.department_id = e.department_id
GROUP BY d.nome
ORDER BY folha_mensal DESC;

-- ---------------------------------------------------------------------------
-- 2) HAVING - filtro APOS a agregacao.
-- WHERE filtra linhas; HAVING filtra grupos.
-- Departamentos com mais de 3 pessoas ativas e salario medio acima de 8 mil.
-- ---------------------------------------------------------------------------
SELECT d.nome            AS departamento,
       count(*)          AS pessoas,
       round(avg(e.salario), 2) AS salario_medio
FROM employees e
JOIN departments d ON d.department_id = e.department_id
WHERE e.ativo                       -- filtro de linha
GROUP BY d.nome
HAVING count(*) > 3                 -- filtro de grupo
   AND avg(e.salario) > 8000
ORDER BY salario_medio DESC;

-- ---------------------------------------------------------------------------
-- 3) Inventario por categoria e status (matriz com agregacao condicional).
-- ---------------------------------------------------------------------------
SELECT t.categoria,
       count(*)                                          AS total,
       count(*) FILTER (WHERE a.status = 'em_uso')       AS em_uso,
       count(*) FILTER (WHERE a.status = 'estoque')      AS estoque,
       count(*) FILTER (WHERE a.status = 'manutencao')   AS manutencao,
       count(*) FILTER (WHERE a.status = 'descartado')   AS descartado,
       to_char(sum(a.valor_aquisicao), 'FM999G999G999D00') AS valor_total,
       round(avg(a.valor_aquisicao), 2)                  AS valor_medio
FROM assets a
JOIN asset_types t ON t.asset_type_id = a.asset_type_id
GROUP BY t.categoria
ORDER BY sum(a.valor_aquisicao) DESC;

-- ---------------------------------------------------------------------------
-- 4) ROLLUP - subtotais hierarquicos (local > categoria > total geral).
-- GROUPING() indica se a linha e um subtotal.
-- ---------------------------------------------------------------------------
SELECT coalesce(l.codigo, 'TOTAL GERAL')     AS local,
       coalesce(t.categoria, '-- subtotal --') AS categoria,
       count(*)                              AS ativos,
       sum(a.valor_aquisicao)                AS valor,
       GROUPING(l.codigo, t.categoria)       AS nivel_agregacao
FROM assets a
JOIN locations   l ON l.location_id   = a.location_id
JOIN asset_types t ON t.asset_type_id = a.asset_type_id
GROUP BY ROLLUP (l.codigo, t.categoria)
ORDER BY GROUPING(l.codigo), l.codigo, GROUPING(t.categoria), t.categoria;

-- ---------------------------------------------------------------------------
-- 5) GROUPING SETS - varias agregacoes diferentes em UMA leitura da tabela.
-- Equivale a tres GROUP BY unidos por UNION ALL, porem mais eficiente.
-- ---------------------------------------------------------------------------
SELECT i.categoria,
       i.severidade,
       count(*) AS incidentes
FROM incidents i
GROUP BY GROUPING SETS ((i.categoria), (i.severidade), ())
ORDER BY i.categoria NULLS LAST, i.severidade NULLS LAST;

-- ---------------------------------------------------------------------------
-- 6) SLA por severidade com percentis.
-- A media esconde a cauda; p50/p90/p95 mostram a experiencia real.
-- ---------------------------------------------------------------------------
SELECT severidade,
       count(*)                                        AS resolvidos,
       round(avg(EXTRACT(EPOCH FROM (resolvido_em - aberto_em)) / 3600.0)::numeric, 2) AS mttr_medio_h,
       round(percentile_cont(0.50) WITHIN GROUP (
           ORDER BY EXTRACT(EPOCH FROM (resolvido_em - aberto_em)) / 3600.0)::numeric, 2) AS mediana_h,
       round(percentile_cont(0.90) WITHIN GROUP (
           ORDER BY EXTRACT(EPOCH FROM (resolvido_em - aberto_em)) / 3600.0)::numeric, 2) AS p90_h,
       round(percentile_cont(0.95) WITHIN GROUP (
           ORDER BY EXTRACT(EPOCH FROM (resolvido_em - aberto_em)) / 3600.0)::numeric, 2) AS p95_h,
       fn_sla_horas(severidade)                        AS sla_contratual_h,
       count(*) FILTER (
           WHERE resolvido_em - aberto_em > (fn_sla_horas(severidade) || ' hours')::interval
       )                                               AS violacoes
FROM incidents
WHERE resolvido_em IS NOT NULL
GROUP BY severidade
ORDER BY severidade;

-- ---------------------------------------------------------------------------
-- 7) Evolucao mensal de incidentes (serie temporal agregada).
-- ---------------------------------------------------------------------------
SELECT to_char(date_trunc('month', aberto_em), 'YYYY-MM') AS mes,
       count(*)                                          AS abertos,
       count(*) FILTER (WHERE severidade = 1)            AS criticos,
       count(*) FILTER (WHERE resolvido_em IS NOT NULL)  AS resolvidos,
       round(100.0 * count(*) FILTER (WHERE resolvido_em IS NOT NULL) / count(*), 1) AS pct_resolucao
FROM incidents
GROUP BY 1
ORDER BY 1;

-- ---------------------------------------------------------------------------
-- 8) Ranking de analistas por volume e eficiencia.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome            AS analista,
       d.nome                                  AS departamento,
       count(i.incident_id)                    AS atendidos,
       count(*) FILTER (WHERE i.severidade <= 2) AS criticos_altos,
       round(avg(EXTRACT(EPOCH FROM (i.resolvido_em - i.aberto_em)) / 3600.0)::numeric, 2) AS mttr_h
FROM incidents i
JOIN employees   e ON e.employee_id   = i.atribuido_para
JOIN departments d ON d.department_id = e.department_id
GROUP BY e.employee_id, e.nome, e.sobrenome, d.nome
HAVING count(i.incident_id) >= 3
ORDER BY atendidos DESC, mttr_h ASC;

-- ---------------------------------------------------------------------------
-- 9) string_agg e jsonb_agg - agregando texto e documentos.
-- Util para montar payloads de API direto no banco.
-- ---------------------------------------------------------------------------
SELECT d.nome AS departamento,
       count(*) AS pessoas,
       string_agg(e.nome || ' ' || e.sobrenome, '; ' ORDER BY e.sobrenome) AS equipe
FROM employees e
JOIN departments d ON d.department_id = e.department_id
WHERE e.ativo
GROUP BY d.nome
ORDER BY d.nome;

SELECT l.codigo AS local,
       jsonb_pretty(jsonb_agg(
           jsonb_build_object('patrimonio', a.patrimonio,
                              'modelo',     a.modelo,
                              'status',     a.status)
           ORDER BY a.patrimonio
       )) AS inventario_json
FROM assets a
JOIN locations l ON l.location_id = a.location_id
WHERE l.codigo = 'RIO-01'
GROUP BY l.codigo;

-- ---------------------------------------------------------------------------
-- 10) Taxa de sucesso das mudancas por tipo e risco.
-- ---------------------------------------------------------------------------
SELECT tipo,
       risco,
       count(*)                                   AS total,
       count(*) FILTER (WHERE status = 'executada') AS executadas,
       count(*) FILTER (WHERE sucesso)            AS com_sucesso,
       count(*) FILTER (WHERE sucesso IS FALSE)   AS com_falha,
       round(100.0 * count(*) FILTER (WHERE sucesso)
             / nullif(count(*) FILTER (WHERE status = 'executada'), 0), 1) AS pct_sucesso
FROM changes
GROUP BY tipo, risco
ORDER BY tipo, risco;

-- ---------------------------------------------------------------------------
-- 11) Estatisticas descritivas de valores de ativos.
-- stddev/variance ajudam a identificar dispersao do parque.
-- ---------------------------------------------------------------------------
SELECT t.nome                             AS tipo,
       count(*)                           AS qtd,
       round(avg(a.valor_aquisicao), 2)   AS media,
       round(stddev_samp(a.valor_aquisicao), 2) AS desvio_padrao,
       min(a.valor_aquisicao)             AS minimo,
       max(a.valor_aquisicao)             AS maximo,
       round((max(a.valor_aquisicao) - min(a.valor_aquisicao)), 2) AS amplitude
FROM assets a
JOIN asset_types t ON t.asset_type_id = a.asset_type_id
GROUP BY t.nome
HAVING count(*) > 1
ORDER BY media DESC;

-- ---------------------------------------------------------------------------
-- 12) Atividade da trilha de auditoria por tabela e operacao.
-- ---------------------------------------------------------------------------
SELECT tabela,
       operacao,
       count(*)          AS eventos,
       min(ocorrido_em)  AS primeiro_evento,
       max(ocorrido_em)  AS ultimo_evento
FROM audit_log
GROUP BY ROLLUP (tabela, operacao)
ORDER BY tabela NULLS LAST, operacao NULLS LAST;
