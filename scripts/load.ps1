# ============================================================================
# load.ps1  |  IT Operations SQL Lab
# Objetivo: subir o PostgreSQL (Docker) e aplicar schema + seed + testes.
#
# Uso:
#   .\scripts\load.ps1
#   .\scripts\load.ps1 -SkipTests
#   .\scripts\load.ps1 -Reset
#
# Requisitos: Docker Desktop (ou docker compose) e, opcionalmente, Python 3.
# ============================================================================

[CmdletBinding()]
param(
    [switch]$SkipTests,
    [switch]$Reset,
    [string]$Database = "it_operations"
)

$ErrorActionPreference = "Stop"
$Raiz = Split-Path -Parent $PSScriptRoot

function Write-Step([string]$msg) { Write-Host ">> $msg" -ForegroundColor Cyan }
function Invoke-Psql([string]$arquivo) {
    docker compose exec -T postgres `
        psql -v ON_ERROR_STOP=1 -U postgres -d $Database -f $arquivo
    if ($LASTEXITCODE -ne 0) {
        throw "Falha ao executar $arquivo (codigo $LASTEXITCODE)"
    }
}

Set-Location -LiteralPath $Raiz

Write-Step "Subindo o PostgreSQL 16 (postgres:16-alpine)..."
docker compose up -d postgres
if ($LASTEXITCODE -ne 0) { throw "docker compose up falhou" }

Write-Step "Aguardando o banco ficar pronto..."
$pronto = $false
for ($i = 1; $i -le 30; $i++) {
    docker compose exec -T postgres pg_isready -U postgres -d $Database 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { $pronto = $true; break }
    Start-Sleep -Seconds 2
}
if (-not $pronto) { throw "PostgreSQL nao ficou pronto em 60 segundos." }

if ($Reset) {
    Write-Step "Resetando o schema (DROP CASCADE)..."
    docker compose exec -T postgres `
        psql -v ON_ERROR_STOP=1 -U postgres -d $Database `
        -c "DROP SCHEMA IF EXISTS it_ops CASCADE;"
}

Write-Step "Aplicando 01_schema.sql"
Invoke-Psql "/lab/schema/01_schema.sql"

Write-Step "Aplicando 02_indexes.sql"
Invoke-Psql "/lab/schema/02_indexes.sql"

Write-Step "Aplicando 03_views.sql"
Invoke-Psql "/lab/schema/03_views.sql"

Write-Step "Aplicando 04_functions.sql"
Invoke-Psql "/lab/schema/04_functions.sql"

Write-Step "Aplicando 05_roles.sql"
Invoke-Psql "/lab/schema/05_roles.sql"

Write-Step "Carregando dados de demonstracao"
Invoke-Psql "/lab/data/01_seed.sql"

if (-not $SkipTests) {
    Write-Step "Executando a suite SQL (tests/test_schema.sql)"
    Invoke-Psql "/lab/tests/test_schema.sql"

    $python = Get-Command python -ErrorAction SilentlyContinue
    if ($python) {
        Write-Step "Executando o validador Python (tests/validate.py)"
        python "$Raiz\tests\validate.py"
    }
}

Write-Host ""
Write-Host "Laboratorio pronto." -ForegroundColor Green
Write-Host "  psql:     docker compose exec postgres psql -U postgres -d $Database"
Write-Host "  Adminer:  docker compose up -d adminer   ->  http://localhost:8080"
Write-Host "  usuario:  postgres"
Write-Host "  senha:    postgres"
Write-Host "  banco:    $Database"
Write-Host "  schema:   it_ops"
Write-Host ""
Write-Host "Exemplos:"
Write-Host "  docker compose exec postgres psql -U postgres -d $Database -c `"SET search_path TO it_ops; SELECT * FROM vw_open_incidents_queue;`""
Write-Host "  docker compose exec postgres psql -U postgres -d $Database -f /lab/queries/01_joins.sql"
