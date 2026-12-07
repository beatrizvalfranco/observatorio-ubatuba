"""Portal da Transparência de Ubatuba: detalhe das despesas do ano corrente, mês a mês.

O portal é um sistema Oracle APEX (Prescon GPMOD). A consulta "Mensal" (página 5) lista os
meses; a lupa de cada mês abre o detalhe (página 6), com um movimento por linha: empenho,
data, licitação, processo, histórico, elemento e subelemento. Esse detalhe complementa a API
do TCE, que traz o ano corrente sem histórico nem classificação. O portal não traz o CNPJ do
fornecedor; o cruzamento com a API é pelo número do empenho.

A lupa chama um processo APEX por AJAX antes de abrir a página 6, e não foi possível reproduzir
a chamada com HTTP simples; por isso a coleta usa um navegador automatizado (Playwright).
Um mês leva cerca de 1 minuto. O portal fica lento com muitas consultas seguidas.

A bronze guarda o CSV exportado pelo portal, só convertido de Latin-1 para UTF-8:
    data/bronze/portal/despesas/ano=2026/mes=09/detalhe.csv.gz

Mapa do portal: docs/portal-municipal.md
"""

import csv
import gzip
import io
import logging
import re
from pathlib import Path

BASE_URL = "https://gpmodubatuba.presconinformatica.com.br/gpmodubt/"
SOURCE_ENCODING = "latin-1"
MONTHS = [
    "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
    "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro",
]  # fmt: skip
COLUMNS = [
    "Orgão", "Unidade Orçamentaria", "Função", "Sub-Função", "Fonte de Recurso", "Despesa",
    "Projeto", "Programa", "Empenho", "Data", "Licitação", "Fornecedor", "Processo",
    "Histórico", "Elemento Despesa", "Sub-Elemento", "Empenhado", "Liquidado", "Pago",
    "Código Despesa",
]  # fmt: skip

log = logging.getLogger(__name__)


def monthly_url(year: int, entity: int = 1) -> str:
    """Consulta "Mensal" da despesa. A entidade 1 é a Prefeitura."""
    return f"{BASE_URL}f?p=104:5:::NO:RIR:P5_CONSULTA,ID_ENTIDADE,INT_EXERCICIO:8,{entity},{year}:"


def convert_export(raw: bytes, out_path: Path) -> int:
    """Grava o CSV exportado (Latin-1) em out_path (csv.gz, UTF-8). Devolve o nº de movimentos.

    Confere o cabeçalho, para perceber se o portal mudar o relatório.
    """
    text = raw.decode(SOURCE_ENCODING)
    rows = list(csv.reader(io.StringIO(text, newline=""), delimiter=";"))
    if not rows or rows[0] != COLUMNS:
        raise ValueError(f"cabeçalho inesperado no detalhe do portal: {rows[:1]}")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    partial = out_path.with_name(out_path.name + ".part")
    with gzip.open(partial, "wt", encoding="utf-8", newline="") as out:
        out.write(text)
    partial.rename(out_path)
    return len(rows) - 1


def fetch_month_detail(
    year: int, month: int, entity: int = 1, timeout_s: int = 1500, debug_dir: Path | None = None
) -> bytes:
    """Abre o detalhe do mês no portal e devolve o CSV exportado, como veio.

    Se falhar e `debug_dir` for informado, salva ali uma captura de tela e o HTML da página,
    para ver o que o portal mostrou (erro, página de bloqueio, lentidão...).
    """
    # Importado aqui para o resto do pacote funcionar sem o Playwright instalado.
    from playwright.sync_api import sync_playwright

    timeout = timeout_s * 1000
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_context(accept_downloads=True).new_page()
        try:
            page.goto(monthly_url(year, entity), timeout=timeout)
            month_link = page.locator("table a:has(span.fa-search)", has_text=MONTHS[month - 1])
            month_link.first.click(timeout=120_000)
            page.wait_for_url(re.compile(r"f\?p=104:6:"), timeout=timeout)
            page.wait_for_load_state("networkidle", timeout=timeout)
            with page.expect_download(timeout=timeout) as download:
                page.get_by_text("Exportar Dados").first.click()
            return Path(download.value.path()).read_bytes()
        except Exception:
            if debug_dir is not None:
                debug_dir.mkdir(parents=True, exist_ok=True)
                stem = debug_dir / f"portal_{year}_{month:02d}"
                page.screenshot(path=f"{stem}.png", full_page=True)
                Path(f"{stem}.html").write_text(page.content(), encoding="utf-8")
                log.error(
                    "portal %d/%02d falhou em %s; página salva em %s", year, month, page.url, stem
                )
            raise
        finally:
            browser.close()


def bronze_path(bronze_dir: Path, year: int, month: int) -> Path:
    return (
        bronze_dir / "portal" / "despesas" / f"ano={year}" / f"mes={month:02d}" / "detalhe.csv.gz"
    )
