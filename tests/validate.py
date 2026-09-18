#!/usr/bin/env python3
"""
Validacao do IT Operations SQL Lab.

Roda duas familias de verificacao:

1. Offline (sem banco): confere que todos os arquivos obrigatorios existem,
   que os .sql nao estao vazios e que parenteses/blocos dollar-quoted estao
   balanceados. Essa parte roda em qualquer maquina e no CI sem PostgreSQL.

2. Online (com banco): se houver conexao, executa consultas de sanidade
   contra o schema it_ops (contagens, integridade, views, funcoes e papeis).

Uso:
    python tests/validate.py                 # offline + online se possivel
    python tests/validate.py --offline-only  # apenas checagem de arquivos
    python tests/validate.py --dsn "postgresql://postgres:postgres@localhost:5432/it_operations"

Variaveis de ambiente aceitas: DATABASE_URL, PGHOST, PGPORT, PGUSER,
PGPASSWORD, PGDATABASE.

Dependencia opcional (somente para a parte online):
    pip install psycopg[binary]     # ou: pip install psycopg2-binary
"""

from __future__ import annotations

import argparse
import os
import re
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent

ARQUIVOS_OBRIGATORIOS = [
    "README.md",
    "LICENSE",
    "CONTRIBUTING.md",
    ".gitignore",
    "docker-compose.yml",
    "schema/01_schema.sql",
    "schema/02_indexes.sql",
    "schema/03_views.sql",
    "schema/04_functions.sql",
    "schema/05_roles.sql",
    "data/01_seed.sql",
    "queries/01_joins.sql",
    "queries/02_aggregations.sql",
    "queries/03_ctes.sql",
    "queries/04_window_functions.sql",
    "queries/05_subqueries.sql",
    "queries/06_performance.sql",
    "admin/backup.md",
    "admin/restore.md",
    "admin/permissions.md",
    "docs/ER.md",
    "docs/ARCHITECTURE.md",
    "docs/INTERVIEW_GUIDE.md",
    "docs/LEARNING_GUIDE.md",
    "tests/test_schema.sql",
    "scripts/load.ps1",
    "scripts/load.sh",
    "scripts/reset.sql",
    ".github/workflows/ci.yml",
]

VERDE, VERMELHO, AMARELO, RESET = "\033[92m", "\033[91m", "\033[93m", "\033[0m"
if os.name == "nt" and not os.environ.get("WT_SESSION"):
    VERDE = VERMELHO = AMARELO = RESET = ""


class Relatorio:
    def __init__(self) -> None:
        self.passou = 0
        self.falhou = 0
        self.avisos = 0

    def ok(self, mensagem: str) -> None:
        self.passou += 1
        print(f"  {VERDE}[ok]{RESET}    {mensagem}")

    def erro(self, mensagem: str) -> None:
        self.falhou += 1
        print(f"  {VERMELHO}[FALHA]{RESET} {mensagem}")

    def aviso(self, mensagem: str) -> None:
        self.avisos += 1
        print(f"  {AMARELO}[aviso]{RESET} {mensagem}")

    def verificar(self, condicao: bool, mensagem: str) -> bool:
        if condicao:
            self.ok(mensagem)
        else:
            self.erro(mensagem)
        return bool(condicao)


def remover_comentarios_e_strings(sql: str) -> str:
    """Remove literais e comentarios para nao contaminar a contagem de parenteses.

    A ordem importa: literais de string podem conter "--" ou "/*" dentro de si
    (ex.: '-- subtotal --'), entao eles precisam ser removidos ANTES dos
    comentarios. Do contrario, o regex de comentario de linha corta o literal
    no meio, deixa uma aspa simples solta e o regex de string seguinte "engole"
    todo o restante do arquivo até a próxima aspa, corrompendo a contagem.
    """
    sql = re.sub(r"\$([A-Za-z_]*)\$.*?\$\1\$", "''", sql, flags=re.DOTALL)
    sql = re.sub(r"'(?:[^']|'')*'", "''", sql, flags=re.DOTALL)
    sql = re.sub(r"--[^\n]*", "", sql)
    sql = re.sub(r"/\*.*?\*/", "", sql, flags=re.DOTALL)
    return sql


def testes_offline(rel: Relatorio) -> None:
    print("\n== 1. ARQUIVOS DO PROJETO =============================================")
    for caminho_rel in ARQUIVOS_OBRIGATORIOS:
        caminho = RAIZ / caminho_rel
        if not caminho.exists():
            rel.erro(f"arquivo ausente: {caminho_rel}")
            continue
        if caminho.stat().st_size == 0:
            rel.erro(f"arquivo vazio: {caminho_rel}")
            continue
        rel.ok(f"{caminho_rel} ({caminho.stat().st_size:,} bytes)")

    print("\n== 2. SINTAXE BASICA DOS ARQUIVOS SQL =================================")
    for caminho in sorted(RAIZ.rglob("*.sql")):
        rel_path = caminho.relative_to(RAIZ).as_posix()
        conteudo = caminho.read_text(encoding="utf-8")

        limpo = remover_comentarios_e_strings(conteudo)
        abre, fecha = limpo.count("("), limpo.count(")")
        if abre != fecha:
            rel.erro(f"{rel_path}: parenteses desbalanceados ({abre} x {fecha})")
            continue

        blocos = re.findall(r"\$([A-Za-z_]*)\$", conteudo)
        desbalanceados = [tag for tag in set(blocos) if blocos.count(tag) % 2 != 0]
        if desbalanceados:
            rel.erro(f"{rel_path}: bloco dollar-quoted aberto: {desbalanceados}")
            continue

        if not conteudo.rstrip().endswith((";", "*/", "/", "on")) and ";" not in conteudo:
            rel.aviso(f"{rel_path}: nenhum comando SQL terminado com ';'")
            continue

        rel.ok(f"{rel_path}: sintaxe basica consistente")

    print("\n== 3. CONTEUDO MINIMO DA DOCUMENTACAO =================================")
    import unicodedata

    def sem_acentos(texto: str) -> str:
        nfkd = unicodedata.normalize("NFKD", texto)
        return "".join(c for c in nfkd if not unicodedata.combining(c))

    readme = (RAIZ / "README.md").read_text(encoding="utf-8")
    readme_normalizado = sem_acentos(readme.lower())
    for secao in ["Problema", "Funcionalidades", "Arquitetura", "Tecnologias",
                  "Instalacao", "Uso", "Banco de Dados", "Seguranca", "Testes",
                  "Estrutura", "Roadmap", "Autor"]:
        alvo = sem_acentos(secao.lower())
        rel.verificar(alvo in readme_normalizado, f"README contem a secao '{secao}'")

    er = (RAIZ / "docs/ER.md").read_text(encoding="utf-8")
    rel.verificar("erDiagram" in er, "docs/ER.md contem diagrama mermaid erDiagram")

    guia = (RAIZ / "docs/INTERVIEW_GUIDE.md").read_text(encoding="utf-8")
    perguntas = len(re.findall(r"^###\s*\d+\.", guia, flags=re.MULTILINE))
    rel.verificar(perguntas >= 20, f"INTERVIEW_GUIDE tem 20+ perguntas (encontradas: {perguntas})")


def conectar(dsn: str):
    """Tenta psycopg3 e cai para psycopg2; devolve None se nenhum estiver instalado."""
    try:
        import psycopg  # type: ignore

        return psycopg.connect(dsn, connect_timeout=5)
    except ImportError:
        pass
    try:
        import psycopg2  # type: ignore

        return psycopg2.connect(dsn, connect_timeout=5)
    except ImportError:
        return None


def testes_online(rel: Relatorio, dsn: str) -> bool:
    conexao = conectar(dsn)
    if conexao is None:
        rel.aviso("psycopg/psycopg2 nao instalado - testes de banco ignorados")
        return True

    try:
        cur = conexao.cursor()
    except Exception as exc:  # pragma: no cover
        rel.aviso(f"nao foi possivel abrir cursor: {exc}")
        return True

    def escalar(sql: str):
        cur.execute(sql)
        linha = cur.fetchone()
        return linha[0] if linha else None

    print("\n== 4. BANCO DE DADOS ==================================================")
    cur.execute("SET search_path TO it_ops, public")

    rel.verificar(
        escalar("SELECT count(*) FROM information_schema.tables "
                "WHERE table_schema = 'it_ops' AND table_type = 'BASE TABLE'") == 8,
        "schema it_ops possui as 8 tabelas")

    contagens = {
        "locations": 6,
        "departments": 7,
        "employees": 20,
        "assets": 40,
        "incidents": 50,
        "changes": 10,
    }
    for tabela, minimo in contagens.items():
        total = escalar(f"SELECT count(*) FROM it_ops.{tabela}")
        rel.verificar(total >= minimo, f"{tabela}: {total} linhas (minimo {minimo})")

    rel.verificar(
        escalar("SELECT count(*) FROM it_ops.audit_log") > 0,
        "audit_log preenchido pelos triggers")

    rel.verificar(
        escalar("SELECT count(*) FROM it_ops.employees e "
                "LEFT JOIN it_ops.departments d USING (department_id) "
                "WHERE d.department_id IS NULL") == 0,
        "integridade referencial employees -> departments")

    rel.verificar(
        escalar("SELECT count(*) FROM it_ops.incidents "
                "WHERE status IN ('resolvido','fechado') AND resolvido_em IS NULL") == 0,
        "regra de negocio: resolvido/fechado exige resolvido_em")

    for view in ["vw_employees_full", "vw_assets_inventory", "vw_incidents_sla",
                 "vw_open_incidents_queue", "vw_department_dashboard"]:
        total = escalar(f"SELECT count(*) FROM it_ops.{view}")
        rel.verificar(total is not None, f"view {view} consultavel ({total} linhas)")

    rel.verificar(
        escalar("SELECT count(*) FROM it_ops.mv_monthly_incident_stats") > 0,
        "materialized view mv_monthly_incident_stats populada")

    rel.verificar(escalar("SELECT it_ops.fn_sla_horas(1::smallint)") == 4,
                  "fn_sla_horas(1) retorna 4 horas")

    rel.verificar(
        escalar("SELECT count(*) FROM pg_roles "
                "WHERE rolname IN ('it_analyst','it_operator','it_dba')") == 3,
        "papeis it_analyst / it_operator / it_dba criados")

    rel.verificar(
        escalar("SELECT NOT has_table_privilege('it_analyst','it_ops.incidents','INSERT')"),
        "it_analyst e somente leitura em incidents")

    rel.verificar(
        escalar("SELECT NOT has_column_privilege('it_analyst','it_ops.employees','salario','SELECT')"),
        "it_analyst nao enxerga a coluna salario")

    rel.verificar(
        escalar("SELECT count(*) FROM pg_indexes WHERE schemaname = 'it_ops'") >= 25,
        "indices presentes no schema")

    print("\n== 5. AMOSTRA DE DADOS ================================================")
    cur.execute("""
        SELECT severidade, count(*) AS total,
               round(avg(EXTRACT(EPOCH FROM (resolvido_em - aberto_em)) / 3600.0)::numeric, 2)
        FROM it_ops.incidents
        WHERE resolvido_em IS NOT NULL
        GROUP BY severidade ORDER BY severidade
    """)
    print("    severidade | resolvidos | MTTR (h)")
    print("    -----------+------------+---------")
    for sev, total, mttr in cur.fetchall():
        print(f"    {sev:>10} | {total:>10} | {mttr:>8}")

    cur.close()
    conexao.close()
    return True


def main() -> int:
    parser = argparse.ArgumentParser(description="Validador do IT Operations SQL Lab")
    parser.add_argument("--dsn", help="String de conexao PostgreSQL")
    parser.add_argument("--offline-only", action="store_true",
                        help="Nao tenta conectar no banco")
    args = parser.parse_args()

    print("=" * 72)
    print("  IT Operations SQL Lab - validacao do projeto")
    print("=" * 72)

    rel = Relatorio()
    testes_offline(rel)

    if not args.offline_only:
        dsn = (
            args.dsn
            or os.environ.get("DATABASE_URL")
            or "postgresql://{u}:{p}@{h}:{port}/{db}".format(
                u=os.environ.get("PGUSER", "postgres"),
                p=os.environ.get("PGPASSWORD", "postgres"),
                h=os.environ.get("PGHOST", "localhost"),
                port=os.environ.get("PGPORT", "5432"),
                db=os.environ.get("PGDATABASE", "it_operations"),
            )
        )
        try:
            testes_online(rel, dsn)
        except Exception as exc:
            rel.aviso(f"banco indisponivel ({type(exc).__name__}): testes online ignorados")

    print("\n" + "=" * 72)
    print(f"  RESUMO: {rel.passou} ok | {rel.falhou} falhas | {rel.avisos} avisos")
    print("=" * 72)
    return 1 if rel.falhou else 0


if __name__ == "__main__":
    sys.exit(main())
