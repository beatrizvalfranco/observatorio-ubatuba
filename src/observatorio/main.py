"""Ponto de entrada da coleta.

observatorio despesas-anuais ANO [ANO ...] [--ibge CODIGO] [--force]
observatorio cnpj [--mes AAAA-MM]
"""

import argparse
import logging
import sys
from pathlib import Path

import duckdb

from observatorio import receita, tce

# Código IBGE de Ubatuba. Parametrizável para permitir comparar com outros municípios.
UBATUBA_IBGE = "3555406"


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


def supplier_cnpjs(bronze_dir: Path) -> set[str]:
    """CNPJs de todos os fornecedores pessoa jurídica na bronze do TCE."""
    pattern = bronze_dir / "tce" / "despesas" / "*" / "*.csv.gz"
    rows = duckdb.execute(
        f"""
        select distinct nr_identificador_despesa
        from read_csv('{pattern}', delim=';', header=true, quote='', all_varchar=true)
        where tp_identificador_despesa = 'CNPJ - PESSOA JURÍDICA'
        """
    ).fetchall()
    return {r[0] for r in rows if r[0] and len(r[0]) == 14}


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
