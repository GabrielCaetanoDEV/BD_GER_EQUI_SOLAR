"""
Demonstração de SQL injection (rodar no terminal):  python demo_sql_injection.py

Simula a tela de busca de cliente pelo TELEFONE. Um usuário mal-intencionado
digita:   ' OR '1'='1
"""
from database import conexao

entrada_maliciosa = "' OR '1'='1"

with conexao() as cnx:
    cur = cnx.cursor()

    # ------------------------------------------------------------------ ERRADO
    # Concatenação: o texto do usuário vira PARTE DO COMANDO SQL.
    sql_inseguro = f"SELECT id_cliente, nome FROM cliente WHERE telefone = '{entrada_maliciosa}'"
    print("SQL montado por concatenação:\n   ", sql_inseguro)
    cur.execute(sql_inseguro)
    vazados = cur.fetchall()
    print(f"-> retornou {len(vazados)} clientes (vazou a tabela inteira!)\n")

    # ------------------------------------------------------------------ CERTO
    # Consulta parametrizada: o driver envia o valor separado do comando.
    sql_seguro = "SELECT id_cliente, nome FROM cliente WHERE telefone = %s"
    print("SQL parametrizado:\n   ", sql_seguro, " | parâmetro =", repr(entrada_maliciosa))
    cur.execute(sql_seguro, (entrada_maliciosa,))
    print(f"-> retornou {len(cur.fetchall())} clientes (a entrada foi tratada como texto)\n")

    # Uso legítimo
    cur.execute(sql_seguro, ("31987452210",))
    print("Busca legítima pelo telefone 31987452210:", cur.fetchall())
