"""Gera sql/02_dml_insert.sql com dados fictícios determinísticos (seed fixa)."""
import random, datetime as dt, sys

random.seed(2026)
OUT = sys.argv[1] if len(sys.argv) > 1 else "sql/02_dml_insert.sql"

def q(s):
    return "'" + str(s).replace("\\", "\\\\").replace("'", "''") + "'"

modelos = [
    # marca, modelo, kW, fase
    ("Growatt", "MIN 5000TL-X", 5.00, "MONOFASICO"),
    ("Growatt", "MID 25KTL3-X", 25.00, "TRIFASICO"),
    ("Fronius", "Primo 8.2-1", 8.20, "MONOFASICO"),
    ("Fronius", "Symo 15.0-3-M", 15.00, "TRIFASICO"),
    ("SMA", "Sunny Boy 6.0", 6.00, "MONOFASICO"),
    ("SMA", "Sunny Tripower 25000TL", 25.00, "TRIFASICO"),
    ("WEG", "SIW300H M050", 5.00, "MONOFASICO"),
    ("WEG", "SIW500H ST040", 40.00, "TRIFASICO"),
    ("Huawei", "SUN2000-10KTL-M1", 10.00, "TRIFASICO"),
    ("Huawei", "SUN2000-75KTL-M1", 75.00, "TRIFASICO"),
    ("Sungrow", "SG110CX", 110.00, "TRIFASICO"),
    ("Deye", "SUN-8K-G05", 8.00, "MONOFASICO"),
]
prefixo = {"Growatt": "GRW", "Fronius": "FRO", "SMA": "SMA", "WEG": "WEG",
           "Huawei": "HWE", "Sungrow": "SGW", "Deye": "DEY"}

clientes = [
    # nome, telefone, email, data_cadastro
    ("Marcos Vinícius Andrade", "31987452210", "marcos.andrade@email.com", "2022-03-14"),
    ("Laticínios Serra Azul Ltda", "3732214567", "manutencao@serraazul.com.br", "2022-05-02"),
    ("Ana Paula Ferreira", "31991238844", None, "2022-07-19"),
    ("Supermercado Bom Preço Ltda", "3134456789", "compras@bompreco.com.br", "2022-09-30"),
    ("Fazenda Santa Clara", "34999871234", "contato@fazsantaclara.com.br", "2022-11-08"),
    ("Ricardo Oliveira Lima", "11976543321", "ricardo.lima@email.com", "2023-01-23"),
    ("Clínica Vida Plena", "3133221100", "adm@vidaplena.med.br", "2023-02-15"),
    ("Juliana Costa Ribeiro", "31988776655", None, "2023-04-04"),
    ("Escola Novo Saber", "3138765432", "diretoria@novosaber.edu.br", "2023-06-12"),
    ("Pousada Recanto das Águas", "35998123456", "reservas@recantodasaguas.com.br", "2023-08-21"),
    ("Thiago Mendes Souza", "62984561237", "thiago.souza@email.com", "2023-10-02"),
    ("Metalúrgica Forja Mineira S.A.", "3125558800", "engenharia@forjamineira.com.br", "2024-01-17"),
    ("Cooperativa AgroVale", "38991112233", "ti@agrovale.coop.br", "2024-03-09"),
    ("Fernanda Rocha Martins", "21997654321", "fernanda.martins@email.com", "2024-06-25"),
    ("Hotel Mirante do Lago", "34997001122", "manutencao@mirantedolago.com.br", "2025-09-10"),
]

# usinas: id_cliente, nome, cidade, uf, kWp, [ (id_modelo, qtd) ], ano_instalacao
usinas = [
    (1, "Residência Pampulha", "Belo Horizonte", "MG", 8.80, [(3, 1)], "2022-04-10"),
    (2, "Usina Sede", "Divinópolis", "MG", 150.00, [(8, 2), (2, 2)], "2022-06-20"),
    (2, "Usina Laticínio Filial", "Formiga", "MG", 90.00, [(6, 2), (4, 2)], "2023-03-15"),
    (3, "Residência Contagem", "Contagem", "MG", 6.60, [(5, 1)], "2022-08-05"),
    (4, "Usina Sede", "Belo Horizonte", "MG", 120.00, [(10, 1), (2, 2)], "2022-10-28"),
    (4, "Loja Betim", "Betim", "MG", 60.00, [(6, 2), (9, 1)], "2023-07-11"),
    (5, "Usina Pivô Central", "Uberaba", "MG", 330.00, [(11, 2), (10, 1)], "2022-12-12"),
    (5, "Usina Sede da Fazenda", "Uberaba", "MG", 30.00, [(4, 2)], "2023-02-01"),
    (6, "Residência Moema", "São Paulo", "SP", 11.00, [(9, 1)], "2023-02-20"),
    (7, "Usina Clínica Centro", "Belo Horizonte", "MG", 45.00, [(8, 1), (7, 1)], "2023-03-22"),
    (8, "Residência Nova Lima", "Nova Lima", "MG", 9.90, [(12, 1)], "2023-05-08"),
    (9, "Usina Escola", "Sete Lagoas", "MG", 50.00, [(6, 2)], "2023-07-30"),
    (10, "Usina Pousada", "Capitólio", "MG", 33.00, [(4, 1), (7, 3)], "2023-09-14"),
    (10, "Usina Chalés", "Capitólio", "MG", 16.50, [(3, 2)], "2024-02-05"),
    (11, "Residência Goiânia", "Goiânia", "GO", 7.70, [(1, 1)], "2023-11-03"),
    (12, "Usina Galpão 1", "Contagem", "MG", 250.00, [(11, 1), (10, 2)], "2024-02-26"),
    (12, "Usina Galpão 2", "Contagem", "MG", 80.00, [(8, 2)], "2024-08-19"),
    (13, "Usina Armazém", "Montes Claros", "MG", 160.00, [(10, 2), (2, 1)], "2024-04-15"),
    (13, "Usina Secador de Grãos", "Janaúba", "MG", 100.00, [(2, 4)], "2024-09-02"),
    (14, "Residência Barra", "Rio de Janeiro", "RJ", 6.60, [(1, 1)], "2024-07-18"),
    (14, "Casa de Praia", "Cabo Frio", "RJ", 5.50, [(7, 1)], "2025-01-10"),
    (6, "Sítio Atibaia", "Atibaia", "SP", 12.10, [(5, 2)], "2024-10-07"),
    (1, "Sítio Brumadinho", "Brumadinho", "MG", 5.50, [(12, 1)], "2025-03-12"),
    (15, "Usina Hotel", "Uberlândia", "MG", 72.00, [(9, 2), (4, 2), (2, 1)], "2025-10-20"),
]

tecnicos = [
    ("Carlos Eduardo Pereira", "ELETRICA", 1),
    ("Patrícia Gomes Nunes", "ELETRONICA", 1),
    ("João Victor Almeida", "COMISSIONAMENTO", 1),
    ("Luciana Barbosa Teixeira", "ELETRICA", 1),
    ("Rafael Henrique Dias", "MONITORAMENTO", 1),
    ("Bruno César Moreira", "ELETRONICA", 1),
    ("Sérgio Antunes Prado", "ELETRICA", 0),      # desligado da empresa
    ("Camila Rezende Fonseca", "COMISSIONAMENTO", 1),  # recém-contratada, sem serviços
]

rel_prev = [
    "Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.",
    "Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.",
    "Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.",
    "Atualização de firmware para a versão mais recente e checagem do log de eventos.",
    "Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.",
    "Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.",
    "Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.",
]
rel_corr = [
    "Inversor em falha de isolamento (ISO fault). Localizado conector MC4 danificado na string 2; substituído.",
    "Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.",
    "Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.",
    "Placa de comunicação Wi-Fi queimada após descarga atmosférica; módulo substituído.",
    "String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.",
    "Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.",
    "Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.",
    "Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.",
]
rel_insp = [
    "Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.",
    "Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.",
    "Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.",
    "Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.",
]

lines = []
w = lines.append
w("-- =============================================================================")
w("--  ARQUIVO: 02_dml_insert.sql  -  Povoamento das tabelas (DML / INSERT)")
w("--  Dados 100% FICTÍCIOS, criados para estudo. Nomes, telefones, e-mails e")
w("--  números de série não correspondem a pessoas ou equipamentos reais.")
w("--  Situações propositais para os exercícios:")
w("--    * clientes 2 e 4 têm uma usina chamada 'Usina Sede' (chave parcial);")
w("--    * cliente 15 é recente e o técnico 8 ainda não atendeu ninguém;")
w("--    * alguns inversores nunca receberam manutenção (LEFT JOIN / NOT EXISTS);")
w("--    * técnico 7 está inativo, mas mantém histórico (por isso não é apagado).")
w("-- =============================================================================")
w("")
w("USE ger_equi_solar;")
w("")
w("-- Todas as datas respeitam as regras que os gatilhos (06_triggers.sql) vão")
w("-- validar depois: data_instalacao <= data_servico <= data atual.")
w("")

# modelos
w("-- -----------------------------------------------------------------------------")
w("-- MODELO_INVERSOR")
w("-- -----------------------------------------------------------------------------")
w("INSERT INTO modelo_inversor (id_modelo, marca, modelo, potencia_nominal_kw, fase) VALUES")
rows = [f"    ({i}, {q(m[0])}, {q(m[1])}, {m[2]:.2f}, {q(m[3])})" for i, m in enumerate(modelos, 1)]
w(",\n".join(rows) + ";")
w("")

# clientes
w("-- -----------------------------------------------------------------------------")
w("-- CLIENTE")
w("-- -----------------------------------------------------------------------------")
w("INSERT INTO cliente (id_cliente, nome, telefone, email, data_cadastro) VALUES")
rows = [f"    ({i}, {q(c[0])}, {q(c[1])}, {q(c[2]) if c[2] else 'NULL'}, {q(c[3])})"
        for i, c in enumerate(clientes, 1)]
w(",\n".join(rows) + ";")
w("")

# usinas
w("-- -----------------------------------------------------------------------------")
w("-- USINA  (entidade fraca: PK = id_cliente + nome_usina)")
w("-- -----------------------------------------------------------------------------")
w("INSERT INTO usina (id_cliente, nome_usina, cidade, uf, potencia_instalada_kwp) VALUES")
rows = [f"    ({u[0]}, {q(u[1])}, {q(u[2])}, {q(u[3])}, {u[4]:.2f})" for u in usinas]
w(",\n".join(rows) + ";")
w("")

# inversores
inversores = []  # (serie, id_modelo, id_cliente, usina, data_inst, status)
seen = set()
for u in usinas:
    inst = dt.date.fromisoformat(u[6])
    for id_modelo, qtd in u[5]:
        marca = modelos[id_modelo - 1][0]
        for _ in range(qtd):
            while True:
                s = f"{prefixo[marca]}{inst.year % 100:02d}{random.randint(100000, 999999)}"
                if s not in seen:
                    seen.add(s); break
            inversores.append([s, id_modelo, u[0], u[1], inst, "ATIVO"])

# alguns status especiais
inversores[5][5] = "EM_MANUTENCAO"
inversores[17][5] = "EM_MANUTENCAO"
inversores[12][5] = "DESATIVADO"

w("-- -----------------------------------------------------------------------------")
w("-- INVERSOR  (FK composta para USINA)")
w("-- -----------------------------------------------------------------------------")
w("INSERT INTO inversor (numero_serie, id_modelo, id_cliente, nome_usina, data_instalacao, status) VALUES")
rows = [f"    ({q(i[0])}, {i[1]}, {i[2]}, {q(i[3])}, {q(i[4].isoformat())}, {q(i[5])})" for i in inversores]
w(",\n".join(rows) + ";")
w("")

# tecnicos
w("-- -----------------------------------------------------------------------------")
w("-- TECNICO")
w("-- -----------------------------------------------------------------------------")
w("INSERT INTO tecnico (id_tecnico, nome, especialidade, ativo) VALUES")
rows = [f"    ({i}, {q(t[0])}, {q(t[1])}, {'TRUE' if t[2] else 'FALSE'})" for i, t in enumerate(tecnicos, 1)]
w(",\n".join(rows) + ";")
w("")

# manutencoes
hoje = dt.date(2026, 11, 20)
fim_tec7 = dt.date(2024, 12, 31)
sem_manut = {inversores[k][0] for k in (3, 21, 33, len(inversores) - 1, len(inversores) - 3)}
manut = []
used = set()
for inv in inversores:
    if inv[0] in sem_manut:
        continue
    inst = inv[4]
    # comissionamento (inspeção) logo após a instalação
    eventos = [(inst + dt.timedelta(days=random.randint(3, 20)), "INSPECAO")]
    d = inst
    while True:
        d = d + dt.timedelta(days=random.randint(150, 330))
        if d > hoje:
            break
        eventos.append((d, random.choices(["PREVENTIVA", "CORRETIVA", "INSPECAO"], [6, 3, 1])[0]))
    for data, tipo in eventos:
        if data > hoje:
            continue
        cand = [1, 2, 3, 4, 5, 6] + ([7] if data <= fim_tec7 else [])
        if tipo == "INSPECAO" and data - inst < dt.timedelta(days=30):
            cand = [3, 5] + ([7] if data <= fim_tec7 else [])
        tec = random.choice(cand)
        if (inv[0], tec, data) in used:
            continue
        used.add((inv[0], tec, data))
        if tipo == "PREVENTIVA":
            rel, custo = random.choice(rel_prev), random.choice([280, 320, 350, 400, 450, 520, 600])
        elif tipo == "CORRETIVA":
            rel, custo = random.choice(rel_corr), random.choice([450, 680, 890, 1200, 1550, 2300, 3100])
        else:
            rel, custo = random.choice(rel_insp), random.choice([0, 0, 120, 150, 180])
        manut.append((inv[0], tec, data, tipo, rel, custo))

manut.sort(key=lambda m: (m[2], m[0]))
w("-- -----------------------------------------------------------------------------")
w(f"-- MANUTENCAO  ({len(manut)} registros, de {manut[0][2]} a {manut[-1][2]})")
w("-- -----------------------------------------------------------------------------")
w("INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo) VALUES")
rows = [f"    ({q(m[0])}, {m[1]}, {q(m[2].isoformat())}, {q(m[3])}, {q(m[4])}, {m[5]:.2f})" for m in manut]
w(",\n".join(rows) + ";")
w("")
w("-- Conferência: quantidade de linhas por tabela")
w("SELECT 'cliente' AS tabela, COUNT(*) AS linhas FROM cliente")
w("UNION ALL SELECT 'usina', COUNT(*) FROM usina")
w("UNION ALL SELECT 'modelo_inversor', COUNT(*) FROM modelo_inversor")
w("UNION ALL SELECT 'inversor', COUNT(*) FROM inversor")
w("UNION ALL SELECT 'tecnico', COUNT(*) FROM tecnico")
w("UNION ALL SELECT 'manutencao', COUNT(*) FROM manutencao;")

with open(OUT, "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines) + "\n")
print(len(inversores), "inversores;", len(manut), "manutencoes; sem manut:", sorted(sem_manut))
print("especiais:", inversores[5][0], inversores[17][0], inversores[12][0])
