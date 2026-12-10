"""
Aplicação web (Flask) do Gerenciamento de Equipamentos Solares.
Execução:  python app.py   ->  http://127.0.0.1:5000

As rotas só tratam HTTP (ler formulário, validar, escolher template).
Todo acesso ao banco passa pelos repositórios (repositories.py).
"""
import os
from datetime import date, timedelta
from decimal import Decimal, InvalidOperation

from flask import Flask, abort, flash, redirect, render_template, request, url_for

from database import DatabaseError
from repositories import (ClienteRepository, InversorRepository, ManutencaoRepository,
                          NovaManutencao, TecnicoRepository)

app = Flask(__name__)
app.secret_key = os.getenv("FLASK_SECRET_KEY", "dev-ger-equi-solar")

clientes = ClienteRepository()
inversores = InversorRepository()
tecnicos = TecnicoRepository()
manutencoes = ManutencaoRepository()

TIPOS = ("PREVENTIVA", "CORRETIVA", "INSPECAO")
STATUS = ("ATIVO", "EM_MANUTENCAO", "DESATIVADO")


@app.template_filter("moeda")
def moeda(valor):
    valor = Decimal(str(valor or 0))
    return "R$ " + f"{valor:,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")


@app.template_filter("data_br")
def data_br(d):
    return d.strftime("%d/%m/%Y") if d else "—"


@app.errorhandler(DatabaseError)
def erro_banco(e):
    return render_template("erro.html", erro=e), 500


@app.route("/")
def painel():
    resumo = clientes.resumo()
    return render_template(
        "painel.html",
        resumo=resumo,
        pendentes=inversores.pendentes(),
        por_tipo=manutencoes.totais_por_tipo(),
        total_kwp=sum(c["kwp_total"] for c in resumo),
        total_inversores=sum(c["qtd_inversores"] for c in resumo),
    )


@app.route("/clientes/<int:id_cliente>")
def cliente_detalhe(id_cliente):
    cliente = clientes.buscar_por_id(id_cliente)
    if cliente is None:
        abort(404)
    return render_template("cliente.html", c=cliente)


@app.route("/inversores")
def lista_inversores():
    cidade = request.args.get("cidade", "").strip()[:80]
    status = request.args.get("status", "")
    if status not in STATUS:
        status = ""
    return render_template("inversores.html", itens=inversores.buscar(cidade, status),
                           cidade=cidade, status=status, opcoes_status=STATUS)


@app.route("/manutencoes")
def lista_manutencoes():
    texto = request.args.get("q", "").strip()[:60]
    tipo = request.args.get("tipo", "")
    if tipo not in TIPOS:
        tipo = ""
    pagina = max(request.args.get("p", 1, type=int), 1)
    itens, tem_proxima = manutencoes.listar(texto, tipo, pagina)
    return render_template("manutencoes.html", itens=itens, q=texto, tipo=tipo, tipos=TIPOS,
                           pagina=pagina, tem_proxima=tem_proxima)


@app.route("/manutencoes/nova", methods=["GET", "POST"])
def nova_manutencao():
    form = request.form
    if request.method == "POST":
        erros = []
        try:
            nova = NovaManutencao(
                numero_serie=form["numero_serie"],
                id_tecnico=int(form["id_tecnico"]),
                data_servico=date.fromisoformat(form["data_servico"]),
                tipo=form["tipo"],
                relatorio=form["relatorio"].strip(),
                custo=Decimal(form.get("custo") or "0"),
            )
            if nova.tipo not in TIPOS:
                erros.append("Tipo inválido.")
            if len(nova.relatorio) < 10:
                erros.append("O relatório precisa ter pelo menos 10 caracteres.")
            if nova.custo < 0:
                erros.append("O custo não pode ser negativo.")
        except (KeyError, ValueError, InvalidOperation):
            erros.append("Preencha todos os campos corretamente.")

        if not erros:
            try:
                novo_id = manutencoes.registrar(nova)
                flash(f"Manutenção nº {novo_id} registrada com sucesso.", "ok")
                return redirect(url_for("lista_manutencoes"))
            except DatabaseError as e:
                # Mensagens do SIGNAL da procedure/gatilho chegam aqui (ROLLBACK já feito)
                erros.append(e.msg)
        for e in erros:
            flash(e, "erro")

    return render_template("nova_manutencao.html", inversores=inversores.ativos(),
                           tecnicos=tecnicos.ativos(), tipos=TIPOS, form=form,
                           hoje=date.today().isoformat())


@app.post("/manutencoes/<int:id_manutencao>/excluir")
def excluir_manutencao(id_manutencao):
    if manutencoes.excluir(id_manutencao):
        flash(f"Manutenção nº {id_manutencao} excluída (registrada na auditoria).", "ok")
    else:
        flash("Registro não encontrado.", "erro")
    return redirect(url_for("lista_manutencoes"))


@app.route("/relatorio")
def relatorio_tecnicos():
    hoje = date.today()
    try:
        inicio = date.fromisoformat(request.args.get("inicio", ""))
        fim = date.fromisoformat(request.args.get("fim", ""))
    except ValueError:
        inicio, fim = hoje.replace(day=1) - timedelta(days=365), hoje
    if inicio > fim:
        inicio, fim = fim, inicio
    linhas = tecnicos.relatorio(inicio, fim)
    return render_template("relatorio.html", linhas=linhas, inicio=inicio, fim=fim)


if __name__ == "__main__":
    app.run(debug=True)
