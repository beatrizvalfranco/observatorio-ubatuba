import gzip

import pytest

from observatorio import portal

HEADER = ";".join(portal.COLUMNS)
ROW = (
    "Prefeitura;SECRETARIA;URBANISMO;INFRA-ESTRUTURA URBANA;TESOURO;"
    "4.4.90.51 - OBRAS E INSTALAÇÕES;Recapeamento;BAIRRO A BAIRRO;00033/2026;08/09/2026;"
    '6/2023;ABR SERVICE LTDA;636/2023;"CONTRATO 103/2023; VIGÊNCIA\n12 MESES";'
    "OBRAS E INSTALAÇÕES;OUTRAS OBRAS E INSTALAÇÕES;-R$6.945,30;R$0,00;R$0,00;4.4.90.51"
)


def test_convert_export_counts_records_and_converts_to_utf8(tmp_path):
    raw = (HEADER + "\r\n" + ROW + "\r\n").encode("latin-1")
    out = tmp_path / "detalhe.csv.gz"

    rows = portal.convert_export(raw, out)

    # O histórico tem quebra de linha e ";" dentro das aspas: continua sendo um movimento.
    assert rows == 1
    with gzip.open(out, "rt", encoding="utf-8", newline="") as f:
        assert f.read() == raw.decode("latin-1")


def test_convert_export_empty_month(tmp_path):
    assert portal.convert_export((HEADER + "\r\n").encode("latin-1"), tmp_path / "d.csv.gz") == 0


def test_convert_export_fails_on_unexpected_header(tmp_path):
    with pytest.raises(ValueError, match="cabeçalho"):
        portal.convert_export(b"Mes;Empenhado\r\n", tmp_path / "d.csv.gz")


def test_monthly_url_uses_year_and_entity():
    assert portal.monthly_url(2026).endswith("P5_CONSULTA,ID_ENTIDADE,INT_EXERCICIO:8,1,2026:")
