-- ============================================================================
-- 03_ctes.sql  |  IT Operations SQL Lab
-- Tema: Common Table Expressions (WITH), CTEs encadeadas, CTE RECURSIVA,
--       MATERIALIZED / NOT MATERIALIZED e CTEs com escrita (data-modifying).
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) CTE simples - nomear um passo intermediario deixa a query legivel.
-- ---------------------------------------------------------------------------
WITH incidentes_abertos AS (
    SELECT *
    FROM incidents
    WHERE status IN ('aberto', 'em_andamento', 'aguardando_terceiro')
)
SELECT severidade,
       count(*) AS quantidade,
       round(avg(EXTRACT(EPOCH FROM (now() - aberto_em)) / 3600.0)::numeric, 1) AS idade_media_horas
FROM incidentes_abertos
GROUP BY severidade
ORDER BY severidade;

-- ---------------------------------------------------------------------------
-- 2) CTEs encadeadas - pipeline de transformacao em etapas.
-- Cada CTE consome a anterior, como um "ETL" declarativo.
-- ---------------------------------------------------------------------------
WITH base AS (
    SELECT i.incident_id,
           i.severidade,
           i.aberto_em,
           i.resolvido_em,
           e.department_id
    FROM incidents i
    JOIN employees e ON e.employee_id = i.reportado_por
    WHERE i.resolvido_em IS NOT NULL
),
com_duracao AS (
    SELECT base.*,
           EXTRACT(EPOCH FROM (resolvido_em - aberto_em)) / 3600.0 AS horas
    FROM base
),
por_departamento AS (
    SELECT department_id,
           count(*)                AS resolvidos,
           round(avg(horas)::numeric, 2) AS mttr_h,
           round(max(horas)::numeric, 2) AS pior_caso_h
    FROM com_duracao
    GROUP BY department_id
)
SELECT d.nome AS departamento, p.resolvidos, p.mttr_h, p.pior_caso_h
FROM por_departamento p
JOIN departments d ON d.department_id = p.department_id
ORDER BY p.mttr_h DESC;

-- ---------------------------------------------------------------------------
-- 3) CTE RECURSIVA - hierarquia organizacional completa.
-- Parte ancora (gestores sem chefe) UNION ALL parte recursiva.
-- O limite de nivel evita loop infinito caso exista ciclo nos dados.
-- ---------------------------------------------------------------------------
WITH RECURSIVE hierarquia AS (
    -- Ancora: topo da organizacao.
    SELECT e.employee_id,
           e.nome || ' ' || e.sobrenome AS nome,
           e.cargo,
           e.gestor_id,
           0                            AS nivel,
           e.nome || ' ' || e.sobrenome AS caminho,
           ARRAY[e.employee_id]         AS visitados
    FROM employees e
    WHERE e.gestor_id IS NULL AND e.ativo

    UNION ALL

    -- Recursao: subordinados diretos de quem ja esta na arvore.
    SELECT f.employee_id,
           f.nome || ' ' || f.sobrenome,
           f.cargo,
           f.gestor_id,
           h.nivel + 1,
           h.caminho || ' > ' || f.nome || ' ' || f.sobrenome,
           h.visitados || f.employee_id
    FROM employees f
    JOIN hierarquia h ON h.employee_id = f.gestor_id
    WHERE f.ativo
      AND NOT f.employee_id = ANY (h.visitados)  -- protecao contra ciclos
      AND h.nivel < 10
)
SELECT repeat('    ', nivel) || nome AS organograma,
       cargo,
       nivel,
       caminho
FROM hierarquia
ORDER BY caminho;

-- ---------------------------------------------------------------------------
-- 4) CTE recursiva com agregacao - tamanho total de cada equipe
-- (subordinados diretos + indiretos).
-- ---------------------------------------------------------------------------
WITH RECURSIVE subordinados AS (
    SELECT employee_id AS raiz, employee_id, 0 AS nivel
    FROM employees
    WHERE ativo

    UNION ALL

    SELECT s.raiz, f.employee_id, s.nivel + 1
    FROM employees f
    JOIN subordinados s ON s.employee_id = f.gestor_id
    WHERE f.ativo AND s.nivel < 10
)
SELECT e.nome || ' ' || e.sobrenome AS gestor,
       e.cargo,
       count(*) - 1                  AS tamanho_da_equipe  -- descontando ele mesmo
FROM subordinados s
JOIN employees e ON e.employee_id = s.raiz
GROUP BY e.employee_id, e.nome, e.sobrenome, e.cargo
HAVING count(*) > 1
ORDER BY tamanho_da_equipe DESC;

-- ---------------------------------------------------------------------------
-- 5) CTE recursiva para gerar SERIE TEMPORAL.
-- Garante todos os meses no relatorio, inclusive os sem incidentes.
-- (generate_series faz o mesmo; aqui o objetivo e didatico.)
-- ---------------------------------------------------------------------------
WITH RECURSIVE meses AS (
    SELECT date_trunc('month', now() - interval '5 months')::date AS mes
    UNION ALL
    SELECT (mes + interval '1 month')::date
    FROM meses
    WHERE mes < date_trunc('month', now())::date
)
SELECT to_char(m.mes, 'YYYY-MM')      AS mes,
       count(i.incident_id)           AS incidentes,
       count(i.incident_id) FILTER (WHERE i.severidade <= 2) AS criticos_altos
FROM meses m
LEFT JOIN incidents i
       ON date_trunc('month', i.aberto_em)::date = m.mes
GROUP BY m.mes
ORDER BY m.mes;

-- ---------------------------------------------------------------------------
-- 6) MATERIALIZED vs NOT MATERIALIZED.
-- No PostgreSQL 12+ o otimizador pode "inlinar" a CTE. Use as dicas quando
-- souber mais que o planner:
--   MATERIALIZED     -> calcula UMA vez (bom se a CTE e cara e reutilizada)
--   NOT MATERIALIZED -> permite empurrar filtros para dentro da CTE
-- ---------------------------------------------------------------------------
WITH custo_por_ativo AS MATERIALIZED (
    SELECT a.asset_id,
           a.patrimonio,
           a.valor_aquisicao,
           count(i.incident_id) AS incidentes
    FROM assets a
    LEFT JOIN incidents i ON i.asset_id = a.asset_id
    GROUP BY a.asset_id, a.patrimonio, a.valor_aquisicao
)
SELECT c.patrimonio,
       c.valor_aquisicao,
       c.incidentes,
       round(c.valor_aquisicao / nullif(c.incidentes, 0), 2) AS valor_por_incidente
FROM custo_por_ativo c
WHERE c.incidentes > 0
ORDER BY c.incidentes DESC, c.valor_aquisicao DESC
LIMIT 15;

-- ---------------------------------------------------------------------------
-- 7) CTE + window function - ativos mais problematicos por local.
-- ---------------------------------------------------------------------------
WITH incidentes_por_ativo AS (
    SELECT a.asset_id,
           a.patrimonio,
           a.modelo,
           l.codigo AS local,
           count(i.incident_id) AS total_incidentes
    FROM assets a
    JOIN locations l ON l.location_id = a.location_id
    LEFT JOIN incidents i ON i.asset_id = a.asset_id
    GROUP BY a.asset_id, a.patrimonio, a.modelo, l.codigo
),
ranqueado AS (
    SELECT *,
           RANK() OVER (PARTITION BY local ORDER BY total_incidentes DESC) AS posicao
    FROM incidentes_por_ativo
    WHERE total_incidentes > 0
)
SELECT local, posicao, patrimonio, modelo, total_incidentes
FROM ranqueado
WHERE posicao <= 3
ORDER BY local, posicao;

-- ---------------------------------------------------------------------------
-- 8) CTE com ESCRITA (data-modifying CTE) dentro de uma TRANSACAO.
-- Fecha em lote incidentes resolvidos ha mais de 30 dias e devolve o que mudou.
-- Aqui usamos ROLLBACK para nao alterar os dados do laboratorio.
-- ---------------------------------------------------------------------------
BEGIN;

WITH candidatos AS (
    SELECT incident_id
    FROM incidents
    WHERE status = 'resolvido'
      AND resolvido_em < now() - interval '30 days'
),
fechados AS (
    UPDATE incidents i
       SET status = 'fechado',
           fechado_em = now()
      FROM candidatos c
     WHERE i.incident_id = c.incident_id
    RETURNING i.codigo, i.severidade, i.resolvido_em
)
SELECT count(*) AS incidentes_fechados,
       min(resolvido_em) AS mais_antigo,
       max(resolvido_em) AS mais_recente
FROM fechados;

-- Demonstracao: desfaz tudo. Troque por COMMIT para aplicar de verdade.
ROLLBACK;

-- ---------------------------------------------------------------------------
-- 9) CTE para deteccao de anomalia: ativos fora do padrao de preco do tipo.
-- ---------------------------------------------------------------------------
WITH estatisticas AS (
    SELECT asset_type_id,
           avg(valor_aquisicao)         AS media,
           stddev_samp(valor_aquisicao) AS desvio
    FROM assets
    GROUP BY asset_type_id
    HAVING count(*) > 2
)
SELECT a.patrimonio,
       t.nome                        AS tipo,
       a.valor_aquisicao,
       round(s.media, 2)             AS media_do_tipo,
       round(((a.valor_aquisicao - s.media) / nullif(s.desvio, 0))::numeric, 2) AS z_score
FROM assets a
JOIN estatisticas s ON s.asset_type_id = a.asset_type_id
JOIN asset_types  t ON t.asset_type_id = a.asset_type_id
WHERE abs((a.valor_aquisicao - s.media) / nullif(s.desvio, 0)) > 1.5
ORDER BY abs((a.valor_aquisicao - s.media) / nullif(s.desvio, 0)) DESC;
