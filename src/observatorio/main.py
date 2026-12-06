"""Ponto de entrada: `observatorio despesas-anuais ANO [ANO ...] [--ibge CODIGO] [--force]`."""

import argparse
import logging
import sys
from pathlib import Path

from observatorio import tce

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
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s"
    )
    log = logging.getLogger("observatorio")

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


if __name__ == "__main__":
    sys.exit(main())
