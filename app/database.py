"""
Camada de conexão com o MySQL (driver oficial mysql-connector-python).

- Pool de conexões: abrir conexão TCP + autenticar é caro; o pool reaproveita
  conexões já abertas entre as requisições.
- As credenciais vêm de variáveis de ambiente (.env), nunca do código-fonte.
- `transacao()` é um gerenciador de contexto que faz COMMIT se o bloco
  terminar bem e ROLLBACK se houver qualquer exceção (Atomicidade).
"""
import os
from contextlib import contextmanager
from pathlib import Path

import mysql.connector
from mysql.connector import pooling
from dotenv import load_dotenv

load_dotenv(Path(__file__).with_name(".env"))

_pool = None


def _get_pool():
    global _pool
    if _pool is None:
        _pool = pooling.MySQLConnectionPool(
            pool_name="ger_equi_solar",
            pool_size=5,
            host=os.getenv("DB_HOST", "localhost"),
            port=int(os.getenv("DB_PORT", "3306")),
            user=os.getenv("DB_USER", "root"),
            password=os.getenv("DB_PASSWORD", ""),
            database=os.getenv("DB_NAME", "ger_equi_solar"),
            charset="utf8mb4",
            collation="utf8mb4_0900_ai_ci",
            autocommit=False,
        )
    return _pool


@contextmanager
def conexao():
    """Empresta uma conexão do pool e devolve ao final (mesmo com erro)."""
    cnx = _get_pool().get_connection()
    try:
        yield cnx
    finally:
        cnx.close()  # no pool, close() devolve a conexão em vez de fechar


@contextmanager
def transacao():
    """START TRANSACTION ... COMMIT, ou ROLLBACK se algo falhar."""
    with conexao() as cnx:
        cnx.start_transaction()
        try:
            yield cnx
            cnx.commit()
        except Exception:
            cnx.rollback()
            raise


# Reexporta a classe de erro para as outras camadas não dependerem do driver.
DatabaseError = mysql.connector.Error
