"""
Padrão REPOSITORY: cada repositório concentra TODO o SQL de um agregado.
As rotas (app.py) não conhecem SQL; só chamam métodos como
`ManutencaoRepository.listar(...)`. Vantagens: SQL num lugar só, fácil de
testar e de trocar o banco sem mexer na interface.

PREVENÇÃO DE SQL INJECTION: todos os valores vindos do usuário entram como
PARÂMETROS (%s) em `cursor.execute(sql, params)`. O driver envia os valores
separados do texto do comando, então um valor como  ' OR '1'='1  é tratado
como texto literal, nunca como parte do SQL. Nunca usamos f-string/concatenação
com dados do usuário.
"""
from dataclasses import dataclass
from datetime import date
from decimal import Decimal

from database import conexao, transacao


@dataclass
class NovaManutencao:
    numero_serie: str
    id_tecnico: int
    data_servico: date
    tipo: str
    relatorio: str
    custo: Decimal


class ClienteRepository:
    def resumo(self):
        sql = """SELECT id_cliente, nome, telefone, qtd_usinas, kwp_total,
                        qtd_inversores, qtd_manutencoes, gasto_total
                   FROM vw_resumo_cliente
                  ORDER BY nome"""
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute(sql)
            return cur.fetchall()

    def buscar_por_id(self, id_cliente: int):
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute("SELECT * FROM vw_resumo_cliente WHERE id_cliente = %s", (id_cliente,))
            cliente = cur.fetchone()
            if cliente is None:
                return None
            cur.execute(
                """SELECT u.nome_usina, u.cidade, u.uf, u.potencia_instalada_kwp,
                          COUNT(i.numero_serie) AS qtd_inversores
                     FROM usina u
                     LEFT JOIN inversor i ON i.id_cliente = u.id_cliente
                                         AND i.nome_usina = u.nome_usina
                    WHERE u.id_cliente = %s
                    GROUP BY u.nome_usina, u.cidade, u.uf, u.potencia_instalada_kwp
                    ORDER BY u.nome_usina""",
                (id_cliente,),
            )
            cliente["usinas"] = cur.fetchall()
            return cliente


class InversorRepository:
    def buscar(self, cidade: str = "", status: str = ""):
        """Filtros opcionais montados com segurança: o TEXTO do SQL só recebe
        trechos fixos escritos por nós; os VALORES vão na lista de parâmetros."""
        sql = """SELECT i.numero_serie, m.marca, m.modelo, m.potencia_nominal_kw,
                        c.nome AS cliente, i.nome_usina, u.cidade, u.uf,
                        i.data_instalacao, i.status,
                        fn_dias_sem_manutencao(i.numero_serie) AS dias_sem_visita
                   FROM inversor i
                   JOIN modelo_inversor m ON m.id_modelo = i.id_modelo
                   JOIN usina u   ON u.id_cliente = i.id_cliente AND u.nome_usina = i.nome_usina
                   JOIN cliente c ON c.id_cliente = u.id_cliente
                  WHERE 1 = 1"""
        params = []
        if cidade:
            sql += " AND u.cidade LIKE %s"
            params.append(f"%{cidade}%")
        if status:
            sql += " AND i.status = %s"
            params.append(status)
        sql += " ORDER BY u.cidade, c.nome, i.numero_serie"
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute(sql, params)
            return cur.fetchall()

    def ativos(self):
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute(
                """SELECT i.numero_serie, i.nome_usina, c.nome AS cliente
                     FROM inversor i JOIN cliente c ON c.id_cliente = i.id_cliente
                    WHERE i.status <> 'DESATIVADO'
                    ORDER BY c.nome, i.nome_usina, i.numero_serie"""
            )
            return cur.fetchall()

    def pendentes(self):
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute("SELECT * FROM vw_inversores_pendentes ORDER BY dias_sem_visita DESC")
            return cur.fetchall()


class TecnicoRepository:
    def ativos(self):
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute("SELECT id_tecnico, nome, especialidade FROM tecnico WHERE ativo = TRUE ORDER BY nome")
            return cur.fetchall()

    def relatorio(self, inicio: date, fim: date):
        """Chama a stored procedure sp_relatorio_tecnico."""
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.callproc("sp_relatorio_tecnico", (inicio, fim))
            linhas = []
            for resultado in cur.stored_results():   # cada SELECT da procedure
                linhas.extend(resultado.fetchall())   # já vem como dict (dictionary=True)
            return linhas


class ManutencaoRepository:
    POR_PAGINA = 20

    def listar(self, texto: str = "", tipo: str = "", pagina: int = 1):
        sql = """SELECT id_manutencao, data_servico, tipo, custo, cliente, nome_usina,
                        cidade, numero_serie, marca, modelo, tecnico, relatorio
                   FROM vw_historico_manutencao
                  WHERE 1 = 1"""
        params = []
        if texto:
            sql += " AND (cliente LIKE %s OR numero_serie LIKE %s OR tecnico LIKE %s)"
            params += [f"%{texto}%"] * 3
        if tipo:
            sql += " AND tipo = %s"
            params.append(tipo)
        sql += " ORDER BY data_servico DESC, id_manutencao DESC LIMIT %s OFFSET %s"
        params += [self.POR_PAGINA + 1, (pagina - 1) * self.POR_PAGINA]
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute(sql, params)
            linhas = cur.fetchall()
        tem_proxima = len(linhas) > self.POR_PAGINA
        return linhas[: self.POR_PAGINA], tem_proxima

    def registrar(self, m: NovaManutencao) -> int:
        """Usa a procedure (que valida e faz a transação no próprio banco)."""
        with conexao() as cnx:
            cur = cnx.cursor()
            args = cur.callproc(
                "sp_registrar_manutencao",
                (m.numero_serie, m.id_tecnico, m.data_servico, m.tipo, m.relatorio, m.custo, 0),
            )
            cnx.commit()
            return int(args[-1])

    def excluir(self, id_manutencao: int) -> bool:
        """DELETE parametrizado dentro de transação controlada pela aplicação."""
        with transacao() as cnx:
            cur = cnx.cursor()
            cur.execute("DELETE FROM manutencao WHERE id_manutencao = %s", (id_manutencao,))
            return cur.rowcount == 1

    def totais_por_tipo(self):
        with conexao() as cnx:
            cur = cnx.cursor(dictionary=True)
            cur.execute(
                """SELECT tipo, COUNT(*) AS qtd, SUM(custo) AS total
                     FROM manutencao
                    WHERE data_servico >= DATE_SUB(CURRENT_DATE, INTERVAL 12 MONTH)
                    GROUP BY tipo
                    ORDER BY total DESC"""
            )
            return cur.fetchall()
