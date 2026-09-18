-- ============================================================================
-- 01_joins.sql  |  IT Operations SQL Lab
-- Tema: JOINs (INNER, LEFT, RIGHT, FULL, SELF, CROSS, ANTI e SEMI JOIN).
-- Execute com:  psql -U postgres -d it_operations -f queries/01_joins.sql
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) INNER JOIN - o basico: colaborador com departamento e local.
-- INNER descarta linhas sem correspondencia dos dois lados.
-- ---------------------------------------------------------------------------
SELECT e.matricula,
       e.nome || ' ' || e.sobrenome AS colaborador,
       e.cargo,
       d.nome                        AS departamento,
       l.codigo                      AS local,
       l.cidade
FROM employees e
JOIN departments d ON d.department_id = e.department_id
JOIN locations   l ON l.location_id   = e.location_id
WHERE e.ativo
ORDER BY d.nome, e.sobrenome
LIMIT 20;

-- ---------------------------------------------------------------------------
-- 2) LEFT JOIN - inventario mesmo quando o ativo nao tem custodiante.
-- Se usassemos INNER, os ativos em estoque desapareceriam do relatorio.
-- ---------------------------------------------------------------------------
SELECT a.patrimonio,
       t.nome                                    AS tipo,
       a.status,
       coalesce(c.nome || ' ' || c.sobrenome, '(em estoque)') AS custodiante,
       l.codigo                                  AS local
FROM assets a
JOIN      asset_types t ON t.asset_type_id = a.asset_type_id
JOIN      locations   l ON l.location_id   = a.location_id
LEFT JOIN employees   c ON c.employee_id   = a.custodiante_id
ORDER BY a.patrimonio
LIMIT 25;

-- ---------------------------------------------------------------------------
-- 3) JOIN de 5 tabelas - visao 360 do incidente.
-- Note a diferenca entre JOIN (reporter obrigatorio) e LEFT JOIN
-- (responsavel e ativo sao opcionais pelo modelo).
-- ---------------------------------------------------------------------------
SELECT i.codigo,
       i.titulo,
       i.severidade,
       i.status,
       coalesce(a.patrimonio, '-')                AS ativo,
       coalesce(at.nome, '-')                     AS tipo_ativo,
       r.nome || ' ' || r.sobrenome               AS reportado_por,
       coalesce(t.nome || ' ' || t.sobrenome, '(nao atribuido)') AS responsavel,
       dr.nome                                    AS depto_reporter
FROM incidents i
JOIN      employees   r  ON r.employee_id   = i.reportado_por
JOIN      departments dr ON dr.department_id = r.department_id
LEFT JOIN employees   t  ON t.employee_id   = i.atribuido_para
LEFT JOIN assets      a  ON a.asset_id      = i.asset_id
LEFT JOIN asset_types at ON at.asset_type_id = a.asset_type_id
ORDER BY i.aberto_em DESC
LIMIT 20;

-- ---------------------------------------------------------------------------
-- 4) SELF JOIN - colaborador e seu gestor na mesma tabela.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador,
       e.cargo,
       coalesce(g.nome || ' ' || g.sobrenome, '(sem gestor)') AS gestor,
       g.cargo                        AS cargo_gestor
FROM employees e
LEFT JOIN employees g ON g.employee_id = e.gestor_id
WHERE e.ativo
ORDER BY gestor NULLS FIRST, colaborador;

-- ---------------------------------------------------------------------------
-- 5) ANTI JOIN - o que NAO tem correspondencia.
-- Padrao LEFT JOIN ... WHERE chave IS NULL.
-- Pergunta: quais colaboradores ativos nao possuem nenhum ativo sob custodia?
-- ---------------------------------------------------------------------------
SELECT e.matricula,
       e.nome || ' ' || e.sobrenome AS colaborador,
       d.nome                        AS departamento
FROM employees e
JOIN departments d ON d.department_id = e.department_id
LEFT JOIN assets a ON a.custodiante_id = e.employee_id
WHERE e.ativo
  AND a.asset_id IS NULL
ORDER BY d.nome, e.sobrenome;

-- Mesma pergunta com NOT EXISTS: mais legivel e geralmente com o mesmo plano.
SELECT e.matricula, e.nome || ' ' || e.sobrenome AS colaborador
FROM employees e
WHERE e.ativo
  AND NOT EXISTS (SELECT 1 FROM assets a WHERE a.custodiante_id = e.employee_id)
ORDER BY 1;

-- ---------------------------------------------------------------------------
-- 6) SEMI JOIN - existe ao menos uma correspondencia (sem duplicar linhas).
-- Ativos que ja tiveram pelo menos um incidente critico ou alto.
-- ---------------------------------------------------------------------------
SELECT a.patrimonio, a.fabricante, a.modelo, a.criticidade
FROM assets a
WHERE EXISTS (
    SELECT 1
    FROM incidents i
    WHERE i.asset_id = a.asset_id
      AND i.severidade <= 2
)
ORDER BY a.criticidade DESC, a.patrimonio;

-- ---------------------------------------------------------------------------
-- 7) FULL OUTER JOIN - reconciliacao entre dois conjuntos.
-- Compara ativos por local com colaboradores por local; mostra sites com
-- pessoas e sem ativos (e vice-versa).
-- ---------------------------------------------------------------------------
WITH pessoas AS (
    SELECT location_id, count(*) AS qtd_pessoas
    FROM employees WHERE ativo GROUP BY location_id
),
ativos AS (
    SELECT location_id, count(*) AS qtd_ativos
    FROM assets WHERE status <> 'descartado' GROUP BY location_id
)
SELECT l.codigo,
       l.cidade,
       coalesce(p.qtd_pessoas, 0) AS pessoas,
       coalesce(a.qtd_ativos, 0)  AS ativos
FROM pessoas p
FULL OUTER JOIN ativos a ON a.location_id = p.location_id
JOIN locations l ON l.location_id = coalesce(p.location_id, a.location_id)
ORDER BY l.codigo;

-- ---------------------------------------------------------------------------
-- 8) CROSS JOIN - produto cartesiano controlado.
-- Gera a matriz completa (departamento x severidade) para que o relatorio
-- mostre zeros em vez de omitir combinacoes sem incidentes.
-- ---------------------------------------------------------------------------
SELECT d.nome                     AS departamento,
       s.severidade,
       count(i.incident_id)       AS incidentes
FROM departments d
CROSS JOIN (VALUES (1), (2), (3), (4)) AS s(severidade)
LEFT JOIN employees e ON e.department_id = d.department_id
LEFT JOIN incidents i ON i.reportado_por = e.employee_id
                     AND i.severidade    = s.severidade
GROUP BY d.nome, s.severidade
ORDER BY d.nome, s.severidade;

-- ---------------------------------------------------------------------------
-- 9) LATERAL JOIN - "para cada linha da esquerda, rode esta subconsulta".
-- Ultimo incidente de cada ativo (top-1 por grupo).
-- ---------------------------------------------------------------------------
SELECT a.patrimonio,
       a.modelo,
       ult.codigo      AS ultimo_incidente,
       ult.aberto_em,
       ult.status
FROM assets a
LEFT JOIN LATERAL (
    SELECT i.codigo, i.aberto_em, i.status
    FROM incidents i
    WHERE i.asset_id = a.asset_id
    ORDER BY i.aberto_em DESC
    LIMIT 1
) AS ult ON true
WHERE a.status <> 'descartado'
ORDER BY ult.aberto_em DESC NULLS LAST
LIMIT 20;

-- ---------------------------------------------------------------------------
-- 10) JOIN com tabela de auditoria - rastreabilidade ponta a ponta.
-- ---------------------------------------------------------------------------
SELECT al.ocorrido_em,
       al.tabela,
       al.operacao,
       al.registro_id,
       i.codigo AS incidente,
       al.dados_novos ->> 'status' AS status_gravado
FROM audit_log al
LEFT JOIN incidents i ON al.tabela = 'incidents'
                      AND i.incident_id = al.registro_id::int
ORDER BY al.ocorrido_em DESC
LIMIT 15;
