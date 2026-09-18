-- ============================================================================
-- 05_subqueries.sql  |  IT Operations SQL Lab
-- Tema: subconsultas escalares, de lista (IN/ANY/ALL), correlacionadas,
--       EXISTS/NOT EXISTS, subquery em FROM (derived table), em SELECT,
--       e o uso de subconsultas em UPDATE/DELETE.
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- 1) Subconsulta ESCALAR no WHERE - retorna exatamente um valor.
-- Colaboradores com salario acima da media geral.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador,
       e.cargo,
       e.salario,
       (SELECT round(avg(salario), 2) FROM employees WHERE ativo) AS media_geral
FROM employees e
WHERE e.ativo
  AND e.salario > (SELECT avg(salario) FROM employees WHERE ativo)
ORDER BY e.salario DESC;

-- ---------------------------------------------------------------------------
-- 2) Subconsulta escalar no SELECT - uma coluna calculada por linha.
-- Cuidado: e executada por linha; em tabelas grandes prefira JOIN/LATERAL.
-- ---------------------------------------------------------------------------
SELECT a.patrimonio,
       a.modelo,
       (SELECT count(*) FROM incidents i WHERE i.asset_id = a.asset_id) AS incidentes,
       (SELECT count(*) FROM changes  c WHERE c.asset_id = a.asset_id)  AS mudancas,
       (SELECT max(i.aberto_em) FROM incidents i WHERE i.asset_id = a.asset_id) AS ultimo_incidente
FROM assets a
WHERE a.status = 'em_uso'
ORDER BY incidentes DESC, a.patrimonio
LIMIT 20;

-- ---------------------------------------------------------------------------
-- 3) IN com subconsulta - conjunto de valores.
-- Ativos alocados em departamentos de tecnologia.
-- ---------------------------------------------------------------------------
SELECT a.patrimonio, a.modelo, a.status
FROM assets a
WHERE a.department_id IN (
    SELECT department_id
    FROM departments
    WHERE codigo IN ('INFRA', 'SEGUR', 'DESEN')
)
ORDER BY a.patrimonio;

-- ---------------------------------------------------------------------------
-- 4) NOT IN x NOT EXISTS - a pegadinha do NULL.
-- Se a subconsulta do NOT IN retornar algum NULL, o resultado e SEMPRE vazio.
-- NOT EXISTS nao sofre desse problema: prefira NOT EXISTS.
-- ---------------------------------------------------------------------------
-- Forma insegura (funciona aqui apenas porque filtramos IS NOT NULL):
SELECT count(*) AS ativos_sem_custodiante_not_in
FROM assets
WHERE asset_id NOT IN (
    SELECT asset_id FROM incidents WHERE asset_id IS NOT NULL
);

-- Forma recomendada:
SELECT count(*) AS ativos_sem_incidente_not_exists
FROM assets a
WHERE NOT EXISTS (
    SELECT 1 FROM incidents i WHERE i.asset_id = a.asset_id
);

-- ---------------------------------------------------------------------------
-- 5) ANY / ALL - comparacao com um conjunto.
-- ANY  = maior que ao menos um.
-- ALL  = maior que todos.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador, e.cargo, e.salario
FROM employees e
WHERE e.ativo
  AND e.salario > ALL (
      SELECT salario
      FROM employees
      WHERE ativo AND cargo ILIKE '%Junior%'
  )
ORDER BY e.salario
LIMIT 10;

SELECT a.patrimonio, a.valor_aquisicao
FROM assets a
WHERE a.valor_aquisicao > ANY (
    SELECT valor_aquisicao FROM assets WHERE status = 'estoque'
)
ORDER BY a.valor_aquisicao DESC
LIMIT 10;

-- ---------------------------------------------------------------------------
-- 6) Subconsulta CORRELACIONADA - depende da linha externa.
-- Colaboradores que ganham acima da media do PROPRIO departamento.
-- ---------------------------------------------------------------------------
SELECT e.nome || ' ' || e.sobrenome AS colaborador,
       d.nome                        AS departamento,
       e.salario,
       (SELECT round(avg(x.salario), 2)
          FROM employees x
         WHERE x.department_id = e.department_id AND x.ativo) AS media_do_depto
FROM employees e
JOIN departments d ON d.department_id = e.department_id
WHERE e.ativo
  AND e.salario > (
      SELECT avg(x.salario)
      FROM employees x
      WHERE x.department_id = e.department_id AND x.ativo
  )
ORDER BY d.nome, e.salario DESC;

-- ---------------------------------------------------------------------------
-- 7) EXISTS correlacionado - "existe pelo menos um".
-- Colaboradores que ja abriram incidente critico nos ultimos 60 dias.
-- ---------------------------------------------------------------------------
SELECT e.matricula, e.nome || ' ' || e.sobrenome AS colaborador, e.cargo
FROM employees e
WHERE EXISTS (
    SELECT 1
    FROM incidents i
    WHERE i.reportado_por = e.employee_id
      AND i.severidade = 1
      AND i.aberto_em > now() - interval '60 days'
)
ORDER BY e.sobrenome;

-- ---------------------------------------------------------------------------
-- 8) Subconsulta em FROM (derived table) - agrega e depois junta.
-- ---------------------------------------------------------------------------
SELECT d.nome                     AS departamento,
       stats.incidentes,
       stats.criticos,
       round(stats.mttr_h, 2)     AS mttr_horas
FROM departments d
JOIN (
    SELECT e.department_id,
           count(*)                                        AS incidentes,
           count(*) FILTER (WHERE i.severidade = 1)        AS criticos,
           avg(EXTRACT(EPOCH FROM (i.resolvido_em - i.aberto_em)) / 3600.0) AS mttr_h
    FROM incidents i
    JOIN employees e ON e.employee_id = i.reportado_por
    GROUP BY e.department_id
) AS stats ON stats.department_id = d.department_id
ORDER BY stats.incidentes DESC;

-- ---------------------------------------------------------------------------
-- 9) Subconsulta com ROW comparison - compara varias colunas de uma vez.
-- ---------------------------------------------------------------------------
SELECT i.codigo, i.titulo, i.severidade, i.aberto_em
FROM incidents i
WHERE (i.severidade, i.aberto_em) IN (
    SELECT severidade, max(aberto_em)
    FROM incidents
    GROUP BY severidade
)
ORDER BY i.severidade;

-- ---------------------------------------------------------------------------
-- 10) Subconsulta aninhada em dois niveis.
-- Ativos custodiados por quem pertence ao departamento com maior folha.
-- ---------------------------------------------------------------------------
SELECT a.patrimonio, a.modelo,
       c.nome || ' ' || c.sobrenome AS custodiante
FROM assets a
JOIN employees c ON c.employee_id = a.custodiante_id
WHERE c.department_id = (
    SELECT department_id
    FROM employees
    WHERE ativo
    GROUP BY department_id
    ORDER BY sum(salario) DESC
    LIMIT 1
)
ORDER BY a.patrimonio;

-- ---------------------------------------------------------------------------
-- 11) Subconsulta com UPDATE dentro de transacao (com ROLLBACK didatico).
-- Marca como "manutencao" ativos com 3 ou mais incidentes de alta severidade.
-- ---------------------------------------------------------------------------
BEGIN;

UPDATE assets a
   SET status = 'manutencao'
 WHERE a.status = 'em_uso'
   AND a.asset_id IN (
       SELECT i.asset_id
       FROM incidents i
       WHERE i.severidade <= 2 AND i.asset_id IS NOT NULL
       GROUP BY i.asset_id
       HAVING count(*) >= 3
   );

SELECT patrimonio, modelo, status
FROM assets
WHERE status = 'manutencao'
ORDER BY patrimonio;

ROLLBACK;  -- desfaz: este arquivo e apenas demonstrativo.

-- ---------------------------------------------------------------------------
-- 12) Subconsulta na trilha de auditoria - quem alterou incidentes criticos.
-- Usa operadores JSONB sobre o payload gravado pela trigger.
-- ---------------------------------------------------------------------------
SELECT al.ocorrido_em,
       al.operacao,
       al.dados_novos ->> 'codigo'     AS incidente,
       al.dados_antigos ->> 'status'   AS status_anterior,
       al.dados_novos   ->> 'status'   AS status_novo,
       al.usuario_db
FROM audit_log al
WHERE al.tabela = 'incidents'
  AND al.registro_id::int IN (
      SELECT incident_id FROM incidents WHERE severidade = 1
  )
ORDER BY al.ocorrido_em DESC
LIMIT 20;
