# IT Operations SQL Lab

## Problema

Este projeto é um laboratório de banco de dados PostgreSQL para gerenciar operações de TI, focando em um sistema de gerenciamento de ativos de TI (ITAM) simplificado. Ele demonstra conceitos de banco de dados relacionais, incluindo normalização, relacionamentos, consultas complexas e segurança.

## Recursos

- Gerenciamento de funcionários, departamentos e locais
- Rastreamento de ativos de TI
- Registro de incidentes e mudanças
- Log de auditoria
- Funções e gatilhos para operações de TI
- Consultas de desempenho otimizadas
- Controle de acesso baseado em função

## Arquitetura

Fluxo: scripts idempotentes aplicados em ordem (`schema` -> `data` -> `queries`/`tests`), tudo dentro do schema `it_ops` em um PostgreSQL 16 rodando em container.

```mermaid
flowchart LR
    A[schema/01_schema.sql] --> B[schema/02_indexes.sql]
    B --> C[schema/03_views.sql]
    C --> D[schema/04_functions.sql]
    D --> E[schema/05_roles.sql]
    E --> F[data/01_seed.sql]
    F --> G[queries/*.sql]
    F --> H[tests/test_schema.sql + validate.py]
```

Diagrama entidade-relacionamento completo em [`docs/ER.md`](docs/ER.md).

## Tecnologias

- PostgreSQL 16
- Docker
- Python (para testes)

## Instalação

1. Certifique-se de ter o Docker instalado
2. Clone este repositório
3. Execute `docker-compose up -d`

## Uso

1. Conecte-se ao banco de dados usando `psql -h localhost -p 5432 -U postgres -d it_operations`
2. Execute os scripts na pasta `schema` para criar o esquema
3. Carregue os dados de amostra com `psql -h localhost -p 5432 -U postgres -d it_operations -f data/01_seed.sql`

## Banco de Dados

- Tabelas normalizadas (3NF)
- Chaves primárias e estrangeiras
- Restrições e índices
- Visões e funções
- Gatilhos para auditoria

## Segurança

- Funções de usuário com privilégios limitados
- Log de auditoria para todas as operações sensíveis
- Controle de acesso baseado em função

## Testes

- Testes de esquema e dados de amostra
- Testes de consultas e desempenho

## Capturas de Tela

[Placeholder para capturas de tela]

## Estrutura

```
it-operations-sql-lab/
├── schema/     # DDL: tabelas, indices, views, funcoes/triggers, roles
├── data/       # Dados sinteticos de carga (seed)
├── queries/    # Consultas de negocio: joins, agregacoes, CTEs, window functions, subqueries, EXPLAIN
├── admin/      # Backup, restore e permissoes (documentacao operacional)
├── scripts/    # load.sh / load.ps1 (orquestram docker compose + psql) e reset.sql
├── tests/      # test_schema.sql (asserts em SQL puro) e validate.py (validador Python)
├── docs/       # ARCHITECTURE.md, ER.md, INTERVIEW_GUIDE.md, LEARNING_GUIDE.md
├── docker-compose.yml
├── LICENSE
└── README.md
```

## Roadmap

- Adicionar mais funcionalidades de ITAM
- Implementar um painel de controle
- Adicionar mais testes e validações

## Lições Aprendidas

- Importância da normalização de banco de dados
- Benefícios de usar índices apropriados
- Importância de testes de desempenho
- Segurança de banco de dados

## Autor

Lucas Mesquita

## Contribuições

Por favor, leia o arquivo CONTRIBUTING.md para detalhes sobre como contribuir para este projeto.

## Últimas atualizações

<!-- UPDATES:START -->
- `2026-11-28` — fix: script de atualização do README e branches do workflow
- `2026-11-28` — docs: README completo e atualização automática das últimas mudanças
- `2026-10-02` — Sobe o Postgres pelo Docker Compose antes dos testes SQL.
- `2026-09-18` — Primeiro commit: laboratorio de SQL avancado para operacoes de TI
<!-- UPDATES:END -->

_Esta lista é atualizada automaticamente a cada push na branch principal._
