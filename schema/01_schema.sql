-- ============================================================================
-- 01_schema.sql  |  IT Operations SQL Lab
-- Objetivo: criar o schema "it_ops" (CMDB-lite) em 3FN, com PK, FK,
--           constraints CHECK, UNIQUE e comentarios de dominio.
-- Compativel com PostgreSQL 16.
-- ============================================================================
-- Ordem de execucao recomendada:
--   schema/01_schema.sql -> schema/02_indexes.sql -> schema/03_views.sql
--   -> schema/04_functions.sql -> schema/05_roles.sql -> data/01_seed.sql
-- ============================================================================

-- Executa tudo dentro de uma transacao: ou o schema inteiro e criado,
-- ou nada e aplicado (atomicidade do DDL no PostgreSQL).
BEGIN;

DROP SCHEMA IF EXISTS it_ops CASCADE;
CREATE SCHEMA it_ops;

-- Define o caminho de busca para nao precisar prefixar todos os objetos.
SET search_path TO it_ops, public;

COMMENT ON SCHEMA it_ops IS
  'CMDB-lite de operacoes de TI: pessoas, locais, ativos, incidentes, mudancas e auditoria.';

-- ---------------------------------------------------------------------------
-- 1) LOCATIONS  (Locais / sites)
-- 3FN: atributos dependem apenas da PK; cidade/UF nao definem o site.
-- ---------------------------------------------------------------------------
CREATE TABLE locations (
    location_id   integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    codigo        text        NOT NULL,
    nome          text        NOT NULL,
    cidade        text        NOT NULL,
    uf            char(2)     NOT NULL,
    pais          text        NOT NULL DEFAULT 'Brasil',
    tipo          text        NOT NULL DEFAULT 'escritorio',
    ativo         boolean     NOT NULL DEFAULT true,
    criado_em     timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_locations_codigo UNIQUE (codigo),
    CONSTRAINT ck_locations_codigo_formato CHECK (codigo ~ '^[A-Z]{3}-[0-9]{2}$'),
    CONSTRAINT ck_locations_uf CHECK (uf ~ '^[A-Z]{2}$'),
    CONSTRAINT ck_locations_tipo CHECK (tipo IN ('escritorio', 'datacenter', 'filial', 'home_office'))
);

COMMENT ON TABLE  locations            IS 'Locais fisicos onde ficam pessoas e ativos.';
COMMENT ON COLUMN locations.codigo     IS 'Codigo de negocio no formato AAA-99 (ex.: SPO-01).';
COMMENT ON COLUMN locations.tipo       IS 'Classificacao do site; restringida por CHECK.';

-- ---------------------------------------------------------------------------
-- 2) DEPARTMENTS  (Departamentos)
-- ---------------------------------------------------------------------------
CREATE TABLE departments (
    department_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    codigo        text        NOT NULL,
    nome          text        NOT NULL,
    centro_custo  text        NOT NULL,
    location_id   integer     NOT NULL,
    orcamento_mensal numeric(12,2) NOT NULL DEFAULT 0,
    ativo         boolean     NOT NULL DEFAULT true,
    criado_em     timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_departments_codigo UNIQUE (codigo),
    CONSTRAINT uq_departments_nome   UNIQUE (nome),
    CONSTRAINT ck_departments_orcamento CHECK (orcamento_mensal >= 0),
    -- RESTRICT: nao permitimos apagar um local que ainda possui departamentos.
    CONSTRAINT fk_departments_location FOREIGN KEY (location_id)
        REFERENCES locations (location_id) ON UPDATE CASCADE ON DELETE RESTRICT
);

COMMENT ON TABLE  departments              IS 'Departamentos da empresa, ancorados em um local principal.';
COMMENT ON COLUMN departments.centro_custo IS 'Centro de custo contabil usado em relatorios financeiros.';

-- ---------------------------------------------------------------------------
-- 3) EMPLOYEES  (Colaboradores)
-- Auto-relacionamento gestor_id -> hierarquia (usado em CTE recursiva).
-- ---------------------------------------------------------------------------
CREATE TABLE employees (
    employee_id    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    matricula      text        NOT NULL,
    nome           text        NOT NULL,
    sobrenome      text        NOT NULL,
    email          text        NOT NULL,
    cargo          text        NOT NULL,
    department_id  integer     NOT NULL,
    location_id    integer     NOT NULL,
    gestor_id      integer,
    data_admissao  date        NOT NULL,
    data_desligamento date,
    salario        numeric(10,2) NOT NULL,
    ativo          boolean     NOT NULL DEFAULT true,
    criado_em      timestamptz NOT NULL DEFAULT now(),
    atualizado_em  timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_employees_matricula UNIQUE (matricula),
    CONSTRAINT uq_employees_email     UNIQUE (email),
    CONSTRAINT ck_employees_email_formato CHECK (email ~* '^[a-z0-9._+-]+@[a-z0-9.-]+\.[a-z]{2,}$'),
    CONSTRAINT ck_employees_salario   CHECK (salario > 0),
    CONSTRAINT ck_employees_admissao  CHECK (data_admissao >= DATE '2000-01-01'),
    -- Coerencia temporal: desligamento nunca antes da admissao.
    CONSTRAINT ck_employees_desligamento CHECK (
        data_desligamento IS NULL OR data_desligamento >= data_admissao
    ),
    -- Um colaborador nao pode ser gestor de si mesmo.
    CONSTRAINT ck_employees_gestor_diferente CHECK (gestor_id IS NULL OR gestor_id <> employee_id),
    CONSTRAINT fk_employees_department FOREIGN KEY (department_id)
        REFERENCES departments (department_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_employees_location FOREIGN KEY (location_id)
        REFERENCES locations (location_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_employees_gestor FOREIGN KEY (gestor_id)
        REFERENCES employees (employee_id) ON UPDATE CASCADE ON DELETE SET NULL
);

COMMENT ON TABLE  employees           IS 'Colaboradores; gestor_id cria a hierarquia organizacional.';
COMMENT ON COLUMN employees.gestor_id IS 'FK recursiva para employees.employee_id (NULL = topo da hierarquia).';

-- ---------------------------------------------------------------------------
-- 4) ASSET_TYPES  (Tipos de ativo)
-- Tabela de dominio: evita repetir texto livre em assets (3FN).
-- ---------------------------------------------------------------------------
CREATE TABLE asset_types (
    asset_type_id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    codigo        text NOT NULL,
    nome          text NOT NULL,
    categoria     text NOT NULL,
    vida_util_meses integer NOT NULL DEFAULT 48,

    CONSTRAINT uq_asset_types_codigo UNIQUE (codigo),
    CONSTRAINT ck_asset_types_categoria CHECK (categoria IN ('hardware', 'software', 'rede', 'servidor', 'perifericos')),
    CONSTRAINT ck_asset_types_vida_util CHECK (vida_util_meses BETWEEN 6 AND 240)
);

COMMENT ON TABLE asset_types IS 'Dominio de tipos de ativo (notebook, switch, servidor, licenca...).';

-- ---------------------------------------------------------------------------
-- 5) ASSETS  (Ativos / itens de configuracao)
-- ---------------------------------------------------------------------------
CREATE TABLE assets (
    asset_id        integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patrimonio      text        NOT NULL,
    asset_type_id   integer     NOT NULL,
    fabricante      text        NOT NULL,
    modelo          text        NOT NULL,
    numero_serie    text,
    status          text        NOT NULL DEFAULT 'em_uso',
    criticidade     text        NOT NULL DEFAULT 'media',
    location_id     integer     NOT NULL,
    department_id   integer,
    custodiante_id  integer,
    data_aquisicao  date        NOT NULL,
    valor_aquisicao numeric(12,2) NOT NULL,
    garantia_ate    date,
    criado_em       timestamptz NOT NULL DEFAULT now(),
    atualizado_em   timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_assets_patrimonio UNIQUE (patrimonio),
    CONSTRAINT uq_assets_numero_serie UNIQUE (numero_serie),
    CONSTRAINT ck_assets_patrimonio_formato CHECK (patrimonio ~ '^AT-[0-9]{5}$'),
    CONSTRAINT ck_assets_status CHECK (status IN ('em_uso', 'estoque', 'manutencao', 'descartado', 'extraviado')),
    CONSTRAINT ck_assets_criticidade CHECK (criticidade IN ('baixa', 'media', 'alta', 'critica')),
    CONSTRAINT ck_assets_valor CHECK (valor_aquisicao >= 0),
    CONSTRAINT ck_assets_garantia CHECK (garantia_ate IS NULL OR garantia_ate >= data_aquisicao),
    CONSTRAINT fk_assets_type FOREIGN KEY (asset_type_id)
        REFERENCES asset_types (asset_type_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_assets_location FOREIGN KEY (location_id)
        REFERENCES locations (location_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_assets_department FOREIGN KEY (department_id)
        REFERENCES departments (department_id) ON UPDATE CASCADE ON DELETE SET NULL,
    -- SET NULL: desligamento de colaborador nao deve apagar o ativo.
    CONSTRAINT fk_assets_custodiante FOREIGN KEY (custodiante_id)
        REFERENCES employees (employee_id) ON UPDATE CASCADE ON DELETE SET NULL
);

COMMENT ON TABLE  assets                IS 'Itens de configuracao (CIs) do CMDB.';
COMMENT ON COLUMN assets.custodiante_id IS 'Colaborador responsavel pelo ativo; NULL quando em estoque.';

-- ---------------------------------------------------------------------------
-- 6) INCIDENTS  (Incidentes)
-- ---------------------------------------------------------------------------
CREATE TABLE incidents (
    incident_id    integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    codigo         text        NOT NULL,
    titulo         text        NOT NULL,
    descricao      text,
    categoria      text        NOT NULL DEFAULT 'infraestrutura',
    severidade     smallint    NOT NULL,
    status         text        NOT NULL DEFAULT 'aberto',
    asset_id       integer,
    reportado_por  integer     NOT NULL,
    atribuido_para integer,
    aberto_em      timestamptz NOT NULL DEFAULT now(),
    reconhecido_em timestamptz,
    resolvido_em   timestamptz,
    fechado_em     timestamptz,
    causa_raiz     text,

    CONSTRAINT uq_incidents_codigo UNIQUE (codigo),
    CONSTRAINT ck_incidents_codigo_formato CHECK (codigo ~ '^INC-[0-9]{6}$'),
    -- Severidade 1 = critica, 4 = baixa (padrao ITIL simplificado).
    CONSTRAINT ck_incidents_severidade CHECK (severidade BETWEEN 1 AND 4),
    CONSTRAINT ck_incidents_status CHECK (status IN ('aberto', 'em_andamento', 'aguardando_terceiro', 'resolvido', 'fechado', 'cancelado')),
    CONSTRAINT ck_incidents_categoria CHECK (categoria IN ('infraestrutura', 'rede', 'aplicacao', 'seguranca', 'hardware', 'acesso')),
    CONSTRAINT ck_incidents_tempos CHECK (
        (reconhecido_em IS NULL OR reconhecido_em >= aberto_em)
        AND (resolvido_em IS NULL OR resolvido_em >= aberto_em)
        AND (fechado_em   IS NULL OR fechado_em   >= aberto_em)
    ),
    -- Regra de negocio: incidente resolvido/fechado precisa de data de resolucao.
    CONSTRAINT ck_incidents_resolucao_obrigatoria CHECK (
        status NOT IN ('resolvido', 'fechado') OR resolvido_em IS NOT NULL
    ),
    CONSTRAINT fk_incidents_asset FOREIGN KEY (asset_id)
        REFERENCES assets (asset_id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT fk_incidents_reporter FOREIGN KEY (reportado_por)
        REFERENCES employees (employee_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_incidents_assignee FOREIGN KEY (atribuido_para)
        REFERENCES employees (employee_id) ON UPDATE CASCADE ON DELETE SET NULL
);

COMMENT ON TABLE  incidents            IS 'Registros de incidentes de TI (ITIL simplificado).';
COMMENT ON COLUMN incidents.severidade IS '1=critica, 2=alta, 3=media, 4=baixa.';

-- ---------------------------------------------------------------------------
-- 7) CHANGES  (Mudancas)
-- ---------------------------------------------------------------------------
CREATE TABLE changes (
    change_id      integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    codigo         text        NOT NULL,
    titulo         text        NOT NULL,
    descricao      text,
    tipo           text        NOT NULL DEFAULT 'normal',
    risco          text        NOT NULL DEFAULT 'medio',
    status         text        NOT NULL DEFAULT 'rascunho',
    asset_id       integer,
    incident_id    integer,
    solicitante_id integer     NOT NULL,
    aprovador_id   integer,
    janela_inicio  timestamptz NOT NULL,
    janela_fim     timestamptz NOT NULL,
    executado_em   timestamptz,
    sucesso        boolean,
    criado_em      timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT uq_changes_codigo UNIQUE (codigo),
    CONSTRAINT ck_changes_codigo_formato CHECK (codigo ~ '^CHG-[0-9]{6}$'),
    CONSTRAINT ck_changes_tipo CHECK (tipo IN ('padrao', 'normal', 'emergencial')),
    CONSTRAINT ck_changes_risco CHECK (risco IN ('baixo', 'medio', 'alto')),
    CONSTRAINT ck_changes_status CHECK (status IN ('rascunho', 'aprovacao', 'aprovada', 'agendada', 'executada', 'revertida', 'rejeitada')),
    CONSTRAINT ck_changes_janela CHECK (janela_fim > janela_inicio),
    -- Segregacao de funcoes: quem solicita nao pode aprovar a propria mudanca.
    CONSTRAINT ck_changes_segregacao CHECK (aprovador_id IS NULL OR aprovador_id <> solicitante_id),
    CONSTRAINT ck_changes_execucao CHECK (
        status <> 'executada' OR (executado_em IS NOT NULL AND sucesso IS NOT NULL)
    ),
    CONSTRAINT fk_changes_asset FOREIGN KEY (asset_id)
        REFERENCES assets (asset_id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT fk_changes_incident FOREIGN KEY (incident_id)
        REFERENCES incidents (incident_id) ON UPDATE CASCADE ON DELETE SET NULL,
    CONSTRAINT fk_changes_solicitante FOREIGN KEY (solicitante_id)
        REFERENCES employees (employee_id) ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_changes_aprovador FOREIGN KEY (aprovador_id)
        REFERENCES employees (employee_id) ON UPDATE CASCADE ON DELETE SET NULL
);

COMMENT ON TABLE changes IS 'Requisicoes de mudanca (RFC) vinculadas a ativos e, opcionalmente, a incidentes.';

-- ---------------------------------------------------------------------------
-- 8) AUDIT_LOG  (Trilha de auditoria)
-- Preenchida exclusivamente por triggers (schema/04_functions.sql).
-- ---------------------------------------------------------------------------
CREATE TABLE audit_log (
    audit_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    tabela        text        NOT NULL,
    operacao      text        NOT NULL,
    registro_id   text,
    dados_antigos jsonb,
    dados_novos   jsonb,
    usuario_db    text        NOT NULL DEFAULT current_user,
    aplicacao     text        DEFAULT current_setting('application_name', true),
    ocorrido_em   timestamptz NOT NULL DEFAULT now(),

    CONSTRAINT ck_audit_operacao CHECK (operacao IN ('INSERT', 'UPDATE', 'DELETE')),
    -- INSERT precisa de dados_novos; DELETE precisa de dados_antigos.
    CONSTRAINT ck_audit_payload CHECK (
        (operacao = 'INSERT' AND dados_novos   IS NOT NULL) OR
        (operacao = 'DELETE' AND dados_antigos IS NOT NULL) OR
        (operacao = 'UPDATE' AND dados_novos IS NOT NULL AND dados_antigos IS NOT NULL)
    )
);

COMMENT ON TABLE audit_log IS 'Trilha imutavel de auditoria gravada por triggers AFTER.';

COMMIT;

-- Verificacao rapida do que foi criado.
-- \dt it_ops.*
