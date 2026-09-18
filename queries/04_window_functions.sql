-- ============================================================================
-- 04_window_functions.sql  |  IT Operations SQL Lab
-- Tema: funcoes de janela. Diferente de GROUP BY, elas NAO colapsam linhas:
--       cada linha mantem seu detalhe e ganha o calculo do grupo.
-- Cobre: ROW_NUMBER, RANK, DENSE_RANK, NTILE, LAG/LEAD, FIRST/LAST_VALUE,
--        agregacoes com OVER, frames (ROWS/RANGE), medias moveis e totais
--        acumulados.
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) ROW_NUMBER / RANK / DENSE_RANK - as tres formas de ranquear.
-- ROW_NUMBER: sempre unico. RANK: empata e pula. DENSE_RANK: empata sem pular.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador,
       d.nome                        AS departamento,
       e.salario,
       ROW_NUMBER() OVER (ORDER BY e.salario DESC)  AS row_number,
       RANK()       OVER (ORDER BY e.salario DESC)  AS rank,
       DENSE_RANK() OVER (ORDER BY e.salario DESC)  AS dense_rank,
       -- Ranking dentro do proprio departamento.
       RANK() OVER (PARTITION BY d.nome ORDER BY e.salario DESC) AS rank_no_depto
FROM employees e
JOIN departments d ON d.department_id = e.department_id
WHERE e.ativo
ORDER BY e.salario DESC;

-- ---------------------------------------------------------------------------
-- 2) Top-N por grupo: os 2 maiores salarios de cada departamento.
-- Window functions nao podem ir no WHERE, por isso o filtro vai
-- em uma subquery/CTE externa.
-- ---------------------------------------------------------------------------
SELECT departamento, posicao, colaborador, cargo, salario
FROM (
    SELECT d.nome                        AS departamento,
           e.nome || ' ' || e.sobrenome  AS colaborador,
           e.cargo,
           e.salario,
           ROW_NUMBER() OVER (PARTITION BY d.department_id ORDER BY e.salario DESC) AS posicao
    FROM employees e
    JOIN departments d ON d.department_id = e.department_id
    WHERE e.ativo
) ranqueado
WHERE posicao <= 2
ORDER BY departamento, posicao;

-- ---------------------------------------------------------------------------
-- 3) Agregacao com OVER - comparar a linha com o grupo, sem GROUP BY.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador,
       d.nome                        AS departamento,
       e.salario,
       round(avg(e.salario) OVER (PARTITION BY d.department_id), 2) AS media_depto,
       round(e.salario - avg(e.salario) OVER (PARTITION BY d.department_id), 2) AS diferenca,
       round(100.0 * e.salario / sum(e.salario) OVER (PARTITION BY d.department_id), 2) AS pct_folha_depto,
       round(100.0 * e.salario / sum(e.salario) OVER (), 2) AS pct_folha_total
FROM employees e
JOIN departments d ON d.department_id = e.department_id
WHERE e.ativo
ORDER BY d.nome, e.salario DESC;

-- ---------------------------------------------------------------------------
-- 4) LAG / LEAD - comparar com o periodo anterior e o seguinte.
-- Classico para calcular variacao mes a mes.
-- ---------------------------------------------------------------------------
WITH por_mes AS (
    SELECT date_trunc('month', aberto_em)::date AS mes,
           count(*) AS incidentes
    FROM incidents
    GROUP BY 1
)
SELECT to_char(mes, 'YYYY-MM')                        AS mes,
       incidentes,
       LAG(incidentes)  OVER (ORDER BY mes)           AS mes_anterior,
       LEAD(incidentes) OVER (ORDER BY mes)           AS mes_seguinte,
       incidentes - LAG(incidentes) OVER (ORDER BY mes) AS variacao_absoluta,
       round(100.0 * (incidentes - LAG(incidentes) OVER (ORDER BY mes))
             / nullif(LAG(incidentes) OVER (ORDER BY mes), 0), 1) AS variacao_pct,
       CASE
           WHEN LAG(incidentes) OVER (ORDER BY mes) IS NULL THEN 'primeiro periodo'
           WHEN incidentes > LAG(incidentes) OVER (ORDER BY mes) THEN 'alta'
           WHEN incidentes < LAG(incidentes) OVER (ORDER BY mes) THEN 'queda'
           ELSE 'estavel'
       END AS tendencia
FROM por_mes
ORDER BY mes;

-- ---------------------------------------------------------------------------
-- 5) Total acumulado (running total) com frame explicito.
-- ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW = do inicio ate a linha atual.
-- ---------------------------------------------------------------------------
SELECT a.data_aquisicao,
       a.patrimonio,
       a.valor_aquisicao,
       sum(a.valor_aquisicao) OVER (
           ORDER BY a.data_aquisicao, a.asset_id
           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) AS investimento_acumulado,
       round(100.0 * sum(a.valor_aquisicao) OVER (
           ORDER BY a.data_aquisicao, a.asset_id
           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
       ) / sum(a.valor_aquisicao) OVER (), 2) AS pct_acumulado
FROM assets a
ORDER BY a.data_aquisicao, a.asset_id;

-- ---------------------------------------------------------------------------
-- 6) Media movel de 3 periodos - suaviza a serie e revela tendencia.
-- ---------------------------------------------------------------------------
WITH por_semana AS (
    SELECT date_trunc('week', aberto_em)::date AS semana,
           count(*) AS incidentes
    FROM incidents
    GROUP BY 1
)
SELECT semana,
       incidentes,
       round(avg(incidentes) OVER (
           ORDER BY semana
           ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
       ), 2) AS media_movel_3s,
       sum(incidentes) OVER (ORDER BY semana) AS acumulado
FROM por_semana
ORDER BY semana;

-- ---------------------------------------------------------------------------
-- 7) FIRST_VALUE / LAST_VALUE / NTH_VALUE.
-- ATENCAO: o frame padrao (RANGE UNBOUNDED PRECEDING ... CURRENT ROW) faz
-- LAST_VALUE retornar a linha atual. Por isso o frame e declarado
-- explicitamente como UNBOUNDED FOLLOWING.
-- ---------------------------------------------------------------------------
SELECT t.nome                       AS tipo,
       a.patrimonio,
       a.valor_aquisicao,
       FIRST_VALUE(a.patrimonio) OVER w AS mais_caro_do_tipo,
       LAST_VALUE(a.patrimonio)  OVER w AS mais_barato_do_tipo,
       NTH_VALUE(a.patrimonio, 2) OVER w AS segundo_mais_caro
FROM assets a
JOIN asset_types t ON t.asset_type_id = a.asset_type_id
WINDOW w AS (
    PARTITION BY t.asset_type_id
    ORDER BY a.valor_aquisicao DESC
    ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
)
ORDER BY t.nome, a.valor_aquisicao DESC;

-- ---------------------------------------------------------------------------
-- 8) NTILE - dividir em quartis (faixas salariais).
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador,
       e.cargo,
       e.salario,
       NTILE(4) OVER (ORDER BY e.salario) AS quartil,
       CASE NTILE(4) OVER (ORDER BY e.salario)
           WHEN 1 THEN 'Q1 - inicial'
           WHEN 2 THEN 'Q2 - intermediario'
           WHEN 3 THEN 'Q3 - avancado'
           ELSE        'Q4 - lideranca'
       END AS faixa,
       round(PERCENT_RANK() OVER (ORDER BY e.salario)::numeric, 3) AS percentil,
       round(CUME_DIST()    OVER (ORDER BY e.salario)::numeric, 3) AS distribuicao_acumulada
FROM employees e
WHERE e.ativo
ORDER BY e.salario;

-- ---------------------------------------------------------------------------
-- 9) Intervalo entre incidentes do mesmo ativo (MTBF simplificado).
-- LAG sobre o timestamp anterior do mesmo ativo.
-- ---------------------------------------------------------------------------
SELECT a.patrimonio,
       i.codigo,
       i.aberto_em,
       LAG(i.aberto_em) OVER (PARTITION BY a.asset_id ORDER BY i.aberto_em) AS incidente_anterior,
       round(EXTRACT(EPOCH FROM (
           i.aberto_em - LAG(i.aberto_em) OVER (PARTITION BY a.asset_id ORDER BY i.aberto_em)
       )) / 86400.0, 1) AS dias_desde_o_anterior,
       count(*) OVER (PARTITION BY a.asset_id) AS total_incidentes_do_ativo
FROM incidents i
JOIN assets a ON a.asset_id = i.asset_id
ORDER BY a.patrimonio, i.aberto_em;

-- ---------------------------------------------------------------------------
-- 10) Fila priorizada (uso pratico no dia a dia da operacao).
-- ---------------------------------------------------------------------------
SELECT ROW_NUMBER() OVER (ORDER BY i.severidade, i.aberto_em) AS fila,
       i.codigo,
       i.titulo,
       i.severidade,
       coalesce(e.nome || ' ' || e.sobrenome, '(nao atribuido)') AS responsavel,
       round(EXTRACT(EPOCH FROM (now() - i.aberto_em)) / 3600.0, 1) AS horas_em_aberto,
       ROW_NUMBER() OVER (PARTITION BY i.atribuido_para ORDER BY i.severidade, i.aberto_em) AS fila_do_analista,
       count(*) OVER (PARTITION BY i.atribuido_para) AS carga_do_analista
FROM incidents i
LEFT JOIN employees e ON e.employee_id = i.atribuido_para
WHERE i.status IN ('aberto', 'em_andamento', 'aguardando_terceiro')
ORDER BY fila;

-- ---------------------------------------------------------------------------
-- 11) Detectando sequencias (gaps and islands) - dias consecutivos com
-- incidentes criticos. A diferenca entre a data e o ROW_NUMBER e constante
-- dentro de uma sequencia continua.
-- ---------------------------------------------------------------------------
WITH dias AS (
    SELECT DISTINCT date_trunc('day', aberto_em)::date AS dia
    FROM incidents
    WHERE severidade <= 2
),
grupos AS (
    SELECT dia,
           dia - (ROW_NUMBER() OVER (ORDER BY dia))::int AS grupo
    FROM dias
)
SELECT min(dia)        AS inicio_da_sequencia,
       max(dia)        AS fim_da_sequencia,
       count(*)        AS dias_consecutivos
FROM grupos
GROUP BY grupo
HAVING count(*) > 1
ORDER BY inicio_da_sequencia;
