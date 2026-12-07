"""Cadastro Nacional da Pessoa Jurídica (CNPJ), dados abertos da Receita Federal.

A Receita publica uma vez por mês o cadastro inteiro (~7 GB zipado), num compartilhamento
Nextcloud do SERPRO, com uma pasta por mês (`2026-11/`). As tabelas grandes vêm em 10 partes
(`Empresas0.zip` ... `Empresas9.zip`); as de referência (CNAEs, naturezas jurídicas...) são
pequenas.

Cada zip tem um CSV em Latin-1, separado por `;`, com todos os campos entre aspas e sem
cabeçalho. A primeira coluna de Empresas, Estabelecimentos, Sócios e Simples é o CNPJ básico
(8 primeiros dígitos).

A bronze guarda só as linhas dos fornecedores do município, como vieram, convertidas para UTF-8:
    data/bronze/receita/empresas/Empresas1.csv.gz
As tabelas de referência são copiadas inteiras. Fica só o mês mais recente baixado; o mês de
referência é gravado em data/bronze/receita/referencia.txt.

Fonte: https://www.gov.br/receitafederal/dados
Layout: https://www.gov.br/receitafederal/dados/cnpj-metadados.pdf
"""

import gzip
import io
import logging
import re
import time
import zipfile
from dataclasses import dataclass
from pathlib import Path
from xml.etree import ElementTree

import requests

# Compartilhamento público: o usuário do WebDAV é o token do link, com senha vazia.
WEBDAV_URL = "https://arquivos.receitafederal.gov.br/public.php/webdav/"
SHARE_TOKEN = "YggdBLfdninEJX9"
SOURCE_ENCODING = "latin-1"

# Tabelas filtradas pelo CNPJ básico. "Estabelecimentos" fica só com os CNPJs completos dos
# fornecedores e a matriz de cada um.
FILTERED = {
    "Empresas": "empresas",
    "Estabelecimentos": "estabelecimentos",
    "Socios": "socios",
    "Simples": "simples",
}
REFERENCE = {
    "Cnaes": "cnaes",
    "Motivos": "motivos",
    "Municipios": "municipios",
    "Naturezas": "naturezas",
    "Paises": "paises",
    "Qualificacoes": "qualificacoes",
}

log = logging.getLogger(__name__)


@dataclass
class FilterResult:
    rows: int
    path: Path


def _session(session=None) -> requests.Session:
    session = session or requests.Session()
    session.auth = (SHARE_TOKEN, "")
    return session


def list_dir(path: str = "", session=None) -> dict[str, int]:
    """Lista uma pasta do compartilhamento: {nome: tamanho em bytes} (pastas com tamanho 0)."""
    resp = _session(session).request(
        "PROPFIND", WEBDAV_URL + path, headers={"Depth": "1"}, timeout=60
    )
    resp.raise_for_status()
    ns = {"d": "DAV:"}
    entries = {}
    # A primeira resposta é a própria pasta.
    for item in ElementTree.fromstring(resp.content).findall("d:response", ns)[1:]:
        name = item.findtext("d:href", namespaces=ns).rstrip("/").rsplit("/", 1)[-1]
        size = item.findtext(".//d:getcontentlength", default="0", namespaces=ns)
        entries[name] = int(size)
    return entries


def latest_month(session=None) -> str:
    months = [n for n in list_dir(session=session) if re.fullmatch(r"\d{4}-\d{2}", n)]
    if not months:
        raise RuntimeError("nenhuma pasta mensal no compartilhamento da Receita")
    return max(months)


def download(
    month: str,
    name: str,
    size: int,
    raw_dir: Path,
    session=None,
    retries: int = 5,
    wait: float = 30,
) -> Path:
    """Baixa `name` da pasta `month`. Pula se o arquivo local já tiver o tamanho remoto.

    O servidor da Receita às vezes derruba a conexão no meio de um arquivo grande. Nesse caso,
    espera e continua de onde parou (cabeçalho Range), em vez de recomeçar do zero.
    """
    target = raw_dir / month / name
    if target.exists() and target.stat().st_size == size:
        log.info("%s já baixado", name)
        return target
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_name(target.name + ".part")
    session = _session(session)
    url = f"{WEBDAV_URL}{month}/{name}"
    log.info("baixando %s/%s (%.0f MB)", month, name, size / 1e6)
    for attempt in range(1, retries + 1):
        done = partial.stat().st_size if partial.exists() else 0
        headers = {"Range": f"bytes={done}-"} if done else {}
        try:
            with session.get(url, headers=headers, stream=True, timeout=600) as resp:
                resp.raise_for_status()
                # 206: o servidor mandou só o que faltava; 200: mandou o arquivo inteiro.
                mode = "ab" if resp.status_code == 206 else "wb"
                with partial.open(mode) as f:
                    for chunk in resp.iter_content(chunk_size=8 * 1024 * 1024):
                        f.write(chunk)
        except (
            requests.ConnectionError,
            requests.Timeout,
            requests.exceptions.ChunkedEncodingError,
        ) as e:
            if attempt == retries:
                raise
            log.warning("%s: conexão caiu (%s); tentando de novo em %.0f s", name, e, wait)
            time.sleep(wait)
            continue
        if partial.stat().st_size == size:
            break
        log.warning("%s: tamanho %d, esperado %d", name, partial.stat().st_size, size)
    else:
        raise RuntimeError(f"{name}: download incompleto depois de {retries} tentativas")
    partial.rename(target)
    return target


def _open_single_member(zf: zipfile.ZipFile, zip_path: Path):
    members = [i for i in zf.infolist() if not i.is_dir()]
    if len(members) != 1:
        raise ValueError(f"{zip_path.name}: esperava um arquivo, achei {zf.namelist()}")
    return zf.open(members[0])


def filter_by_cnpj(zip_path: Path, cnpjs: set[str], out_path: Path) -> FilterResult:
    """Copia para out_path (csv.gz, UTF-8) as linhas cujo CNPJ básico é de um dos `cnpjs`.

    Para estabelecimentos (linhas com CNPJ ordem e DV nas colunas 2 e 3), mantém só os CNPJs
    completos da lista e a matriz de cada empresa.
    """
    basicos = {c[:8] for c in cnpjs}
    rows = 0
    out_path.parent.mkdir(parents=True, exist_ok=True)
    partial = out_path.with_name(out_path.name + ".part")
    with (
        zipfile.ZipFile(zip_path) as zf,
        _open_single_member(zf, zip_path) as raw,
        gzip.open(partial, "wt", encoding="utf-8", newline="\n") as out,
    ):
        estabelecimentos = "ESTABELE" in zf.namelist()[0].upper()
        for line in io.TextIOWrapper(raw, encoding=SOURCE_ENCODING, newline=""):
            # Filtro rápido: a linha começa com "12345678", e só uma fração mínima das ~60
            # milhões de linhas é de fornecedores do município.
            if line[1:9] not in basicos:
                continue
            if estabelecimentos:
                basico, ordem, dv, matriz_filial = (f.strip('"') for f in line.split(";", 4)[:4])
                if basico + ordem + dv not in cnpjs and matriz_filial != "1":
                    continue
            out.write(line.rstrip("\r\n") + "\n")
            rows += 1
    partial.rename(out_path)
    return FilterResult(rows=rows, path=out_path)


def copy_reference(zip_path: Path, out_path: Path) -> FilterResult:
    """Copia uma tabela de referência inteira para out_path (csv.gz, UTF-8)."""
    rows = 0
    out_path.parent.mkdir(parents=True, exist_ok=True)
    partial = out_path.with_name(out_path.name + ".part")
    with (
        zipfile.ZipFile(zip_path) as zf,
        _open_single_member(zf, zip_path) as raw,
        gzip.open(partial, "wt", encoding="utf-8", newline="\n") as out,
    ):
        for line in io.TextIOWrapper(raw, encoding=SOURCE_ENCODING, newline=""):
            out.write(line.rstrip("\r\n") + "\n")
            rows += 1
    partial.rename(out_path)
    return FilterResult(rows=rows, path=out_path)


def table_of(name: str) -> tuple[str, bool] | None:
    """`Empresas3.zip` -> ("empresas", True); `Cnaes.zip` -> ("cnaes", False); outro -> None."""
    stem = re.sub(r"\d*\.zip$", "", name)
    if stem in FILTERED:
        return FILTERED[stem], True
    if stem in REFERENCE:
        return REFERENCE[stem], False
    return None


def bronze_path(bronze_dir: Path, table: str, name: str) -> Path:
    return bronze_dir / "receita" / table / name.replace(".zip", ".csv.gz")
