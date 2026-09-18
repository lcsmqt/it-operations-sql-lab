# Guia de Entrevista — IT Operations SQL Lab

## 1. O que o projeto faz

Modela um mini-CMDB/ITSM (funcionários, departamentos, locais, ativos, incidentes e mudanças) em PostgreSQL 16 e demonstra, com dados sintéticos, um conjunto de consultas de negócio (joins, agregações, CTEs, window functions, subqueries) além de índices, views, funções, triggers de auditoria e papéis de acesso.

## 2. Por que foi criado

Para provar SQL de verdade — modelagem, normalização e consultas avançadas — sem escondê-lo detrás de um ORM. É o complemento natural do `helpdesk-ticket-api`: mesmo domínio de TI, mas olhando o banco diretamente.

## 3. Arquitetura

Scripts SQL puros, aplicados em ordem e idempotentes: `schema/` (DDL: tabelas → índices → views → funções/triggers → roles) → `data/01_seed.sql` (carga sintética) → `queries/` (consultas de negócio numeradas por tópico) → `tests/` (suíte SQL + validador Python). Tudo roda em um único container PostgreSQL (`docker-compose.yml`), orquestrado por `scripts/load.sh`/`load.ps1`.

## 4. Tecnologias principais

PostgreSQL 16, Docker Compose, psql, Python (apenas para o validador `tests/validate.py`, sem depender de banco para a checagem offline).

## 5. Decisões técnicas

- Schema dedicado `it_ops` (não `public`) para poder aplicar `GRANT`/`REVOKE` de forma explícita.
- Roles `analyst` (somente leitura) e `dba` (leitura/escrita) em vez de usar o superusuário `postgres` nas consultas do dia a dia.
- Auditoria por trigger `AFTER` em vez de log de aplicação — garante que nenhuma escrita direta no banco escapa do rastro.
- Scripts numerados (`01_`, `02_`...) para que a ordem de aplicação seja óbvia e o diff de cada mudança fique pequeno.

## 6. Banco de dados

Oito tabelas normalizadas em 3FN: `locations`, `departments`, `employees` (auto-relacionamento via `manager_id`), `asset_types`, `assets`, `incidents`, `incident_severities` e `changes`, mais `audit_log` alimentada por triggers. Diagrama ER completo em [`docs/ER.md`](../docs/ER.md); explicação tabela a tabela em [`docs/ARCHITECTURE.md`](../docs/ARCHITECTURE.md).

## 7. Segurança

Sem segredos versionados (usuário/senha do laboratório são valores de desenvolvimento documentados no README, nunca usados em produção). Controle de acesso por role (`analyst`/`dba`), trilha de auditoria imutável e nenhuma conexão de fora do host — o Postgres só é exposto em `localhost` pelo Docker Compose.

## 8. Problema mais difícil

Escrever consultas de `EXPLAIN ANALYZE` (`queries/06_performance.sql`) que realmente demonstrassem a diferença entre um índice usado e um `Seq Scan`, sem depender de um volume de dados artificialmente grande.

## 9. Como foi resolvido

O seed (`data/01_seed.sql`) gera dados suficientes para o planner preferir índices em algumas consultas e não em outras, e cada consulta de performance vem comentada explicando o plano esperado, para que a diferença seja visível mesmo com poucos milhares de linhas.

## 10–11. 20 perguntas e respostas sugeridas

### 1. Por que um schema separado (`it_ops`) em vez de `public`?

Isola o domínio do laboratório, evita colisão de nomes com extensões instaladas em `public` e deixa explícito o `search_path` usado nos scripts e nas roles.

### 2. Como o auto-relacionamento em `employees` funciona?

`manager_id` é uma FK para `employees.id` que aceita `NULL` (para quem está no topo da hierarquia). Uma CTE recursiva percorre a árvore quando necessário.

### 3. Por que `incident_severities` é uma tabela e não um `ENUM`?

Permite adicionar/editar severidades (e seus SLAs) sem migração de schema, e guarda metadados (prazo de SLA, cor) que um `ENUM` não guardaria.

### 4. O que a trigger de auditoria grava?

Tabela, operação (`INSERT`/`UPDATE`/`DELETE`), usuário do banco, timestamp e o `JSONB` da linha antes/depois — o suficiente para reconstruir "quem mudou o quê".

### 5. Qual a diferença entre a role `analyst` e a `dba`?

`analyst` tem apenas `SELECT` nas views e tabelas do schema `it_ops`; `dba` tem `SELECT/INSERT/UPDATE/DELETE` e pode rodar as funções administrativas. Nenhuma delas é superusuário.

### 6. Por que views como `vw_open_incidents_queue` existem?

Encapsulam um join + filtro comuns (incidentes abertos com severidade e responsável) para que o time de suporte não precise reescrever a mesma consulta em todo relatório.

### 7. Como uma window function é usada no projeto?

Por exemplo, para ranquear incidentes por tempo de resolução dentro de cada departamento (`RANK() OVER (PARTITION BY department_id ORDER BY resolution_time)`), algo que uma agregação simples não expressaria.

### 8. Quando você usaria uma CTE em vez de uma subquery?

Quando o mesmo resultado intermediário é referenciado mais de uma vez na consulta, ou quando a legibilidade importa mais que a micro-otimização — o planner do Postgres moderno já pode fazer inline de CTEs não recursivas.

### 9. O que `EXPLAIN ANALYZE` mostra que `EXPLAIN` não mostra?

`EXPLAIN` mostra o plano estimado; `EXPLAIN ANALYZE` executa a consulta de fato e mostra tempo real e linhas reais processadas em cada nó — essencial para achar estimativas erradas do planner.

### 10. Por que criar índices em `assets.employee_id` e `incidents.asset_id`?

São as colunas de FK mais usadas em joins e filtros do dia a dia (ativo de um funcionário, incidentes de um ativo); sem índice, cada consulta faria `Seq Scan` nessas tabelas.

### 11. O projeto usa transações explícitas?

Sim, nas funções que fazem mais de uma escrita relacionada (por exemplo, abrir uma mudança e atualizar o status do incidente vinculado) — tudo ou nada, com `ROLLBACK` em caso de erro.

### 12. O que aconteceria sem a restrição `NOT NULL`/`CHECK` nas colunas críticas?

Dados inconsistentes (incidente sem severidade, ativo sem tipo) só seriam percebidos na aplicação, ou nunca — as constraints movem essa garantia para a camada mais baixa e confiável.

### 13. Como o `docker-compose.yml` garante que o Postgres está pronto antes de rodar os scripts?

Via `healthcheck` com `pg_isready`, que o `scripts/load.sh` também espera explicitamente em um loop antes de aplicar `schema/`.

### 14. Por que existe um `scripts/reset.sql`?

Para recriar o schema do zero (`DROP SCHEMA ... CASCADE` seguido da reaplicação) durante o desenvolvimento, sem precisar destruir o container/volume inteiro.

### 15. O validador Python (`tests/validate.py`) substitui os testes SQL?

Não — `test_schema.sql` valida dados e regras dentro do próprio Postgres (via `psql`); `validate.py` valida a estrutura do repositório e a sintaxe básica dos arquivos, inclusive em modo `--offline-only`, sem precisar de um banco no ar.

### 16. Por que backup/restore ficam documentados e não automatizados?

Porque `pg_dump`/`pg_restore` de produção envolve decisões (retenção, criptografia, destino) que dependem do ambiente real; o projeto documenta o procedimento correto (`admin/backup.md`, `admin/restore.md`) em vez de fingir uma automação genérica.

### 17. Como você adicionaria paginação a uma consulta de `incidents`?

`ORDER BY` determinístico (por exemplo `id`) combinado com `LIMIT`/`OFFSET`, ou keyset pagination (`WHERE id > :cursor ORDER BY id LIMIT :n`) para volumes grandes, evitando o custo de `OFFSET` alto.

### 18. Qual a diferença entre `INNER JOIN` e `LEFT JOIN` num caso do projeto?

`INNER JOIN` entre `incidents` e `assets` só traz incidentes com ativo vinculado; `LEFT JOIN` traz todos os incidentes, com `NULL` nas colunas do ativo quando não houver vínculo — usado, por exemplo, em `vw_open_incidents_queue`.

### 19. O que você mudaria para suportar múltiplos tenants (multi-empresa)?

Adicionar `tenant_id` nas tabelas principais, incluí-lo em todos os índices e chaves compostas, e usar Row-Level Security do Postgres para isolar dados por tenant no nível do banco.

### 20. Como você testaria uma migração de schema em produção?

Rodando-a primeiro contra uma cópia/snapshot do banco, com o script de rollback pronto, em uma transação quando o DDL permitir, e validando com `tests/test_schema.sql` antes de liberar para o banco real.

## 12. Alterações de live-coding que um entrevistador pode pedir

- Adicionar uma nova view `vw_incidents_sla_breach` (incidentes que passaram do prazo de SLA da severidade).
- Escrever uma window function que calcule a média móvel de incidentes abertos por semana.
- Adicionar uma constraint `CHECK` garantindo que `changes.scheduled_at` seja sempre futuro no momento da criação.
- Criar um índice parcial (`WHERE status = 'open'`) e mostrar o plano antes/depois com `EXPLAIN ANALYZE`.
- Escrever uma função que "feche" automaticamente incidentes sem atividade há N dias, dentro de uma transação.
