"""Ponto de entrada da coleta.

observatorio despesas-anuais ANO [ANO ...] [--ibge CODIGO] [--force]
observatorio despesas-mensais ANO [--meses M ...]
observatorio portal ANO [--meses M ...]
observatorio cnpj [--mes AAAA-MM]
"""

import argparse
import datetime
import logging
import sys
import time
from pathlib import Path

import duckdb

from observatorio import portal, receita, tce

# Código IBGE de Ubatuba. Parametrizável para permitir comparar com outros municípios.
UBATUBA_IBGE = "3555406"
# Nome do município na URL da API do TCE.
UBATUBA_API = "ubatuba"


def main() -> int:
    parser = argparse.ArgumentParser(description="Coleta de dados públicos -> bronze")
    sub = parser.add_subparsers(dest="command", required=True)

    anuais = sub.add_parser(
        "despesas-anuais", help="Despesas do município nos arquivos anuais do TCE-SP"
    )
    anuais.add_argument("years", nargs="+", type=int, metavar="ANO")
    anuais.add_argument("--ibge", default=UBATUBA_IBGE, help="Código IBGE do município")
    anuais.add_argument("--data-dir", default="data", type=Path)
    anuais.add_argument(
        "--force", action="store_true", help="Baixa de novo mesmo se o arquivo local estiver igual"
    )
    anuais.add_argument(
        "--keep-zip", action="store_true", help="Mantém o zip do TCE (~2 GB) depois de filtrar"
    )

    mensais = sub.add_parser(
        "despesas-mensais",
        help="Despesas do ano corrente, mês a mês, pela API do TCE-SP (sem histórico)",
    )
    mensais.add_argument("year", type=int, metavar="ANO")
    mensais.add_argument(
        "--meses", nargs="+", type=int, metavar="M", help="Padrão: todos até o mês atual"
    )
    mensais.add_argument("--municipio", default=UBATUBA_API, help="Nome do município na API")
    mensais.add_argument("--data-dir", default="data", type=Path)
    mensais.add_argument(
        "--pausa", type=float, default=30, help="Segundos entre meses, para não sobrecarregar a API"
    )

    det = sub.add_parser(
        "portal",
        help="Detalhe das despesas no Portal da Transparência (histórico, elemento, licitação)",
    )
    det.add_argument("year", type=int, metavar="ANO")
    det.add_argument(
        "--meses", nargs="+", type=int, metavar="M", help="Padrão: todos até o mês atual"
    )
    det.add_argument("--data-dir", default="data", type=Path)
    det.add_argument(
        "--pausa",
        type=float,
        default=30,
        help="Segundos entre meses, para não sobrecarregar o portal",
    )

    cnpj = sub.add_parser(
        "cnpj", help="Cadastro CNPJ da Receita, só dos fornecedores já coletados do TCE"
    )
    cnpj.add_argument("--mes", help="Pasta mensal da Receita (AAAA-MM); padrão: a mais recente")
    cnpj.add_argument("--data-dir", default="data", type=Path)
    cnpj.add_argument(
        "--keep-zip", action="store_true", help="Mantém os zips (~7 GB) depois de filtrar"
    )
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s"
    )
    log = logging.getLogger("observatorio")

    if args.command == "cnpj":
        return run_cnpj(args, log)
    if args.command == "despesas-mensais":
        return run_mensais(args, log)
    if args.command == "portal":
        return run_portal(args, log)

    raw_dir = args.data_dir / "raw" / "tce"
    bronze_dir = args.data_dir / "bronze"
    for year in args.years:
        zip_path = tce.download(year, raw_dir, force=args.force)
        result = tce.filter_municipality(
            zip_path, args.ibge, tce.bronze_path(bronze_dir, year, args.ibge)
        )
        log.info("%d: %d linhas -> %s", year, result.rows, result.path)
        if not args.keep_zip:
            zip_path.unlink()
    return 0


def months_until_today(year: int) -> range:
    today = datetime.date.today()
    return range(1, (today.month if year == today.year else 12) + 1)


def run_portal(args, log) -> int:
    bronze_dir = args.data_dir / "bronze"
    for i, month in enumerate(args.meses or months_until_today(args.year)):
        if i:
            time.sleep(args.pausa)
        raw = portal.fetch_month_detail(args.year, month, debug_dir=args.data_dir / "debug")
        out = portal.bronze_path(bronze_dir, args.year, month)
        rows = portal.convert_export(raw, out)
        if rows == 0:
            out.unlink()
            log.info("%d/%02d: sem movimentos no portal", args.year, month)
            continue
        log.info("%d/%02d: %d movimentos -> %s", args.year, month, rows, out)
    return 0


def run_mensais(args, log) -> int:
    months = args.meses or months_until_today(args.year)
    bronze_dir = args.data_dir / "bronze"
    for i, month in enumerate(months):
        if i:
            time.sleep(args.pausa)
        rows = tce.fetch_api_month(args.municipio, args.year, month)
        if not rows:
            log.info("%d/%02d: ainda não publicado", args.year, month)
            continue
        out = tce.api_bronze_path(bronze_dir, args.municipio, args.year, month)
        result = tce.write_jsonl(rows, out)
        log.info("%d/%02d: %d linhas -> %s", args.year, month, result.rows, result.path)
    return 0


def supplier_cnpjs(bronze_dir: Path) -> set[str]:
    """CNPJs de todos os fornecedores pessoa jurídica na bronze do TCE (anual e API)."""
    annual = bronze_dir / "tce" / "despesas" / "*" / "*.csv.gz"
    api = bronze_dir / "tce" / "api" / "*" / "*" / "*.jsonl.gz"
    cnpjs = set()
    if list(bronze_dir.glob("tce/despesas/*/*.csv.gz")):
        rows = duckdb.execute(
            f"""
            select distinct nr_identificador_despesa
            from read_csv('{annual}', delim=';', header=true, quote='', all_varchar=true)
            where tp_identificador_despesa = 'CNPJ - PESSOA JURÍDICA'
            """
        ).fetchall()
        cnpjs |= {r[0] for r in rows}
    if list(bronze_dir.glob("tce/api/*/*/*.jsonl.gz")):
        # "CNPJ - PESSOA JURÍDICA - 46482857000196"
        rows = duckdb.execute(
            f"""
            select distinct regexp_extract(id_fornecedor, '(\\d{{14}})$', 1)
            from read_ndjson_auto('{api}')
            where id_fornecedor like 'CNPJ - PESSOA JURÍDICA - %'
            """
        ).fetchall()
        cnpjs |= {r[0] for r in rows}
    return {c for c in cnpjs if c and len(c) == 14}


def run_cnpj(args, log) -> int:
    raw_dir = args.data_dir / "raw" / "receita"
    bronze_dir = args.data_dir / "bronze"
    cnpjs = supplier_cnpjs(bronze_dir)
    if not cnpjs:
        log.error("nenhum fornecedor na bronze: rode `observatorio despesas-anuais` antes")
        return 1
    month = args.mes or receita.latest_month()
    log.info("%d fornecedores, cadastro de %s", len(cnpjs), month)

    for name, size in sorted(receita.list_dir(month).items()):
        table = receita.table_of(name)
        if table is None:
            continue
        table_name, filtered = table
        zip_path = receita.download(month, name, size, raw_dir)
        out = receita.bronze_path(bronze_dir, table_name, name)
        if filtered:
            result = receita.filter_by_cnpj(zip_path, cnpjs, out)
        else:
            result = receita.copy_reference(zip_path, out)
        log.info("%s: %d linhas -> %s", name, result.rows, result.path)
        if not args.keep_zip:
            zip_path.unlink()

    (bronze_dir / "receita" / "referencia.txt").write_text(month + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
