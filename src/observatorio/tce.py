"""Despesas municipais do TCE-SP (arquivos anuais de dados abertos).

O TCE publica um zip por ano com as despesas de todos os 644 municípios paulistas
(~2 GB zipado). Cada linha é um evento de um empenho: empenhado, liquidado, pago ou anulado.

O CSV vem em Latin-1, separado por `;`, sem aspas e com CRLF. O histórico da despesa é a
última coluna e pode conter `;`, por isso a linha é dividida no máximo em N colunas.

A bronze guarda as linhas do município como vieram, só convertidas para UTF-8 com LF:
    data/bronze/tce/despesas/ano=2025/despesas_3555406.csv.gz

Fonte: https://transparencia.tce.sp.gov.br/conjunto-de-dados
"""

import gzip
import io
import logging
import zipfile
from dataclasses import dataclass
from pathlib import Path

import requests

BASE_URL = "https://transparencia.tce.sp.gov.br/sites/default/files/conjunto-dados"
SOURCE_ENCODING = "latin-1"
IBGE_COLUMN = "codigo_municipio_ibge"

log = logging.getLogger(__name__)


@dataclass
class FilterResult:
    rows: int
    path: Path


def annual_url(year: int) -> str:
    return f"{BASE_URL}/despesas-{year}.zip"


def download(year: int, raw_dir: Path, force: bool = False, session=None) -> Path:
    """Baixa o zip do ano para raw_dir.

    O TCE atualiza o arquivo do ano mais recente ao longo do tempo. Se o tamanho remoto for
    igual ao local, o download é pulado.
    """
    session = session or requests.Session()
    url = annual_url(year)
    target = raw_dir / f"despesas-{year}.zip"

    head = session.head(url, timeout=60)
    head.raise_for_status()
    remote_size = int(head.headers.get("Content-Length", -1))
    if not force and target.exists() and target.stat().st_size == remote_size:
        log.info("%s já baixado (%d bytes)", target.name, remote_size)
        return target

    raw_dir.mkdir(parents=True, exist_ok=True)
    partial = target.with_suffix(".zip.part")
    log.info("baixando %s (%.1f GB)", url, remote_size / 1e9)
    with session.get(url, stream=True, timeout=600) as resp:
        resp.raise_for_status()
        with partial.open("wb") as f:
            for chunk in resp.iter_content(chunk_size=8 * 1024 * 1024):
                f.write(chunk)
    partial.rename(target)
    return target


def filter_municipality(zip_path: Path, ibge: str, out_path: Path) -> FilterResult:
    """Copia para out_path (csv.gz, UTF-8) só as linhas do município `ibge`."""
    with zipfile.ZipFile(zip_path) as zf:
        members = [n for n in zf.namelist() if n.lower().endswith(".csv")]
        if len(members) != 1:
            raise ValueError(f"{zip_path.name}: esperava um CSV, achei {members}")

        with zf.open(members[0]) as raw:
            lines = io.TextIOWrapper(raw, encoding=SOURCE_ENCODING, newline="")
            header = lines.readline().rstrip("\r\n")
            columns = header.split(";")
            if IBGE_COLUMN not in columns:
                raise ValueError(f"{zip_path.name}: coluna {IBGE_COLUMN} ausente: {columns}")
            idx = columns.index(IBGE_COLUMN)
            # Filtro rápido por substring antes de dividir a linha: só ~0,2% delas são do
            # município, e dividir os ~30 milhões de linhas do arquivo seria bem mais lento.
            needle = f";{ibge};"
            maxsplit = len(columns) - 1

            out_path.parent.mkdir(parents=True, exist_ok=True)
            partial = out_path.with_name(out_path.name + ".part")
            rows = 0
            with gzip.open(partial, "wt", encoding="utf-8", newline="\n") as out:
                out.write(header + "\n")
                for line in lines:
                    if needle not in line:
                        continue
                    fields = line.rstrip("\r\n").split(";", maxsplit)
                    if len(fields) != len(columns):
                        raise ValueError(f"linha com {len(fields)} colunas: {line[:200]!r}")
                    if fields[idx] != ibge:
                        continue
                    out.write(";".join(fields) + "\n")
                    rows += 1
            partial.rename(out_path)
    return FilterResult(rows=rows, path=out_path)


def bronze_path(bronze_dir: Path, year: int, ibge: str) -> Path:
    return bronze_dir / "tce" / "despesas" / f"ano={year}" / f"despesas_{ibge}.csv.gz"
