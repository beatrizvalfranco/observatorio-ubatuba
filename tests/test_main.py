import gzip
import json

from observatorio import main

TCE_HEADER = "tp_identificador_despesa;nr_identificador_despesa;historico_despesa"


def write_gz(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with gzip.open(path, "wt", encoding="utf-8") as f:
        f.write(text)


def test_supplier_cnpjs_reads_annual_and_api(tmp_path):
    write_gz(
        tmp_path / "tce/despesas/ano=2025/despesas_3555406.csv.gz",
        f"{TCE_HEADER}\n"
        "CNPJ - PESSOA JURÍDICA;11111111000191;compra\n"
        "PESSOA FÍSICA;775028;diária\n",
    )
    api_rows = [
        {"id_fornecedor": "CNPJ - PESSOA JURÍDICA - 22222222000191"},
        {"id_fornecedor": "PESSOA FÍSICA - 149308"},
    ]
    write_gz(
        tmp_path / "tce/api/ano=2026/mes=10/despesas_ubatuba.jsonl.gz",
        "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in api_rows),
    )

    assert main.supplier_cnpjs(tmp_path) == {"11111111000191", "22222222000191"}


def test_supplier_cnpjs_empty_bronze(tmp_path):
    assert main.supplier_cnpjs(tmp_path) == set()
