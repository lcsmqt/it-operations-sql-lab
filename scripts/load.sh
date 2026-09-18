#!/usr/bin/env bash
# ============================================================================
# load.sh  |  IT Operations SQL Lab
# Objetivo: subir o PostgreSQL (Docker) e aplicar schema + seed + testes.
#
# Uso:
#   bash scripts/load.sh
#   bash scripts/load.sh --skip-tests
#   bash scripts/load.sh --reset
# ============================================================================
set -euo pipefail

SKIP_TESTS=0
RESET=0
DATABASE="${PGDATABASE:-it_operations}"

for arg in "$@"; do
  case "$arg" in
    --skip-tests) SKIP_TESTS=1 ;;
    --reset)      RESET=1 ;;
    *) echo "Uso: $0 [--skip-tests] [--reset]"; exit 2 ;;
  esac
done

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$RAIZ"

psql_in() {
  docker compose exec -T postgres \
    psql -v ON_ERROR_STOP=1 -U postgres -d "$DATABASE" -f "$1"
}

echo ">> Subindo o PostgreSQL 16 (postgres:16-alpine)..."
docker compose up -d postgres

echo ">> Aguardando o banco ficar pronto..."
for i in $(seq 1 30); do
  if docker compose exec -T postgres pg_isready -U postgres -d "$DATABASE" >/dev/null 2>&1; then
    break
  fi
  if [ "$i" -eq 30 ]; then
    echo "PostgreSQL nao ficou pronto em 60 segundos." >&2
    exit 1
  fi
  sleep 2
done

if [ "$RESET" -eq 1 ]; then
  echo ">> Resetando o schema (DROP CASCADE)..."
  docker compose exec -T postgres \
    psql -v ON_ERROR_STOP=1 -U postgres -d "$DATABASE" \
    -c "DROP SCHEMA IF EXISTS it_ops CASCADE;"
fi

echo ">> Aplicando 01_schema.sql"
psql_in /lab/schema/01_schema.sql
echo ">> Aplicando 02_indexes.sql"
psql_in /lab/schema/02_indexes.sql
echo ">> Aplicando 03_views.sql"
psql_in /lab/schema/03_views.sql
echo ">> Aplicando 04_functions.sql"
psql_in /lab/schema/04_functions.sql
echo ">> Aplicando 05_roles.sql"
psql_in /lab/schema/05_roles.sql
echo ">> Carregando dados de demonstracao"
psql_in /lab/data/01_seed.sql

if [ "$SKIP_TESTS" -eq 0 ]; then
  echo ">> Executando a suite SQL (tests/test_schema.sql)"
  psql_in /lab/tests/test_schema.sql
  if command -v python3 >/dev/null 2>&1; then
    echo ">> Executando o validador Python (tests/validate.py)"
    python3 "$RAIZ/tests/validate.py" || python3 "$RAIZ/tests/validate.py" --offline-only
  fi
fi

cat <<EOF

Laboratorio pronto.
  psql:     docker compose exec postgres psql -U postgres -d ${DATABASE}
  Adminer:  docker compose up -d adminer   ->  http://localhost:8080
  usuario:  postgres
  senha:    postgres
  banco:    ${DATABASE}
  schema:   it_ops

Exemplos:
  docker compose exec postgres psql -U postgres -d ${DATABASE} -c "SET search_path TO it_ops; SELECT * FROM vw_open_incidents_queue;"
  docker compose exec postgres psql -U postgres -d ${DATABASE} -f /lab/queries/01_joins.sql
EOF
