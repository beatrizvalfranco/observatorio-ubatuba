import gzip
import zipfile

import pytest
import requests
import responses

from observatorio import receita


def make_zip(path, member, rows):
    content = "".join(r + "\r\n" for r in rows)
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as zf:
        zf.writestr(member, content.encode("latin-1"))
    return path


def read_gz(path):
    with gzip.open(path, "rt", encoding="utf-8") as f:
        return f.read().splitlines()


def test_filter_keeps_only_suppliers_and_converts_to_utf8(tmp_path):
    zip_path = make_zip(
        tmp_path / "Empresas0.zip",
        "K3241.K03200Y0.D61114.EMPRECSV",
        [
            '"43197881";"A&N CONSTRUÇÕES E ILUMINAÇÃO LTDA";"2062";"49";"100000,00";"03";""',
            '"11111111";"OUTRA EMPRESA LTDA";"2062";"49";"0,00";"05";""',
        ],
    )
    out = tmp_path / "out.csv.gz"

    result = receita.filter_by_cnpj(zip_path, {"43197881000195"}, out)

    assert result.rows == 1
    assert read_gz(out) == [
        '"43197881";"A&N CONSTRUÇÕES E ILUMINAÇÃO LTDA";"2062";"49";"100000,00";"03";""'
    ]


def test_filter_establishments_keeps_supplier_and_headquarters(tmp_path):
    zip_path = make_zip(
        tmp_path / "Estabelecimentos0.zip",
        "K3241.K03200Y0.D61114.ESTABELE",
        [
            '"12345678";"0001";"90";"1";"MATRIZ";"02"',
            '"12345678";"0002";"71";"2";"FILIAL FORNECEDORA";"02"',
            '"12345678";"0003";"52";"2";"OUTRA FILIAL";"02"',
        ],
    )
    out = tmp_path / "out.csv.gz"

    receita.filter_by_cnpj(zip_path, {"12345678000271"}, out)

    assert [line.split(";")[4] for line in read_gz(out)] == ['"MATRIZ"', '"FILIAL FORNECEDORA"']


def test_filter_fails_on_unexpected_zip_contents(tmp_path):
    zip_path = tmp_path / "Empresas0.zip"
    with zipfile.ZipFile(zip_path, "w") as zf:
        zf.writestr("a.csv", "")
        zf.writestr("b.csv", "")

    with pytest.raises(ValueError, match="esperava um arquivo"):
        receita.filter_by_cnpj(zip_path, {"12345678000190"}, tmp_path / "out.csv.gz")


@pytest.mark.parametrize(
    ("name", "expected"),
    [
        ("Empresas3.zip", ("empresas", True)),
        ("Socios0.zip", ("socios", True)),
        ("Simples.zip", ("simples", True)),
        ("Cnaes.zip", ("cnaes", False)),
        ("cnpj.tar.gz", None),
    ],
)
def test_table_of(name, expected):
    assert receita.table_of(name) == expected


PROPFIND_BODY = """<?xml version="1.0"?>
<d:multistatus xmlns:d="DAV:">
  <d:response><d:href>/public.php/webdav/</d:href><d:propstat><d:prop/></d:propstat></d:response>
  <d:response><d:href>/public.php/webdav/2026-10/</d:href><d:propstat><d:prop/></d:propstat></d:response>
  <d:response><d:href>/public.php/webdav/2026-11/</d:href><d:propstat><d:prop/></d:propstat></d:response>
  <d:response><d:href>/public.php/webdav/cnpj.tar.gz</d:href>
    <d:propstat><d:prop><d:getcontentlength>42</d:getcontentlength></d:prop></d:propstat>
  </d:response>
</d:multistatus>"""


@responses.activate
def test_list_dir_and_latest_month():
    responses.add("PROPFIND", receita.WEBDAV_URL, body=PROPFIND_BODY, status=207)

    assert receita.list_dir() == {"2026-10": 0, "2026-11": 0, "cnpj.tar.gz": 42}
    assert receita.latest_month() == "2026-11"


@responses.activate
def test_download_skips_when_size_matches(tmp_path):
    (tmp_path / "2026-11").mkdir()
    (tmp_path / "2026-11" / "Cnaes.zip").write_bytes(b"x" * 10)

    receita.download("2026-11", "Cnaes.zip", 10, tmp_path)

    assert len(responses.calls) == 0


DOWNLOAD_URL = receita.WEBDAV_URL + "2026-11/Socios0.zip"


@responses.activate
def test_download_retries_after_broken_connection(tmp_path, monkeypatch):
    monkeypatch.setattr(receita.time, "sleep", lambda s: None)
    responses.get(DOWNLOAD_URL, body=requests.exceptions.ChunkedEncodingError("conexão caiu"))
    responses.get(DOWNLOAD_URL, body=b"0123456789")

    path = receita.download("2026-11", "Socios0.zip", 10, tmp_path)

    assert path.read_bytes() == b"0123456789"
    assert len(responses.calls) == 2


@responses.activate
def test_download_resumes_partial_file_with_range(tmp_path):
    (tmp_path / "2026-11").mkdir()
    (tmp_path / "2026-11" / "Socios0.zip.part").write_bytes(b"01234")
    responses.get(
        DOWNLOAD_URL,
        body=b"56789",
        status=206,
        match=[responses.matchers.header_matcher({"Range": "bytes=5-"})],
    )

    path = receita.download("2026-11", "Socios0.zip", 10, tmp_path)

    assert path.read_bytes() == b"0123456789"


@responses.activate
def test_download_gives_up_after_retries(tmp_path, monkeypatch):
    monkeypatch.setattr(receita.time, "sleep", lambda s: None)
    responses.get(DOWNLOAD_URL, body=requests.exceptions.ConnectionError("fora do ar"))

    with pytest.raises(requests.ConnectionError):
        receita.download("2026-11", "Socios0.zip", 10, tmp_path, retries=2)
