-- ============================================================================
-- 03_views.sql  |  IT Operations SQL Lab
-- Objetivo: expor visoes de negocio estaveis, para que analistas consultem
--           dados sem precisar conhecer o modelo fisico nem escrever joins.
-- Inclui: views simples, view com window function e MATERIALIZED VIEW.
-- ============================================================================

SET search_path TO it_ops, public;

-- ---------------------------------------------------------------------------
-- vw_employees_full: colaborador + departamento + local + gestor.
-- Evita repetir o mesmo join de 4 tabelas em dezenas de relatorios.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_employees_full AS
SELECT
    e.employee_id,
    e.matricula,
    e.nome || ' ' || e.sobrenome        AS nome_completo,
    e.email,
    e.cargo,
    d.nome                              AS departamento,
    d.centro_custo,
    l.codigo                            AS local_codigo,
    l.cidade,
    l.uf,
    g.nome || ' ' || g.sobrenome        AS gestor,
    e.data_admissao,
    -- Tempo de casa em anos completos (usa a data de desligamento se houver).
    EXTRACT(YEAR FROM age(coalesce(e.data_desligamento, CURRENT_DATE), e.data_admissao))::int
                                        AS anos_de_casa,
    e.salario,
    e.ativo
FROM employees e
JOIN departments d ON d.department_id = e.department_id
JOIN locations   l ON l.location_id   = e.location_id
LEFT JOIN employees g ON g.employee_id = e.gestor_id;

COMMENT ON VIEW vw_employees_full IS 'Colaboradores desnormalizados com departamento, local e gestor.';

-- ---------------------------------------------------------------------------
-- vw_assets_inventory: inventario legivel + situacao de garantia.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_assets_inventory AS
SELECT
    a.asset_id,
    a.patrimonio,
    t.nome                              AS tipo,
    t.categoria,
    a.fabricante,
    a.modelo,
    a.numero_serie,
    a.status,
    a.criticidade,
    l.codigo                            AS local_codigo,
    l.cidade,
    d.nome                              AS departamento,
    coalesce(c.nome || ' ' || c.sobrenome, '(sem custodiante)') AS custodiante,
    a.data_aquisicao,
    a.valor_aquisicao,
    a.garantia_ate,
    CASE
        WHEN a.garantia_ate IS NULL              THEN 'sem_garantia'
        WHEN a.garantia_ate < CURRENT_DATE       THEN 'vencida'
        WHEN a.garantia_ate < CURRENT_DATE + 90  THEN 'vence_em_90_dias'
        ELSE 'vigente'
    END                                 AS situacao_garantia,
    -- Depreciacao linear simples pela vida util do tipo de ativo.
    round(
        greatest(
            a.valor_aquisicao
            - (a.valor_aquisicao / t.vida_util_meses)
              * least(
                    t.vida_util_meses,
                    (EXTRACT(YEAR FROM age(CURRENT_DATE, a.data_aquisicao)) * 12
                     + EXTRACT(MONTH FROM age(CURRENT_DATE, a.data_aquisicao)))::int
                ),
            0
        ), 2)                           AS valor_residual
FROM assets a
JOIN asset_types t ON t.asset_type_id = a.asset_type_id
JOIN locations   l ON l.location_id   = a.location_id
LEFT JOIN departments d ON d.department_id = a.department_id
LEFT JOIN employees   c ON c.employee_id   = a.custodiante_id;

COMMENT ON VIEW vw_assets_inventory IS 'Inventario de ativos com garantia e valor residual calculados.';

-- ---------------------------------------------------------------------------
-- vw_incidents_sla: incidentes com SLA, MTTA e MTTR calculados.
-- Centraliza a regra de SLA por severidade em UM lugar.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_incidents_sla AS
SELECT
    i.incident_id,
    i.codigo,
    i.titulo,
    i.categoria,
    i.severidade,
    CASE i.severidade
        WHEN 1 THEN 'critica'
        WHEN 2 THEN 'alta'
        WHEN 3 THEN 'media'
        ELSE        'baixa'
    END                                  AS severidade_label,
    i.status,
    a.patrimonio                         AS ativo,
    r.nome || ' ' || r.sobrenome         AS reportado_por,
    t.nome || ' ' || t.sobrenome         AS atribuido_para,
    i.aberto_em,
    i.resolvido_em,
    -- MTTA: tempo ate o reconhecimento (em minutos).
    round(EXTRACT(EPOCH FROM (i.reconhecido_em - i.aberto_em)) / 60.0, 1) AS mtta_minutos,
    -- MTTR: tempo ate a resolucao (em horas).
    round(EXTRACT(EPOCH FROM (i.resolvido_em  - i.aberto_em)) / 3600.0, 2) AS mttr_horas,
    -- SLA contratual por severidade (horas).
    CASE i.severidade WHEN 1 THEN 4 WHEN 2 THEN 8 WHEN 3 THEN 24 ELSE 72 END AS sla_horas,
    CASE
        WHEN i.resolvido_em IS NULL THEN
            CASE WHEN now() - i.aberto_em >
                      (CASE i.severidade WHEN 1 THEN 4 WHEN 2 THEN 8 WHEN 3 THEN 24 ELSE 72 END || ' hours')::interval
                 THEN 'violado_em_aberto' ELSE 'dentro_do_prazo' END
        WHEN i.resolvido_em - i.aberto_em >
             (CASE i.severidade WHEN 1 THEN 4 WHEN 2 THEN 8 WHEN 3 THEN 24 ELSE 72 END || ' hours')::interval
             THEN 'violado'
        ELSE 'cumprido'
    END                                  AS status_sla
FROM incidents i
LEFT JOIN assets    a ON a.asset_id    = i.asset_id
JOIN      employees r ON r.employee_id = i.reportado_por
LEFT JOIN employees t ON t.employee_id = i.atribuido_para;

COMMENT ON VIEW vw_incidents_sla IS 'Incidentes com MTTA, MTTR e apuracao de SLA por severidade.';

-- ---------------------------------------------------------------------------
-- vw_open_incidents_queue: fila priorizada usando WINDOW FUNCTION.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_open_incidents_queue AS
SELECT
    codigo,
    titulo,
    severidade_label,
    atribuido_para,
    aberto_em,
    round(EXTRACT(EPOCH FROM (now() - aberto_em)) / 3600.0, 1) AS horas_em_aberto,
    status_sla,
    -- Posicao na fila: severidade mais critica primeiro, depois mais antigo.
    ROW_NUMBER() OVER (ORDER BY severidade, aberto_em) AS prioridade_global,
    -- Posicao dentro da fila de cada analista.
    ROW_NUMBER() OVER (PARTITION BY atribuido_para ORDER BY severidade, aberto_em) AS prioridade_analista
FROM vw_incidents_sla
WHERE status IN ('aberto', 'em_andamento', 'aguardando_terceiro');

COMMENT ON VIEW vw_open_incidents_queue IS 'Fila de atendimento priorizada por severidade e antiguidade.';

-- ---------------------------------------------------------------------------
-- vw_department_dashboard: KPIs por departamento.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_department_dashboard AS
SELECT
    d.department_id,
    d.nome                                   AS departamento,
    d.centro_custo,
    l.codigo                                 AS local_codigo,
    count(DISTINCT e.employee_id) FILTER (WHERE e.ativo) AS colaboradores_ativos,
    round(avg(e.salario) FILTER (WHERE e.ativo), 2)      AS salario_medio,
    count(DISTINCT a.asset_id)               AS ativos_vinculados,
    coalesce(sum(a.valor_aquisicao), 0)      AS valor_total_ativos,
    count(DISTINCT i.incident_id)            AS incidentes_reportados,
    count(DISTINCT i.incident_id) FILTER (
        WHERE i.status IN ('aberto', 'em_andamento', 'aguardando_terceiro')
    )                                        AS incidentes_abertos
FROM departments d
JOIN      locations l ON l.location_id   = d.location_id
LEFT JOIN employees e ON e.department_id = d.department_id
LEFT JOIN assets    a ON a.department_id = d.department_id
LEFT JOIN incidents i ON i.reportado_por = e.employee_id
GROUP BY d.department_id, d.nome, d.centro_custo, l.codigo;

COMMENT ON VIEW vw_department_dashboard IS 'KPIs consolidados por departamento (pessoas, ativos e incidentes).';

-- ---------------------------------------------------------------------------
-- mv_monthly_incident_stats: MATERIALIZED VIEW.
-- PORQUE materializar: a agregacao historica muda pouco e e consultada muito
-- (dashboards). O custo e precisar de REFRESH apos cargas.
-- ---------------------------------------------------------------------------
DROP MATERIALIZED VIEW IF EXISTS mv_monthly_incident_stats;
CREATE MATERIALIZED VIEW mv_monthly_incident_stats AS
SELECT
    date_trunc('month', i.aberto_em)::date       AS mes,
    i.categoria,
    i.severidade,
    count(*)                                     AS total,
    count(*) FILTER (WHERE i.resolvido_em IS NOT NULL) AS resolvidos,
    round(avg(EXTRACT(EPOCH FROM (i.resolvido_em - i.aberto_em)) / 3600.0)::numeric, 2) AS mttr_horas_medio,
    -- Percentil 95 do MTTR: mostra a cauda ruim, nao so a media.
    round(percentile_cont(0.95) WITHIN GROUP (
        ORDER BY EXTRACT(EPOCH FROM (i.resolvido_em - i.aberto_em)) / 3600.0
    )::numeric, 2)                               AS mttr_p95_horas
FROM incidents i
GROUP BY 1, 2, 3;

-- UNIQUE index e obrigatorio para permitir REFRESH ... CONCURRENTLY
-- (refresh sem bloquear leituras).
CREATE UNIQUE INDEX ux_mv_monthly_incident_stats
    ON mv_monthly_incident_stats (mes, categoria, severidade);

COMMENT ON MATERIALIZED VIEW mv_monthly_incident_stats IS
    'Estatisticas mensais de incidentes. Atualizar com: REFRESH MATERIALIZED VIEW CONCURRENTLY it_ops.mv_monthly_incident_stats;';
