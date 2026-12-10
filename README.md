# ☀️ GER EQUI SOLAR

**Banco de dados para gerenciamento de equipamentos de usinas solares fotovoltaicas**

![MySQL](https://img.shields.io/badge/MySQL-8.0-4479A1?logo=mysql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.x-3776AB?logo=python&logoColor=white)
![Flask](https://img.shields.io/badge/Flask-3.0-000000?logo=flask&logoColor=white)
![Status](https://img.shields.io/badge/status-concluído-success)

Trabalho da disciplina de **Banco de Dados** — Instituto Federal Catarinense (IFC), Campus São Bento do Sul.
Professora: **Wilcilene Maria Kowal** · Aluno: **Gabriel Caetano** · 2026

---

## 📌 Sobre o projeto

Uma empresa de energia solar precisa controlar seus **clientes**, as **usinas** de cada cliente, os **inversores** instalados em cada usina e as **manutenções** feitas pelos **técnicos**. O projeto parte do MER (diagrama entidade-relacionamento) até um banco MySQL completo, com regras de negócio no próprio banco e uma aplicação web que o consome.

- **Banco:** `ger_equi_solar` (MySQL 8.0, InnoDB, `utf8mb4`)
- **Dados fictícios:** 15 clientes · 24 usinas · 12 modelos de inversor · 56 inversores · 8 técnicos · 266 manutenções

## 🗺️ Modelo de dados

```mermaid
erDiagram
    CLIENTE ||--o{ USINA : possui
    USINA ||--|{ INVERSOR : contem
    MODELO_INVERSOR ||--o{ INVERSOR : classifica
    INVERSOR ||--o{ MANUTENCAO : recebe
    TECNICO ||--o{ MANUTENCAO : realiza
    MANUTENCAO ||--o{ AUDITORIA_MANUTENCAO : registra

    CLIENTE {
        int id_cliente PK
        varchar nome
        varchar telefone
        varchar email UK
        date data_cadastro
    }
    USINA {
        int id_cliente PK, FK
        varchar nome_usina PK
        varchar cidade
        char uf
        decimal potencia_instalada_kwp
    }
    MODELO_INVERSOR {
        smallint id_modelo PK
        varchar marca
        varchar modelo
        decimal potencia_nominal_kw
        varchar fase
    }
    INVERSOR {
        varchar numero_serie PK
        smallint id_modelo FK
        int id_cliente FK
        varchar nome_usina FK
        date data_instalacao
        varchar status
    }
    TECNICO {
        int id_tecnico PK
        varchar nome
        varchar especialidade
        boolean ativo
    }
    MANUTENCAO {
        int id_manutencao PK
        varchar numero_serie FK
        int id_tecnico FK
        date data_servico
        varchar tipo
        text relatorio
        decimal custo
    }
    AUDITORIA_MANUTENCAO {
        bigint id_auditoria PK
        int id_manutencao
        char operacao
        json dados_antigos
        json dados_novos
    }
```

**Decisões de modelagem**

- **USINA é entidade fraca**: só existe ligada a um cliente, por isso a chave primária é composta (`id_cliente`, `nome_usina`) e a exclusão do cliente é em cascata.
- **MANUTENÇÃO resolve o N:M** entre INVERSOR e TÉCNICO, com os atributos próprios do relacionamento (`data_servico`, `relatorio`, `tipo`, `custo`).
- **3ª Forma Normal**: a marca dependia do modelo, e não do número de série (dependência transitiva `numero_serie → modelo → marca`). Por isso foi criada a tabela `modelo_inversor`.

## ✅ Requisitos atendidos

| # | Requisito | Onde está |
|---|-----------|-----------|
| 1 | MER com relacionamentos 1:N e N:M | PDF do MER |
| 2 | Modelo relacional com PK e FK | [`sql/01_ddl.sql`](sql/01_ddl.sql) |
| 3 | Normalização até a 3FN, com justificativa | seção acima e comentários do DDL |
| 4 | DDL com restrições e `ALTER TABLE` | [`sql/01_ddl.sql`](sql/01_ddl.sql) |
| 5 | DML: `INSERT`, `UPDATE`, `DELETE` e `SELECT`s com `JOIN`, subconsulta e `GROUP BY/HAVING` | [`02`](sql/02_dml_insert.sql), [`03`](sql/03_dml_operacoes.sql) |
| 6 | View | [`sql/04_views.sql`](sql/04_views.sql) |
| 7 | Função e procedure | [`sql/05_funcoes_procedures.sql`](sql/05_funcoes_procedures.sql) |
| 8 | Trigger | [`sql/06_triggers.sql`](sql/06_triggers.sql) |
| 9 | Índice com `EXPLAIN` | [`sql/07_indices.sql`](sql/07_indices.sql) |
| 10 | Transação com `COMMIT`/`ROLLBACK` e ACID | [`sql/08_transacoes.sql`](sql/08_transacoes.sql) |
| 11 | Conexão com aplicação, consulta parametrizada e Repository | [`app/`](app) |

### Objetos do banco

| Tipo | Nome | Para que serve |
|------|------|----------------|
| View | `vw_historico_manutencao` | Histórico completo (cliente, usina, inversor, técnico) |
| View | `vw_resumo_cliente` | Usinas, inversores e gasto total por cliente |
| View | `vw_inversores_pendentes` | Inversores ativos sem manutenção há mais de 12 meses |
| Função | `fn_dias_sem_manutencao` | Dias desde a última manutenção de um inversor |
| Função | `fn_gasto_cliente` | Total gasto em manutenção por um cliente |
| Procedure | `sp_registrar_manutencao` | Registra a manutenção dentro de uma transação, com tratamento de erro |
| Procedure | `sp_relatorio_tecnico` | Relatório de serviços por técnico |
| Triggers | `trg_manutencao_bi/bu_valida` | Barram data futura e data anterior à instalação do inversor |
| Triggers | `trg_manutencao_ai/au/ad_auditoria` | Gravam cada alteração em `auditoria_manutencao` (JSON) |
| Índices | `idx_manutencao_data`, `idx_usina_cidade` | Consultas por período e por cidade |

**Resultado do índice:** com 300 mil linhas de teste, a consulta por período caiu de **595 ms para 19 ms** (`EXPLAIN ANALYZE`).

## 📁 Estrutura

```
BD_GER_EQUI_SOLAR/
├── sql/
│   ├── 00_script_completo.sql   ← roda tudo de uma vez
│   ├── 01_ddl.sql               tabelas, restrições e ALTER TABLE
│   ├── 02_dml_insert.sql        dados fictícios
│   ├── 03_dml_operacoes.sql     UPDATE, DELETE e SELECTs
│   ├── 04_views.sql
│   ├── 05_funcoes_procedures.sql
│   ├── 06_triggers.sql
│   ├── 07_indices.sql           índices + EXPLAIN
│   └── 08_transacoes.sql        COMMIT, ROLLBACK e SAVEPOINT
├── app/                         aplicação web (Flask + Repository)
│   ├── app.py                   rotas
│   ├── database.py              pool de conexões e transações
│   ├── repositories.py          acesso a dados (consultas parametrizadas)
│   ├── demo_sql_injection.py    demonstração: consulta vulnerável × segura
│   ├── templates/  static/      HTML e CSS responsivo
│   └── requirements.txt
└── tools/gerar_dados.py         gerador dos dados fictícios
```

## 🚀 Como executar

### 1. Banco de dados

No **MySQL Workbench**, abra `sql/00_script_completo.sql` e execute tudo (⚡). Ou, pelo terminal:

```bash
mysql -u root -p < sql/00_script_completo.sql
```

O script apaga e recria o banco do zero, então pode ser rodado quantas vezes quiser.

### 2. Aplicação web

```bash
cd app
python -m venv .venv
.venv\Scripts\activate          # Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env          # Linux/macOS: cp .env.example .env
```

Preencha a senha do seu MySQL no `.env` e rode:

```bash
python app.py
```

Acesse **http://localhost:5000**.

| Página | O que mostra |
|--------|--------------|
| `/` | Painel com totais, resumo por cliente e inversores pendentes |
| `/clientes/<id>` | Usinas e inversores de um cliente |
| `/inversores` | Inversores com filtro por cidade e status |
| `/manutencoes` | Histórico com busca, filtro por tipo, cadastro e exclusão |
| `/relatorio` | Relatório por técnico (procedure) |

### 3. Demonstração de SQL injection

```bash
python demo_sql_injection.py
```

Compara uma consulta montada por concatenação de texto (vulnerável) com a versão parametrizada usada no projeto.

## 🛠️ Tecnologias

MySQL 8.0 · MySQL Workbench · Python 3 · Flask · mysql-connector-python · HTML/CSS responsivo
