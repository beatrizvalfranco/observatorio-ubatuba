-- Valor em reais no formato brasileiro: R$ 1.234.567,89
{% macro brl(expr) -%}
    'R$ ' || translate(format('{:,.2f}', ({{ expr }})::double), ',.', '.,')
{%- endmacro %}

-- Empenhos que entram nas regras de alerta: só pessoa jurídica e só despesas contratadas no
-- mercado. Ficam de fora pessoal (31), juros (32) e amortização (46) da dívida, repasses a
-- entidades sem fins lucrativos (3350, que terão regras próprias), consórcios (3371, 3372),
-- operações intraorçamentárias (3391), subvenções econômicas (339045), auxílios (339046,
-- 339049), tributos (339047), sentenças (339091), indenizações e restituições (339093),
-- estagiários (33903607) e concessionárias de energia, água e telefonia.
{% macro elegivel_alerta() -%}
    tipo_fornecedor = 'PJ'
    and valor_empenhado_liquido > 0
    and not (
        elemento_codigo like '31%'
        or elemento_codigo like '32%'
        or elemento_codigo like '46%'
        or elemento_codigo like '3350%'
        or elemento_codigo like '3371%'
        or elemento_codigo like '3372%'
        or elemento_codigo like '3391%'
        or elemento_codigo like '339045%'
        or elemento_codigo like '339046%'
        or elemento_codigo like '339047%'
        or elemento_codigo like '339049%'
        or elemento_codigo like '339091%'
        or elemento_codigo like '339093%'
        or elemento_codigo in ('33903607', '33903943', '33903944', '33903958')
    )
{%- endmacro %}

-- Limite de dispensa aplicável ao empenho: obras, serviços de engenharia e manutenção de
-- veículos (art. 75, I) ou demais compras e serviços (art. 75, II).
{% macro limite_dispensa() -%}
    case
        when elemento_codigo like '4490%' or elemento_codigo in ('33903916', '33903919')
            then limite_obras_engenharia
        else limite_compras_servicos
    end
{%- endmacro %}

-- Fornecedores sem fins lucrativos (natureza jurídica 3xx na Receita: associações, fundações,
-- organizações religiosas). Parcerias com essas entidades seguem o Marco das OSCs (Lei
-- 13.019/2014), não os limites de dispensa da Lei 14.133, e os vários empenhos costumam ser
-- parcelas de um só convênio ou termo de colaboração.
{% macro sem_fins_lucrativos(col='id_fornecedor') -%}
    {{ col }} in (
        select cnpj from {{ ref('fornecedores_cnpj') }} where natureza_juridica_codigo like '3%'
    )
{%- endmacro %}
