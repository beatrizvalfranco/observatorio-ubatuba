import gzip
import zipfile

import pytest
import responses

from observatorio import tce

HEADER = "id;ano_exercicio;ds_municipio;codigo_municipio_ibge;vl_despesa;historico_despesa"


def make_zip(path, rows, header=HEADER):
    content = "\r\n".join([header, *rows]) + "\r\n"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr("despesas-2025.csv", content.encode("latin-1"))
    return path


def read_gz(path):
    with gzip.open(path, "rt", encoding="utf-8") as f:
        return f.read().splitlines()


def test_filter_keeps_only_municipality_and_converts_to_utf8(tmp_path):
    zip_path = make_zip(
        tmp_path / "d.zip",
        [
            "1;2025;Ubatuba;3555406;100,50;Decoração natalina",
            "2;2025;Caraguatatuba;3510500;200,00;Iluminação",
            "3;2025;Ubatuba;3555406;300,00;Manutenção",
        ],
    )
    out = tmp_path / "out.csv.gz"

    result = tce.filter_municipality(zip_path, "3555406", out)

    assert result.rows == 2
    assert read_gz(out) == [
        HEADER,
        "1;2025;Ubatuba;3555406;100,50;Decoração natalina",
        "3;2025;Ubatuba;3555406;300,00;Manutenção",
    ]


def test_filter_keeps_semicolons_inside_historico(tmp_path):
    zip_path = make_zip(tmp_path / "d.zip", ["1;2025;Ubatuba;3555406;10,00;NF 12; parcela 1/3"])
    out = tmp_path / "out.csv.gz"

    tce.filter_municipality(zip_path, "3555406", out)

    assert read_gz(out)[1] == "1;2025;Ubatuba;3555406;10,00;NF 12; parcela 1/3"


def test_filter_ignores_code_outside_ibge_column(tmp_path):
    # O código aparece no histórico, mas a linha é de outro município.
    zip_path = make_zip(tmp_path / "d.zip", ["1;2025;Ilhabela;3520400;10,00;ref ;3555406; x"])
    out = tmp_path / "out.csv.gz"

    result = tce.filter_municipality(zip_path, "3555406", out)

    assert result.rows == 0
    assert read_gz(out) == [HEADER]


def test_filter_fails_on_missing_ibge_column(tmp_path):
    zip_path = make_zip(tmp_path / "d.zip", [], header="id;ds_municipio;vl_despesa")

    with pytest.raises(ValueError, match="codigo_municipio_ibge"):
        tce.filter_municipality(zip_path, "3555406", tmp_path / "out.csv.gz")


def test_filter_fails_on_truncated_line(tmp_path):
    zip_path = make_zip(tmp_path / "d.zip", ["1;2025;Ubatuba;3555406;10,00"])

    with pytest.raises(ValueError, match="colunas"):
        tce.filter_municipality(zip_path, "3555406", tmp_path / "out.csv.gz")


@responses.activate
def test_download_skips_when_size_matches(tmp_path):
    (tmp_path / "despesas-2025.zip").write_bytes(b"x" * 10)
    responses.head(tce.annual_url(2025), headers={"Content-Length": "10"})

    tce.download(2025, tmp_path)

    assert [c.request.method for c in responses.calls] == ["HEAD"]


@responses.activate
def test_download_fetches_when_size_differs(tmp_path):
    (tmp_path / "despesas-2025.zip").write_bytes(b"old")
    responses.head(tce.annual_url(2025), headers={"Content-Length": "7"})
    responses.get(tce.annual_url(2025), body=b"novozip")

    path = tce.download(2025, tmp_path)

    assert path.read_bytes() == b"novozip"
    assert not (tmp_path / "despesas-2025.zip.part").exists()


API_ROW = {
    "orgao": "PREFEITURA MUNICIPAL DE UBATUBA",
    "mes": "Outubro",
    "evento": "Empenhado",
    "nr_empenho": "13020-2026",
    "id_fornecedor": "CNPJ - PESSOA JURÍDICA - 46482857000196",
    "nm_fornecedor": "FORNECEDOR LTDA",
    "dt_emissao_despesa": "23/10/2026",
    "vl_despesa": "5779,52",
}


@responses.activate
def test_fetch_api_month_retries_on_rate_limit(monkeypatch):
    monkeypatch.setattr(tce.time, "sleep", lambda s: None)
    url = tce.api_url("ubatuba", 2026, 10)
    responses.get(url, body="Too many requests.")
    responses.get(url, json=[API_ROW])

    assert tce.fetch_api_month("ubatuba", 2026, 10) == [API_ROW]
    assert len(responses.calls) == 2


@responses.activate
def test_fetch_api_month_empty_when_not_published():
    responses.get(tce.api_url("ubatuba", 2026, 11), json=[])

    assert tce.fetch_api_month("ubatuba", 2026, 11) == []


@responses.activate
def test_fetch_api_month_gives_up_after_retries(monkeypatch):
    monkeypatch.setattr(tce.time, "sleep", lambda s: None)
    responses.get(tce.api_url("ubatuba", 2026, 10), body="Too many requests.")

    with pytest.raises(RuntimeError, match="limite"):
        tce.fetch_api_month("ubatuba", 2026, 10, retries=2)


def test_write_jsonl_keeps_accents(tmp_path):
    out = tce.api_bronze_path(tmp_path, "ubatuba", 2026, 10)

    result = tce.write_jsonl([API_ROW], out)

    assert result.rows == 1
    assert out.parts[-3:] == ("ano=2026", "mes=10", "despesas_ubatuba.jsonl.gz")
    assert "PESSOA JURÍDICA" in read_gz(out)[0]
