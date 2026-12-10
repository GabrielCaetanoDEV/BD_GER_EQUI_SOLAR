-- =============================================================================
--  00_script_completo.sql - concatenação de 01 a 08 (gerado, não editar)
--  Para recriar o banco do zero: abra no Workbench e execute tudo (Ctrl+Shift+Enter)
-- =============================================================================

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 01_ddl.sql
-- =============================================================================
--  PROJETO: Banco de Dados de Gerenciamento de Equipamentos Solares
--  ARQUIVO: 01_ddl.sql  -  Definição da estrutura (DDL)
--  SGBD   : MySQL 8.0.16+ (necessário para CHECK constraints efetivas)
--  AUTOR  : Gabriel Caetano - 2026.2
-- -----------------------------------------------------------------------------
--  Mapeamento do MER:
--    CLIENTE  (forte)           1 ── N  USINA (fraca, chave parcial nome_usina)
--    USINA                      1 ── N  INVERSOR
--    INVERSOR                   N ── M  TECNICO   (relacionamento MANUTENCAO,
--                                                  com atributos data_servico
--                                                  e relatorio)
--  Tabelas extras (justificadas na documentação):
--    modelo_inversor       -> surgiu da normalização (3FN): modelo -> marca
--    auditoria_manutencao  -> alimentada pelos gatilhos (TRIGGER) de auditoria
-- =============================================================================

DROP DATABASE IF EXISTS ger_equi_solar;
CREATE DATABASE ger_equi_solar
    DEFAULT CHARACTER SET utf8mb4
    DEFAULT COLLATE utf8mb4_0900_ai_ci;   -- acentos e maiúsc./minúsc. ignorados na comparação

USE ger_equi_solar;

-- -----------------------------------------------------------------------------
-- CLIENTE  (entidade forte)
-- telefone guardado só com dígitos (DDD + número) para evitar formatos mistos.
-- -----------------------------------------------------------------------------
CREATE TABLE cliente (
    id_cliente      INT UNSIGNED    NOT NULL AUTO_INCREMENT,
    nome            VARCHAR(120)    NOT NULL,
    telefone        VARCHAR(11)     NOT NULL,
    data_cadastro   DATE            NOT NULL DEFAULT (CURRENT_DATE),
    CONSTRAINT pk_cliente           PRIMARY KEY (id_cliente),
    CONSTRAINT uq_cliente_telefone  UNIQUE (telefone),
    CONSTRAINT ck_cliente_telefone  CHECK (telefone REGEXP '^[0-9]{10,11}$'),
    CONSTRAINT ck_cliente_nome      CHECK (CHAR_LENGTH(TRIM(nome)) >= 3)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- USINA  (entidade FRACA)
-- Não existe sem o cliente dono. A PK é composta pela PK do dono (id_cliente)
-- + a chave parcial (nome_usina). Ex.: dois clientes diferentes podem ter
-- uma usina chamada "Usina Sede", mas o mesmo cliente não pode repetir o nome.
-- ON DELETE CASCADE representa a dependência de existência.
-- -----------------------------------------------------------------------------
CREATE TABLE usina (
    id_cliente              INT UNSIGNED    NOT NULL,
    nome_usina              VARCHAR(80)     NOT NULL,
    cidade                  VARCHAR(80)     NOT NULL,
    uf                      CHAR(2)         NOT NULL,
    potencia_instalada_kwp  DECIMAL(8,2)    NOT NULL,
    CONSTRAINT pk_usina          PRIMARY KEY (id_cliente, nome_usina),
    CONSTRAINT fk_usina_cliente  FOREIGN KEY (id_cliente)
        REFERENCES cliente (id_cliente)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    CONSTRAINT ck_usina_uf       CHECK (uf REGEXP '^[A-Z]{2}$'),
    CONSTRAINT ck_usina_potencia CHECK (potencia_instalada_kwp > 0)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- MODELO_INVERSOR  (resultado da normalização para 3FN)
-- No MER, INVERSOR tinha marca e modelo. Como o modelo determina a marca
-- (modelo -> marca), havia dependência transitiva:
--      numero_serie -> modelo -> marca
-- Separando, cada marca/modelo é cadastrado uma única vez.
-- -----------------------------------------------------------------------------
CREATE TABLE modelo_inversor (
    id_modelo           SMALLINT UNSIGNED NOT NULL AUTO_INCREMENT,
    marca               VARCHAR(50)       NOT NULL,
    modelo              VARCHAR(60)       NOT NULL,
    potencia_nominal_kw DECIMAL(6,2)      NOT NULL,
    fase                VARCHAR(10)       NOT NULL,
    CONSTRAINT pk_modelo_inversor   PRIMARY KEY (id_modelo),
    CONSTRAINT uq_modelo_marca      UNIQUE (marca, modelo),
    CONSTRAINT ck_modelo_potencia   CHECK (potencia_nominal_kw > 0 AND potencia_nominal_kw <= 1000),
    CONSTRAINT ck_modelo_fase       CHECK (fase IN ('MONOFASICO', 'TRIFASICO'))
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- INVERSOR
-- FK composta para USINA (id_cliente, nome_usina) - herança da entidade fraca.
-- Um inversor pertence a exatamente uma usina (participação total).
-- -----------------------------------------------------------------------------
CREATE TABLE inversor (
    numero_serie     VARCHAR(30)       NOT NULL,
    id_modelo        SMALLINT UNSIGNED NOT NULL,
    id_cliente       INT UNSIGNED      NOT NULL,
    nome_usina       VARCHAR(80)       NOT NULL,
    data_instalacao  DATE              NOT NULL,
    status           VARCHAR(15)       NOT NULL DEFAULT 'ATIVO',
    CONSTRAINT pk_inversor          PRIMARY KEY (numero_serie),
    CONSTRAINT fk_inversor_usina    FOREIGN KEY (id_cliente, nome_usina)
        REFERENCES usina (id_cliente, nome_usina)
        ON DELETE CASCADE
        ON UPDATE CASCADE,
    CONSTRAINT fk_inversor_modelo   FOREIGN KEY (id_modelo)
        REFERENCES modelo_inversor (id_modelo)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,
    CONSTRAINT ck_inversor_status   CHECK (status IN ('ATIVO', 'EM_MANUTENCAO', 'DESATIVADO')),
    CONSTRAINT ck_inversor_serie    CHECK (CHAR_LENGTH(numero_serie) >= 6)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- TECNICO
-- -----------------------------------------------------------------------------
CREATE TABLE tecnico (
    id_tecnico     INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    nome           VARCHAR(120)  NOT NULL,
    especialidade  VARCHAR(40)   NOT NULL,
    ativo          BOOLEAN       NOT NULL DEFAULT TRUE,
    CONSTRAINT pk_tecnico               PRIMARY KEY (id_tecnico),
    CONSTRAINT ck_tecnico_especialidade CHECK (especialidade IN
        ('ELETRICA', 'ELETRONICA', 'COMISSIONAMENTO', 'MONITORAMENTO'))
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- MANUTENCAO  (relacionamento N:M entre INVERSOR e TECNICO)
-- Atributos do relacionamento: data_servico, relatorio (+ tipo).
-- Decisão de projeto: chave substituta id_manutencao + UNIQUE na combinação
-- natural (inversor, técnico, data). Assim o mesmo técnico pode voltar ao
-- mesmo inversor em outro dia, mas não duplicar o registro no mesmo dia.
-- ON DELETE RESTRICT: histórico de manutenção NÃO pode sumir em cascata.
-- -----------------------------------------------------------------------------
CREATE TABLE manutencao (
    id_manutencao  INT UNSIGNED  NOT NULL AUTO_INCREMENT,
    numero_serie   VARCHAR(30)   NOT NULL,
    id_tecnico     INT UNSIGNED  NOT NULL,
    data_servico   DATE          NOT NULL,
    tipo           VARCHAR(12)   NOT NULL,
    relatorio      TEXT          NOT NULL,
    CONSTRAINT pk_manutencao          PRIMARY KEY (id_manutencao),
    CONSTRAINT uq_manutencao_natural  UNIQUE (numero_serie, id_tecnico, data_servico),
    CONSTRAINT fk_manutencao_inversor FOREIGN KEY (numero_serie)
        REFERENCES inversor (numero_serie)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,
    CONSTRAINT fk_manutencao_tecnico  FOREIGN KEY (id_tecnico)
        REFERENCES tecnico (id_tecnico)
        ON DELETE RESTRICT
        ON UPDATE CASCADE,
    CONSTRAINT ck_manutencao_tipo     CHECK (tipo IN ('PREVENTIVA', 'CORRETIVA', 'INSPECAO')),
    CONSTRAINT ck_manutencao_relat    CHECK (CHAR_LENGTH(relatorio) >= 10)
) ENGINE = InnoDB;

-- -----------------------------------------------------------------------------
-- AUDITORIA_MANUTENCAO  (preenchida automaticamente por TRIGGER)
-- -----------------------------------------------------------------------------
CREATE TABLE auditoria_manutencao (
    id_auditoria    BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    id_manutencao   INT UNSIGNED    NOT NULL,
    operacao        CHAR(6)         NOT NULL,
    dados_antigos   JSON            NULL,
    dados_novos     JSON            NULL,
    usuario_bd      VARCHAR(100)    NOT NULL,
    data_hora       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_auditoria           PRIMARY KEY (id_auditoria),
    CONSTRAINT ck_auditoria_operacao  CHECK (operacao IN ('INSERT', 'UPDATE', 'DELETE'))
) ENGINE = InnoDB;

-- =============================================================================
-- ALTER TABLE  (evolução do esquema após a criação)
-- Cenário: depois de o sistema entrar em uso, a empresa pediu
--   1) e-mail opcional do cliente para envio de relatórios;
--   2) custo de cada manutenção, que nunca pode ser negativo.
-- =============================================================================
ALTER TABLE cliente
    ADD COLUMN email VARCHAR(120) NULL AFTER telefone,
    ADD CONSTRAINT uq_cliente_email UNIQUE (email),
    ADD CONSTRAINT ck_cliente_email CHECK (email IS NULL OR email LIKE '%_@_%._%');

ALTER TABLE manutencao
    ADD COLUMN custo DECIMAL(10,2) NOT NULL DEFAULT 0.00 AFTER relatorio,
    ADD CONSTRAINT ck_manutencao_custo CHECK (custo >= 0);

-- Conferência rápida da estrutura
SHOW TABLES;
DESCRIBE manutencao;

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 02_dml_insert.sql
-- =============================================================================
--  ARQUIVO: 02_dml_insert.sql  -  Povoamento das tabelas (DML / INSERT)
--  Dados 100% FICTÍCIOS, criados para estudo. Nomes, telefones, e-mails e
--  números de série não correspondem a pessoas ou equipamentos reais.
--  Situações propositais para os exercícios:
--    * clientes 2 e 4 têm uma usina chamada 'Usina Sede' (chave parcial);
--    * cliente 15 é recente e o técnico 8 ainda não atendeu ninguém;
--    * alguns inversores nunca receberam manutenção (LEFT JOIN / NOT EXISTS);
--    * técnico 7 está inativo, mas mantém histórico (por isso não é apagado).
-- =============================================================================

USE ger_equi_solar;

-- Todas as datas respeitam as regras que os gatilhos (06_triggers.sql) vão
-- validar depois: data_instalacao <= data_servico <= data atual.

-- -----------------------------------------------------------------------------
-- MODELO_INVERSOR
-- -----------------------------------------------------------------------------
INSERT INTO modelo_inversor (id_modelo, marca, modelo, potencia_nominal_kw, fase) VALUES
    (1, 'Growatt', 'MIN 5000TL-X', 5.00, 'MONOFASICO'),
    (2, 'Growatt', 'MID 25KTL3-X', 25.00, 'TRIFASICO'),
    (3, 'Fronius', 'Primo 8.2-1', 8.20, 'MONOFASICO'),
    (4, 'Fronius', 'Symo 15.0-3-M', 15.00, 'TRIFASICO'),
    (5, 'SMA', 'Sunny Boy 6.0', 6.00, 'MONOFASICO'),
    (6, 'SMA', 'Sunny Tripower 25000TL', 25.00, 'TRIFASICO'),
    (7, 'WEG', 'SIW300H M050', 5.00, 'MONOFASICO'),
    (8, 'WEG', 'SIW500H ST040', 40.00, 'TRIFASICO'),
    (9, 'Huawei', 'SUN2000-10KTL-M1', 10.00, 'TRIFASICO'),
    (10, 'Huawei', 'SUN2000-75KTL-M1', 75.00, 'TRIFASICO'),
    (11, 'Sungrow', 'SG110CX', 110.00, 'TRIFASICO'),
    (12, 'Deye', 'SUN-8K-G05', 8.00, 'MONOFASICO');

-- -----------------------------------------------------------------------------
-- CLIENTE
-- -----------------------------------------------------------------------------
INSERT INTO cliente (id_cliente, nome, telefone, email, data_cadastro) VALUES
    (1, 'Marcos Vinícius Andrade', '31987452210', 'marcos.andrade@email.com', '2022-03-14'),
    (2, 'Laticínios Serra Azul Ltda', '3732214567', 'manutencao@serraazul.com.br', '2022-05-02'),
    (3, 'Ana Paula Ferreira', '31991238844', NULL, '2022-07-19'),
    (4, 'Supermercado Bom Preço Ltda', '3134456789', 'compras@bompreco.com.br', '2022-09-30'),
    (5, 'Fazenda Santa Clara', '34999871234', 'contato@fazsantaclara.com.br', '2022-11-08'),
    (6, 'Ricardo Oliveira Lima', '11976543321', 'ricardo.lima@email.com', '2023-01-23'),
    (7, 'Clínica Vida Plena', '3133221100', 'adm@vidaplena.med.br', '2023-02-15'),
    (8, 'Juliana Costa Ribeiro', '31988776655', NULL, '2023-04-04'),
    (9, 'Escola Novo Saber', '3138765432', 'diretoria@novosaber.edu.br', '2023-06-12'),
    (10, 'Pousada Recanto das Águas', '35998123456', 'reservas@recantodasaguas.com.br', '2023-08-21'),
    (11, 'Thiago Mendes Souza', '62984561237', 'thiago.souza@email.com', '2023-10-02'),
    (12, 'Metalúrgica Forja Mineira S.A.', '3125558800', 'engenharia@forjamineira.com.br', '2024-01-17'),
    (13, 'Cooperativa AgroVale', '38991112233', 'ti@agrovale.coop.br', '2024-03-09'),
    (14, 'Fernanda Rocha Martins', '21997654321', 'fernanda.martins@email.com', '2024-06-25'),
    (15, 'Hotel Mirante do Lago', '34997001122', 'manutencao@mirantedolago.com.br', '2025-09-10');

-- -----------------------------------------------------------------------------
-- USINA  (entidade fraca: PK = id_cliente + nome_usina)
-- -----------------------------------------------------------------------------
INSERT INTO usina (id_cliente, nome_usina, cidade, uf, potencia_instalada_kwp) VALUES
    (1, 'Residência Pampulha', 'Belo Horizonte', 'MG', 8.80),
    (2, 'Usina Sede', 'Divinópolis', 'MG', 150.00),
    (2, 'Usina Laticínio Filial', 'Formiga', 'MG', 90.00),
    (3, 'Residência Contagem', 'Contagem', 'MG', 6.60),
    (4, 'Usina Sede', 'Belo Horizonte', 'MG', 120.00),
    (4, 'Loja Betim', 'Betim', 'MG', 60.00),
    (5, 'Usina Pivô Central', 'Uberaba', 'MG', 330.00),
    (5, 'Usina Sede da Fazenda', 'Uberaba', 'MG', 30.00),
    (6, 'Residência Moema', 'São Paulo', 'SP', 11.00),
    (7, 'Usina Clínica Centro', 'Belo Horizonte', 'MG', 45.00),
    (8, 'Residência Nova Lima', 'Nova Lima', 'MG', 9.90),
    (9, 'Usina Escola', 'Sete Lagoas', 'MG', 50.00),
    (10, 'Usina Pousada', 'Capitólio', 'MG', 33.00),
    (10, 'Usina Chalés', 'Capitólio', 'MG', 16.50),
    (11, 'Residência Goiânia', 'Goiânia', 'GO', 7.70),
    (12, 'Usina Galpão 1', 'Contagem', 'MG', 250.00),
    (12, 'Usina Galpão 2', 'Contagem', 'MG', 80.00),
    (13, 'Usina Armazém', 'Montes Claros', 'MG', 160.00),
    (13, 'Usina Secador de Grãos', 'Janaúba', 'MG', 100.00),
    (14, 'Residência Barra', 'Rio de Janeiro', 'RJ', 6.60),
    (14, 'Casa de Praia', 'Cabo Frio', 'RJ', 5.50),
    (6, 'Sítio Atibaia', 'Atibaia', 'SP', 12.10),
    (1, 'Sítio Brumadinho', 'Brumadinho', 'MG', 5.50),
    (15, 'Usina Hotel', 'Uberlândia', 'MG', 72.00);

-- -----------------------------------------------------------------------------
-- INVERSOR  (FK composta para USINA)
-- -----------------------------------------------------------------------------
INSERT INTO inversor (numero_serie, id_modelo, id_cliente, nome_usina, data_instalacao, status) VALUES
    ('FRO22224906', 3, 1, 'Residência Pampulha', '2022-04-10', 'ATIVO'),
    ('WEG22435003', 8, 2, 'Usina Sede', '2022-06-20', 'ATIVO'),
    ('WEG22626925', 8, 2, 'Usina Sede', '2022-06-20', 'ATIVO'),
    ('GRW22636685', 2, 2, 'Usina Sede', '2022-06-20', 'ATIVO'),
    ('GRW22778636', 2, 2, 'Usina Sede', '2022-06-20', 'ATIVO'),
    ('SMA23207622', 6, 2, 'Usina Laticínio Filial', '2023-03-15', 'EM_MANUTENCAO'),
    ('SMA23334130', 6, 2, 'Usina Laticínio Filial', '2023-03-15', 'ATIVO'),
    ('FRO23730226', 4, 2, 'Usina Laticínio Filial', '2023-03-15', 'ATIVO'),
    ('FRO23751673', 4, 2, 'Usina Laticínio Filial', '2023-03-15', 'ATIVO'),
    ('SMA22683594', 5, 3, 'Residência Contagem', '2022-08-05', 'ATIVO'),
    ('HWE22541046', 10, 4, 'Usina Sede', '2022-10-28', 'ATIVO'),
    ('GRW22921426', 2, 4, 'Usina Sede', '2022-10-28', 'ATIVO'),
    ('GRW22700381', 2, 4, 'Usina Sede', '2022-10-28', 'DESATIVADO'),
    ('SMA23674421', 6, 4, 'Loja Betim', '2023-07-11', 'ATIVO'),
    ('SMA23983322', 6, 4, 'Loja Betim', '2023-07-11', 'ATIVO'),
    ('HWE23866025', 9, 4, 'Loja Betim', '2023-07-11', 'ATIVO'),
    ('SGW22914295', 11, 5, 'Usina Pivô Central', '2022-12-12', 'ATIVO'),
    ('SGW22905427', 11, 5, 'Usina Pivô Central', '2022-12-12', 'EM_MANUTENCAO'),
    ('HWE22614750', 10, 5, 'Usina Pivô Central', '2022-12-12', 'ATIVO'),
    ('FRO23887507', 4, 5, 'Usina Sede da Fazenda', '2023-02-01', 'ATIVO'),
    ('FRO23910625', 4, 5, 'Usina Sede da Fazenda', '2023-02-01', 'ATIVO'),
    ('HWE23715011', 9, 6, 'Residência Moema', '2023-02-20', 'ATIVO'),
    ('WEG23562521', 8, 7, 'Usina Clínica Centro', '2023-03-22', 'ATIVO'),
    ('WEG23351589', 7, 7, 'Usina Clínica Centro', '2023-03-22', 'ATIVO'),
    ('DEY23102657', 12, 8, 'Residência Nova Lima', '2023-05-08', 'ATIVO'),
    ('SMA23744039', 6, 9, 'Usina Escola', '2023-07-30', 'ATIVO'),
    ('SMA23184644', 6, 9, 'Usina Escola', '2023-07-30', 'ATIVO'),
    ('FRO23216115', 4, 10, 'Usina Pousada', '2023-09-14', 'ATIVO'),
    ('WEG23401193', 7, 10, 'Usina Pousada', '2023-09-14', 'ATIVO'),
    ('WEG23956436', 7, 10, 'Usina Pousada', '2023-09-14', 'ATIVO'),
    ('WEG23202814', 7, 10, 'Usina Pousada', '2023-09-14', 'ATIVO'),
    ('FRO24571497', 3, 10, 'Usina Chalés', '2024-02-05', 'ATIVO'),
    ('FRO24112046', 3, 10, 'Usina Chalés', '2024-02-05', 'ATIVO'),
    ('GRW23954340', 1, 11, 'Residência Goiânia', '2023-11-03', 'ATIVO'),
    ('SGW24818461', 11, 12, 'Usina Galpão 1', '2024-02-26', 'ATIVO'),
    ('HWE24614102', 10, 12, 'Usina Galpão 1', '2024-02-26', 'ATIVO'),
    ('HWE24812390', 10, 12, 'Usina Galpão 1', '2024-02-26', 'ATIVO'),
    ('WEG24429497', 8, 12, 'Usina Galpão 2', '2024-08-19', 'ATIVO'),
    ('WEG24320436', 8, 12, 'Usina Galpão 2', '2024-08-19', 'ATIVO'),
    ('HWE24516512', 10, 13, 'Usina Armazém', '2024-04-15', 'ATIVO'),
    ('HWE24363730', 10, 13, 'Usina Armazém', '2024-04-15', 'ATIVO'),
    ('GRW24464545', 2, 13, 'Usina Armazém', '2024-04-15', 'ATIVO'),
    ('GRW24473960', 2, 13, 'Usina Secador de Grãos', '2024-09-02', 'ATIVO'),
    ('GRW24944246', 2, 13, 'Usina Secador de Grãos', '2024-09-02', 'ATIVO'),
    ('GRW24494625', 2, 13, 'Usina Secador de Grãos', '2024-09-02', 'ATIVO'),
    ('GRW24882206', 2, 13, 'Usina Secador de Grãos', '2024-09-02', 'ATIVO'),
    ('GRW24638535', 1, 14, 'Residência Barra', '2024-07-18', 'ATIVO'),
    ('WEG25768695', 7, 14, 'Casa de Praia', '2025-01-10', 'ATIVO'),
    ('SMA24180027', 5, 6, 'Sítio Atibaia', '2024-10-07', 'ATIVO'),
    ('SMA24858237', 5, 6, 'Sítio Atibaia', '2024-10-07', 'ATIVO'),
    ('DEY25456929', 12, 1, 'Sítio Brumadinho', '2025-03-12', 'ATIVO'),
    ('HWE25194020', 9, 15, 'Usina Hotel', '2025-10-20', 'ATIVO'),
    ('HWE25684529', 9, 15, 'Usina Hotel', '2025-10-20', 'ATIVO'),
    ('FRO25664201', 4, 15, 'Usina Hotel', '2025-10-20', 'ATIVO'),
    ('FRO25406311', 4, 15, 'Usina Hotel', '2025-10-20', 'ATIVO'),
    ('GRW25401572', 2, 15, 'Usina Hotel', '2025-10-20', 'ATIVO');

-- -----------------------------------------------------------------------------
-- TECNICO
-- -----------------------------------------------------------------------------
INSERT INTO tecnico (id_tecnico, nome, especialidade, ativo) VALUES
    (1, 'Carlos Eduardo Pereira', 'ELETRICA', TRUE),
    (2, 'Patrícia Gomes Nunes', 'ELETRONICA', TRUE),
    (3, 'João Victor Almeida', 'COMISSIONAMENTO', TRUE),
    (4, 'Luciana Barbosa Teixeira', 'ELETRICA', TRUE),
    (5, 'Rafael Henrique Dias', 'MONITORAMENTO', TRUE),
    (6, 'Bruno César Moreira', 'ELETRONICA', TRUE),
    (7, 'Sérgio Antunes Prado', 'ELETRICA', FALSE),
    (8, 'Camila Rezende Fonseca', 'COMISSIONAMENTO', TRUE);

-- -----------------------------------------------------------------------------
-- MANUTENCAO  (266 registros, de 2022-04-27 a 2026-11-17)
-- -----------------------------------------------------------------------------
INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo) VALUES
    ('FRO22224906', 5, '2022-04-27', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 150.00),
    ('WEG22435003', 7, '2022-06-26', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 180.00),
    ('GRW22778636', 7, '2022-07-06', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('WEG22626925', 5, '2022-07-09', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 150.00),
    ('SMA22683594', 3, '2022-08-16', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('FRO22224906', 5, '2022-10-13', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 3100.00),
    ('GRW22700381', 3, '2022-10-31', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('GRW22921426', 3, '2022-10-31', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('HWE22541046', 7, '2022-11-08', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 150.00),
    ('SGW22914295', 5, '2022-12-15', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 120.00),
    ('HWE22614750', 7, '2022-12-19', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('GRW22778636', 1, '2022-12-24', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 520.00),
    ('SGW22905427', 5, '2022-12-24', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 0.00),
    ('FRO23887507', 7, '2023-02-14', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 150.00),
    ('FRO23910625', 3, '2023-02-14', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 120.00),
    ('WEG22626925', 6, '2023-03-22', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 600.00),
    ('FRO23751673', 5, '2023-03-23', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 180.00),
    ('FRO23730226', 5, '2023-03-24', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 150.00),
    ('WEG23562521', 7, '2023-03-29', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 0.00),
    ('SMA23207622', 5, '2023-03-31', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('SMA23334130', 5, '2023-04-01', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 180.00),
    ('WEG23351589', 5, '2023-04-04', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 150.00),
    ('WEG22435003', 7, '2023-04-25', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 450.00),
    ('SMA22683594', 6, '2023-05-24', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 1550.00),
    ('GRW22778636', 5, '2023-05-26', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 600.00),
    ('DEY23102657', 5, '2023-05-27', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 120.00),
    ('GRW22921426', 1, '2023-06-07', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('HWE22541046', 3, '2023-07-11', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 180.00),
    ('HWE23866025', 3, '2023-07-15', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 150.00),
    ('SGW22905427', 7, '2023-07-17', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 680.00),
    ('SMA23983322', 3, '2023-07-25', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 180.00),
    ('SMA23674421', 5, '2023-07-30', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 150.00),
    ('SMA23184644', 7, '2023-08-03', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('SMA23744039', 3, '2023-08-08', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 120.00),
    ('SGW22914295', 4, '2023-08-14', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 280.00),
    ('HWE22614750', 3, '2023-09-01', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('FRO22224906', 4, '2023-09-08', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 1550.00),
    ('GRW22700381', 5, '2023-09-12', 'CORRETIVA', 'Inversor em falha de isolamento (ISO fault). Localizado conector MC4 danificado na string 2; substituído.', 2300.00),
    ('WEG23956436', 3, '2023-09-23', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 180.00),
    ('WEG23202814', 5, '2023-09-29', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 120.00),
    ('FRO23216115', 5, '2023-09-30', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('WEG23401193', 7, '2023-09-30', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 0.00),
    ('WEG22626925', 5, '2023-10-09', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 400.00),
    ('WEG22435003', 6, '2023-10-28', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 600.00),
    ('FRO23751673', 7, '2023-11-03', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 600.00),
    ('SMA23334130', 2, '2023-11-03', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 180.00),
    ('WEG23562521', 1, '2023-11-11', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 150.00),
    ('FRO23910625', 1, '2023-11-26', 'CORRETIVA', 'Placa de comunicação Wi-Fi queimada após descarga atmosférica; módulo substituído.', 3100.00),
    ('FRO23730226', 5, '2023-12-13', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 3100.00),
    ('SMA22683594', 3, '2023-12-14', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 450.00),
    ('FRO23887507', 3, '2023-12-20', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 350.00),
    ('HWE22541046', 4, '2023-12-22', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 520.00),
    ('SMA23744039', 6, '2024-01-03', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 450.00),
    ('SMA23674421', 6, '2024-01-15', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 180.00),
    ('GRW22921426', 3, '2024-01-17', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 450.00),
    ('WEG23351589', 2, '2024-01-21', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 350.00),
    ('SMA23207622', 4, '2024-01-30', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 280.00),
    ('SGW22905427', 7, '2024-02-09', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 350.00),
    ('FRO24571497', 3, '2024-02-11', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('GRW22778636', 7, '2024-02-15', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 520.00),
    ('FRO24112046', 5, '2024-02-18', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 150.00),
    ('SGW24818461', 5, '2024-02-29', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 150.00),
    ('HWE24812390', 3, '2024-03-11', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('HWE24614102', 7, '2024-03-17', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 120.00),
    ('FRO23216115', 2, '2024-03-21', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 0.00),
    ('DEY23102657', 6, '2024-03-27', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 350.00),
    ('SGW22914295', 5, '2024-03-28', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 320.00),
    ('SMA23983322', 3, '2024-04-19', 'CORRETIVA', 'Inversor em falha de isolamento (ISO fault). Localizado conector MC4 danificado na string 2; substituído.', 1200.00),
    ('HWE24516512', 7, '2024-04-22', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('FRO22224906', 5, '2024-04-24', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 280.00),
    ('GRW24464545', 7, '2024-04-28', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 0.00),
    ('HWE24363730', 3, '2024-05-01', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('HWE23866025', 3, '2024-05-07', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 2300.00),
    ('FRO23730226', 1, '2024-05-16', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 350.00),
    ('WEG22435003', 4, '2024-05-23', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 680.00),
    ('HWE22541046', 1, '2024-05-25', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 350.00),
    ('WEG23401193', 2, '2024-05-29', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 320.00),
    ('WEG23956436', 4, '2024-05-30', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 600.00),
    ('FRO23887507', 1, '2024-06-11', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 2300.00),
    ('SMA23184644', 6, '2024-06-14', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1200.00),
    ('GRW22700381', 7, '2024-06-26', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 890.00),
    ('WEG22626925', 2, '2024-07-09', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 600.00),
    ('HWE22614750', 7, '2024-07-15', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 890.00),
    ('WEG23202814', 5, '2024-07-15', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 3100.00),
    ('GRW22921426', 4, '2024-07-16', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 320.00),
    ('FRO23751673', 7, '2024-07-23', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 320.00),
    ('SMA23744039', 5, '2024-07-24', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 450.00),
    ('SMA23207622', 7, '2024-08-01', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 2300.00),
    ('GRW22778636', 6, '2024-08-04', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('WEG23562521', 1, '2024-08-05', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 450.00),
    ('GRW24638535', 7, '2024-08-06', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 180.00),
    ('SMA23334130', 4, '2024-08-06', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('FRO23910625', 4, '2024-08-08', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 1550.00),
    ('FRO24112046', 2, '2024-08-12', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 320.00),
    ('GRW24473960', 3, '2024-09-05', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('HWE24614102', 1, '2024-09-06', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 320.00),
    ('GRW24494625', 7, '2024-09-08', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 180.00),
    ('WEG24320436', 7, '2024-09-08', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 150.00),
    ('WEG24429497', 7, '2024-09-08', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('GRW24944246', 3, '2024-09-19', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 0.00),
    ('GRW24882206', 7, '2024-09-21', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 150.00),
    ('SMA23674421', 7, '2024-09-23', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 3100.00),
    ('FRO23216115', 4, '2024-09-24', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 680.00),
    ('SMA23983322', 4, '2024-09-25', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('SGW22914295', 7, '2024-10-03', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 520.00),
    ('SMA22683594', 7, '2024-10-03', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 350.00),
    ('FRO24571497', 4, '2024-10-10', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 680.00),
    ('SMA24180027', 5, '2024-10-16', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 180.00),
    ('WEG23351589', 5, '2024-10-22', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 890.00),
    ('GRW24464545', 1, '2024-10-26', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 450.00),
    ('SGW22905427', 7, '2024-10-26', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 350.00),
    ('SMA24858237', 5, '2024-10-26', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 150.00),
    ('DEY23102657', 2, '2024-11-08', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 180.00),
    ('HWE22541046', 7, '2024-11-15', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 1200.00),
    ('WEG22435003', 3, '2024-11-20', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 450.00),
    ('HWE23866025', 5, '2024-11-21', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 320.00),
    ('SGW24818461', 7, '2024-11-29', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 120.00),
    ('WEG23956436', 3, '2024-12-03', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 680.00),
    ('FRO22224906', 5, '2024-12-24', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 600.00),
    ('WEG23202814', 3, '2024-12-24', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('HWE24812390', 2, '2025-01-18', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 280.00),
    ('SMA23184644', 6, '2025-01-21', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 1550.00),
    ('WEG23401193', 1, '2025-01-26', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 890.00),
    ('WEG25768695', 3, '2025-01-26', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 120.00),
    ('HWE24516512', 4, '2025-02-04', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 680.00),
    ('WEG24320436', 3, '2025-02-07', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 520.00),
    ('GRW22778636', 2, '2025-02-20', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 450.00),
    ('FRO23730226', 2, '2025-02-25', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 320.00),
    ('WEG24429497', 5, '2025-02-27', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 400.00),
    ('HWE24363730', 1, '2025-03-02', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 320.00),
    ('FRO23216115', 2, '2025-03-03', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 320.00),
    ('HWE24614102', 1, '2025-03-03', 'CORRETIVA', 'Placa de comunicação Wi-Fi queimada após descarga atmosférica; módulo substituído.', 2300.00),
    ('GRW22700381', 6, '2025-03-04', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 450.00),
    ('GRW24638535', 5, '2025-03-11', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 600.00),
    ('FRO23887507', 2, '2025-03-14', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 120.00),
    ('SMA23983322', 1, '2025-03-15', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 320.00),
    ('GRW22921426', 3, '2025-03-29', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 400.00),
    ('GRW24494625', 5, '2025-03-29', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 520.00),
    ('DEY25456929', 3, '2025-04-01', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 150.00),
    ('HWE22614750', 3, '2025-04-01', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 400.00),
    ('WEG22626925', 6, '2025-04-12', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 450.00),
    ('GRW24944246', 2, '2025-04-16', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 350.00),
    ('GRW24882206', 4, '2025-04-17', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 400.00),
    ('SMA24180027', 1, '2025-04-19', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 280.00),
    ('FRO23751673', 1, '2025-05-03', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 3100.00),
    ('SGW22914295', 4, '2025-05-04', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 350.00),
    ('SMA23744039', 2, '2025-05-04', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 450.00),
    ('FRO23910625', 6, '2025-05-06', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 450.00),
    ('FRO24112046', 4, '2025-05-09', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 600.00),
    ('GRW24473960', 3, '2025-05-23', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 3100.00),
    ('SMA23674421', 6, '2025-05-23', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('WEG23351589', 2, '2025-05-24', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 280.00),
    ('SMA23207622', 3, '2025-05-28', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 280.00),
    ('SMA23334130', 6, '2025-05-29', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 450.00),
    ('SGW22905427', 4, '2025-06-17', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 600.00),
    ('WEG23562521', 6, '2025-06-23', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 320.00),
    ('HWE23866025', 3, '2025-07-03', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 320.00),
    ('SMA22683594', 3, '2025-07-22', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 350.00),
    ('FRO24571497', 5, '2025-08-03', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('SGW24818461', 5, '2025-08-04', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('SMA23184644', 1, '2025-08-04', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 320.00),
    ('SMA24858237', 6, '2025-08-13', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 280.00),
    ('WEG22435003', 1, '2025-08-13', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 2300.00),
    ('FRO23216115', 6, '2025-08-14', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 320.00),
    ('GRW24464545', 5, '2025-08-23', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 350.00),
    ('GRW22921426', 4, '2025-08-31', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 600.00),
    ('HWE24516512', 1, '2025-09-04', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 450.00),
    ('GRW22700381', 6, '2025-09-07', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 280.00),
    ('FRO22224906', 2, '2025-09-08', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 280.00),
    ('HWE22541046', 3, '2025-09-08', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('DEY23102657', 2, '2025-09-11', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 350.00),
    ('WEG23401193', 6, '2025-09-12', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 450.00),
    ('HWE22614750', 6, '2025-09-28', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 400.00),
    ('WEG23956436', 1, '2025-10-11', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('WEG25768695', 6, '2025-10-21', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 600.00),
    ('FRO23751673', 2, '2025-10-24', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 1550.00),
    ('HWE24812390', 3, '2025-10-26', 'CORRETIVA', 'Placa de comunicação Wi-Fi queimada após descarga atmosférica; módulo substituído.', 450.00),
    ('HWE25194020', 5, '2025-10-27', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 150.00),
    ('HWE25684529', 5, '2025-11-07', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 150.00),
    ('FRO25406311', 5, '2025-11-09', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 0.00),
    ('WEG23202814', 1, '2025-11-10', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 280.00),
    ('HWE24614102', 6, '2025-11-14', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 520.00),
    ('GRW24638535', 3, '2025-11-21', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 400.00),
    ('SMA23744039', 5, '2025-11-24', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 2300.00),
    ('GRW24473960', 1, '2025-11-27', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 400.00),
    ('FRO23730226', 3, '2025-12-04', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 1200.00),
    ('WEG24429497', 1, '2025-12-06', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 280.00),
    ('HWE24363730', 3, '2025-12-08', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 120.00),
    ('SMA23334130', 6, '2025-12-08', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 600.00),
    ('DEY25456929', 4, '2025-12-11', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 280.00),
    ('WEG24320436', 2, '2025-12-13', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 280.00),
    ('SMA23674421', 2, '2025-12-18', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 400.00),
    ('SGW22914295', 1, '2025-12-23', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 600.00),
    ('GRW22778636', 2, '2025-12-25', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 520.00),
    ('SMA24180027', 2, '2025-12-25', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 280.00),
    ('SMA23983322', 6, '2025-12-29', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 890.00),
    ('FRO23887507', 5, '2026-01-20', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('GRW24494625', 3, '2026-01-26', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 600.00),
    ('WEG22626925', 6, '2026-01-29', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 1200.00),
    ('FRO24112046', 1, '2026-02-02', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 1550.00),
    ('FRO23910625', 5, '2026-02-03', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 320.00),
    ('SMA23207622', 1, '2026-02-07', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 400.00),
    ('WEG23562521', 4, '2026-02-07', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 520.00),
    ('GRW22700381', 6, '2026-02-08', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 400.00),
    ('HWE23866025', 2, '2026-02-11', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 280.00),
    ('GRW24944246', 6, '2026-02-19', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 400.00),
    ('GRW24882206', 6, '2026-02-20', 'CORRETIVA', 'Inversor em falha de isolamento (ISO fault). Localizado conector MC4 danificado na string 2; substituído.', 1550.00),
    ('WEG23351589', 4, '2026-02-23', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 280.00),
    ('SMA22683594', 3, '2026-02-24', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 280.00),
    ('SMA24858237', 6, '2026-03-11', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 600.00),
    ('HWE24812390', 3, '2026-04-02', 'INSPECAO', 'Inspeção visual após chuva de granizo; sem danos ao inversor ou aos módulos.', 150.00),
    ('HWE25194020', 4, '2026-04-11', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 400.00),
    ('HWE24614102', 5, '2026-04-14', 'PREVENTIVA', 'Limpeza dos dissipadores e filtros de ar; reaperto dos bornes CA e CC. Sem anomalias.', 400.00),
    ('GRW22921426', 4, '2026-04-25', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 320.00),
    ('SGW22905427', 5, '2026-05-01', 'CORRETIVA', 'Falha de relé de conexão à rede (Relay check fail). Inversor enviado para garantia e substituto instalado.', 680.00),
    ('HWE22541046', 6, '2026-05-05', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 400.00),
    ('SGW24818461', 1, '2026-05-16', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 350.00),
    ('SMA23184644', 5, '2026-05-19', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 1550.00),
    ('FRO23751673', 6, '2026-05-21', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 600.00),
    ('WEG23956436', 2, '2026-05-22', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 1200.00),
    ('HWE24363730', 6, '2026-05-28', 'CORRETIVA', 'Inversor em falha de isolamento (ISO fault). Localizado conector MC4 danificado na string 2; substituído.', 450.00),
    ('WEG22435003', 5, '2026-05-29', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 600.00),
    ('WEG23401193', 2, '2026-06-01', 'INSPECAO', 'Vistoria de rotina solicitada pelo cliente; monitoramento remoto conferido e normal.', 150.00),
    ('HWE24516512', 6, '2026-06-02', 'CORRETIVA', 'Arco elétrico detectado (AFCI). Cabo CC com isolação danificada por roedores; trecho refeito.', 2300.00),
    ('FRO24571497', 1, '2026-06-06', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 280.00),
    ('FRO23730226', 4, '2026-06-07', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 400.00),
    ('SGW22914295', 1, '2026-06-09', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 400.00),
    ('FRO23216115', 3, '2026-06-10', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('WEG23202814', 1, '2026-06-13', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 180.00),
    ('HWE25684529', 6, '2026-06-16', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 890.00),
    ('DEY23102657', 5, '2026-06-18', 'INSPECAO', 'Verificação de queda de geração apontada no app. Causa: sombreamento por árvore do vizinho.', 0.00),
    ('HWE22614750', 1, '2026-06-18', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 520.00),
    ('DEY25456929', 5, '2026-06-25', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 400.00),
    ('SMA23744039', 2, '2026-07-01', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 3100.00),
    ('SMA23983322', 5, '2026-07-02', 'CORRETIVA', 'String 3 sem corrente. Fusível CC queimado na string box; fusível substituído.', 890.00),
    ('SMA24180027', 4, '2026-07-03', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 350.00),
    ('FRO22224906', 6, '2026-07-04', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 520.00),
    ('WEG24429497', 1, '2026-07-04', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 400.00),
    ('WEG22626925', 3, '2026-07-06', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 680.00),
    ('GRW24464545', 2, '2026-07-09', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 350.00),
    ('WEG24320436', 1, '2026-07-11', 'PREVENTIVA', 'Inspeção termográfica do quadro e do inversor; nenhum ponto quente acima de 45 °C.', 280.00),
    ('FRO23910625', 5, '2026-07-12', 'CORRETIVA', 'Inversor em falha de isolamento (ISO fault). Localizado conector MC4 danificado na string 2; substituído.', 450.00),
    ('SMA23674421', 2, '2026-07-26', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 280.00),
    ('FRO25406311', 2, '2026-07-31', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 450.00),
    ('SMA24858237', 2, '2026-08-08', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 600.00),
    ('SMA23207622', 3, '2026-08-14', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 350.00),
    ('WEG25768695', 1, '2026-08-26', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 680.00),
    ('SMA23334130', 1, '2026-09-17', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 600.00),
    ('HWE24614102', 5, '2026-09-24', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 280.00),
    ('GRW24944246', 2, '2026-10-02', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 680.00),
    ('GRW24473960', 3, '2026-10-03', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 600.00),
    ('GRW24882206', 3, '2026-10-04', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 280.00),
    ('GRW22921426', 2, '2026-10-06', 'CORRETIVA', 'Desligamento por sobretensão da rede (Grid OV). Ajustado limite conforme concessionária.', 1550.00),
    ('GRW22778636', 5, '2026-10-10', 'INSPECAO', 'Inspeção para renovação de garantia estendida; fotos e laudo anexados ao chamado.', 0.00),
    ('FRO24112046', 4, '2026-10-12', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 450.00),
    ('GRW24638535', 5, '2026-10-13', 'CORRETIVA', 'Placa de comunicação Wi-Fi queimada após descarga atmosférica; módulo substituído.', 450.00),
    ('HWE24812390', 3, '2026-10-17', 'CORRETIVA', 'Erro de sobretemperatura recorrente. Ventilador interno travado; ventilador trocado e testado.', 2300.00),
    ('HWE23866025', 5, '2026-10-18', 'PREVENTIVA', 'Medição das tensões de string (Voc) comparadas ao projeto; desvio inferior a 2%.', 520.00),
    ('WEG23562521', 3, '2026-10-21', 'CORRETIVA', 'Display apagado e sem comunicação. Fonte auxiliar substituída, equipamento reiniciado.', 890.00),
    ('GRW22700381', 1, '2026-11-07', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 520.00),
    ('FRO24571497', 5, '2026-11-08', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 280.00),
    ('GRW24494625', 4, '2026-11-09', 'PREVENTIVA', 'Verificação de torque nos conectores MC4, medição de isolamento (> 1 MOhm). Equipamento OK.', 320.00),
    ('FRO23751673', 5, '2026-11-10', 'CORRETIVA', 'Placa de comunicação Wi-Fi queimada após descarga atmosférica; módulo substituído.', 450.00),
    ('SMA22683594', 4, '2026-11-12', 'PREVENTIVA', 'Revisão do aterramento e da proteção contra surtos. Parâmetros de rede conferidos.', 600.00),
    ('SGW24818461', 2, '2026-11-17', 'PREVENTIVA', 'Limpeza geral, teste do DPS e do disjuntor de saída. Geração dentro do esperado.', 280.00),
    ('SMA23184644', 1, '2026-11-17', 'PREVENTIVA', 'Atualização de firmware para a versão mais recente e checagem do log de eventos.', 520.00);

-- Conferência: quantidade de linhas por tabela
SELECT 'cliente' AS tabela, COUNT(*) AS linhas FROM cliente
UNION ALL SELECT 'usina', COUNT(*) FROM usina
UNION ALL SELECT 'modelo_inversor', COUNT(*) FROM modelo_inversor
UNION ALL SELECT 'inversor', COUNT(*) FROM inversor
UNION ALL SELECT 'tecnico', COUNT(*) FROM tecnico
UNION ALL SELECT 'manutencao', COUNT(*) FROM manutencao;

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 03_dml_operacoes.sql
-- =============================================================================
--  ARQUIVO: 03_dml_operacoes.sql  -  DML: UPDATE, DELETE e consultas SELECT
--  Pré-requisito: 01_ddl.sql e 02_dml_insert.sql executados.
--  Dica (Workbench): execute bloco a bloco com Ctrl+Enter (cursor na instrução).
-- =============================================================================

USE ger_equi_solar;

-- O Workbench vem com "Safe Updates" ligado: ele bloqueia UPDATE/DELETE cujo
-- WHERE não usa uma coluna de chave. Todos os comandos abaixo filtram pela
-- chave, então funcionam mesmo com o modo seguro ligado.

-- #############################################################################
--  PARTE 1 - UPDATE (sempre com WHERE)
-- #############################################################################

-- 1.1 A cliente Ana Paula (id 3) informou um e-mail para receber relatórios.
UPDATE cliente
   SET email = 'anapaula.ferreira@email.com'
 WHERE id_cliente = 3;

-- 1.2 O inversor SMA23207622 voltou do conserto: muda de EM_MANUTENCAO para ATIVO.
UPDATE inversor
   SET status = 'ATIVO'
 WHERE numero_serie = 'SMA23207622'
   AND status = 'EM_MANUTENCAO';

-- 1.3 Correção de digitação no relatório de uma manutenção específica.
--     (Primeiro conferimos qual é o registro, depois atualizamos.)
SELECT id_manutencao, numero_serie, data_servico, relatorio
  FROM manutencao
 WHERE numero_serie = 'SMA23184644'
   AND data_servico = '2026-11-17';

UPDATE manutencao
   SET relatorio = CONCAT(relatorio, ' Cliente acompanhou o serviço.')
 WHERE numero_serie = 'SMA23184644'
   AND data_servico = '2026-11-17'
   AND id_tecnico   = 1;

-- Conferência
SELECT id_cliente, nome, email FROM cliente WHERE id_cliente = 3;
SELECT numero_serie, status FROM inversor WHERE numero_serie = 'SMA23207622';


-- #############################################################################
--  PARTE 2 - DELETE (sempre com WHERE)
-- #############################################################################

-- 2.1 Um atendente cadastrou um cliente em duplicidade. Inserimos o erro e
--     depois o removemos (o cliente não tem usinas, então nada é afetado).
INSERT INTO cliente (nome, telefone, email)
VALUES ('Marcos V. Andrade (DUPLICADO)', '31900000000', NULL);

DELETE FROM cliente
 WHERE telefone = '31900000000'
   AND nome LIKE '%(DUPLICADO)%';
-- Obs.: telefone é UNIQUE, então este DELETE atinge no máximo 1 linha.

-- 2.2 Manutenção lançada no inversor errado: registramos e apagamos.
INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo)
VALUES ('DEY23102657', 2, '2026-11-18', 'INSPECAO', 'Lançamento indevido - será removido.', 0);

DELETE FROM manutencao
 WHERE numero_serie = 'DEY23102657'
   AND data_servico = '2026-11-18'
   AND id_tecnico   = 2;

-- 2.3 (DEMONSTRAÇÃO DE INTEGRIDADE - vai dar ERRO 1451, e é isso que queremos)
--     O técnico 7 está inativo, mas tem histórico. A FK com ON DELETE RESTRICT
--     impede apagar e perder o histórico. Descomente para ver o erro:
-- DELETE FROM tecnico WHERE id_tecnico = 7;
--     Solução correta: manter o registro e marcá-lo como inativo (já está).


-- #############################################################################
--  PARTE 3 - SELECT
-- #############################################################################

-- 3.1 WHERE + ORDER BY
--     Inversores trifásicos ainda ativos, do mais antigo para o mais novo.
SELECT i.numero_serie,
       m.marca,
       m.modelo,
       m.potencia_nominal_kw,
       i.data_instalacao
  FROM inversor        AS i
  JOIN modelo_inversor AS m ON m.id_modelo = i.id_modelo
 WHERE m.fase   = 'TRIFASICO'
   AND i.status = 'ATIVO'
 ORDER BY i.data_instalacao ASC, m.potencia_nominal_kw DESC;

-- 3.2 JOIN de todas as entidades do MER
--     Histórico das manutenções de 2026: quem atendeu, onde e em qual equipamento.
SELECT ma.data_servico,
       c.nome            AS cliente,
       u.nome_usina,
       u.cidade,
       i.numero_serie,
       CONCAT(mo.marca, ' ', mo.modelo) AS equipamento,
       t.nome            AS tecnico,
       ma.tipo,
       ma.custo
  FROM manutencao      AS ma
  JOIN inversor        AS i  ON i.numero_serie = ma.numero_serie
  JOIN modelo_inversor AS mo ON mo.id_modelo   = i.id_modelo
  JOIN usina           AS u  ON u.id_cliente   = i.id_cliente
                            AND u.nome_usina   = i.nome_usina      -- junção pela PK composta
  JOIN cliente         AS c  ON c.id_cliente   = u.id_cliente
  JOIN tecnico         AS t  ON t.id_tecnico   = ma.id_tecnico
 WHERE ma.data_servico >= '2026-01-01'
 ORDER BY ma.data_servico DESC, c.nome;

-- 3.3 LEFT JOIN: inversores que NUNCA receberam manutenção
SELECT i.numero_serie, i.id_cliente, i.nome_usina, i.data_instalacao
  FROM inversor   AS i
  LEFT JOIN manutencao AS ma ON ma.numero_serie = i.numero_serie
 WHERE ma.id_manutencao IS NULL
 ORDER BY i.data_instalacao;

-- 3.4 Agregação com GROUP BY + HAVING
--     Técnicos com mais de 30 atendimentos, com total faturado e ticket médio.
SELECT t.id_tecnico,
       t.nome,
       COUNT(*)                 AS qtd_atendimentos,
       SUM(ma.custo)            AS total_faturado,
       ROUND(AVG(ma.custo), 2)  AS ticket_medio
  FROM tecnico    AS t
  JOIN manutencao AS ma ON ma.id_tecnico = t.id_tecnico
 GROUP BY t.id_tecnico, t.nome
HAVING COUNT(*) > 30
 ORDER BY qtd_atendimentos DESC;

-- 3.5 GROUP BY + HAVING: marcas cuja média de custo CORRETIVO passa de R$ 1.000
SELECT mo.marca,
       COUNT(*)                AS qtd_corretivas,
       ROUND(AVG(ma.custo), 2) AS custo_medio_corretiva
  FROM manutencao      AS ma
  JOIN inversor        AS i  ON i.numero_serie = ma.numero_serie
  JOIN modelo_inversor AS mo ON mo.id_modelo   = i.id_modelo
 WHERE ma.tipo = 'CORRETIVA'
 GROUP BY mo.marca
HAVING AVG(ma.custo) > 1000
 ORDER BY custo_medio_corretiva DESC;

-- 3.6 Subconsulta escalar no WHERE
--     Clientes que gastaram MAIS que a média de gasto por cliente.
SELECT c.id_cliente, c.nome, SUM(ma.custo) AS total_gasto
  FROM cliente    AS c
  JOIN inversor   AS i  ON i.id_cliente    = c.id_cliente
  JOIN manutencao AS ma ON ma.numero_serie = i.numero_serie
 GROUP BY c.id_cliente, c.nome
HAVING SUM(ma.custo) > (
        SELECT AVG(gasto)
          FROM (SELECT SUM(ma2.custo) AS gasto
                  FROM manutencao AS ma2
                  JOIN inversor   AS i2 ON i2.numero_serie = ma2.numero_serie
                 GROUP BY i2.id_cliente) AS gastos_por_cliente
       )
 ORDER BY total_gasto DESC;

-- 3.7 Subconsulta com NOT EXISTS
--     Inversores ativos que nunca tiveram manutenção CORRETIVA (boa confiabilidade).
SELECT i.numero_serie, mo.marca, mo.modelo
  FROM inversor        AS i
  JOIN modelo_inversor AS mo ON mo.id_modelo = i.id_modelo
 WHERE i.status = 'ATIVO'
   AND NOT EXISTS (SELECT 1
                     FROM manutencao AS ma
                    WHERE ma.numero_serie = i.numero_serie
                      AND ma.tipo = 'CORRETIVA')
 ORDER BY mo.marca, i.numero_serie;

-- 3.8 Subconsulta com IN
--     Técnicos que já atenderam alguma usina em Uberaba.
SELECT t.id_tecnico, t.nome
  FROM tecnico AS t
 WHERE t.id_tecnico IN (SELECT ma.id_tecnico
                          FROM manutencao AS ma
                          JOIN inversor   AS i ON i.numero_serie = ma.numero_serie
                          JOIN usina      AS u ON u.id_cliente = i.id_cliente
                                              AND u.nome_usina = i.nome_usina
                         WHERE u.cidade = 'Uberaba')
 ORDER BY t.nome;

-- 3.9 Subconsulta na cláusula FROM (tabela derivada)
--     Última manutenção de cada inversor e há quantos dias ela ocorreu.
SELECT ult.numero_serie,
       ult.ultima_data,
       DATEDIFF(CURRENT_DATE, ult.ultima_data) AS dias_sem_manutencao
  FROM (SELECT numero_serie, MAX(data_servico) AS ultima_data
          FROM manutencao
         GROUP BY numero_serie) AS ult
 WHERE DATEDIFF(CURRENT_DATE, ult.ultima_data) > 300
 ORDER BY dias_sem_manutencao DESC;

-- 3.10 Contagem por cidade (mostra as usinas da entidade fraca agrupadas)
SELECT u.uf, u.cidade,
       COUNT(*)                      AS qtd_usinas,
       SUM(u.potencia_instalada_kwp) AS kwp_total
  FROM usina AS u
 GROUP BY u.uf, u.cidade
 ORDER BY kwp_total DESC;

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 04_views.sql
-- =============================================================================
--  ARQUIVO: 04_views.sql  -  Visões (VIEW)
-- -----------------------------------------------------------------------------
--  Contexto: a consulta de histórico precisa juntar 6 tabelas (manutencao,
--  inversor, modelo_inversor, usina, cliente e tecnico). Cada tela da
--  aplicação e cada relatório teria que repetir esse JOIN, com risco de erro
--  (ex.: esquecer de juntar USINA pelas DUAS colunas da chave composta).
--  A VIEW guarda essa consulta com um nome. Ela não armazena dados: cada
--  SELECT na view executa a consulta de novo, sobre os dados atuais.
--
--  Vantagens:
--    * reutilização e simplicidade   (SELECT * FROM vw_historico_manutencao)
--    * segurança: dá para conceder acesso à view sem expor as tabelas-base
--    * independência lógica: se a estrutura mudar, ajusta-se só a view
-- =============================================================================

USE ger_equi_solar;

-- -----------------------------------------------------------------------------
-- VIEW 1: histórico completo de manutenções (usada pela aplicação web)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_historico_manutencao AS
SELECT ma.id_manutencao,
       ma.data_servico,
       ma.tipo,
       ma.custo,
       ma.relatorio,
       c.id_cliente,
       c.nome                            AS cliente,
       u.nome_usina,
       u.cidade,
       u.uf,
       i.numero_serie,
       mo.marca,
       mo.modelo,
       t.id_tecnico,
       t.nome                            AS tecnico
  FROM manutencao      AS ma
  JOIN inversor        AS i  ON i.numero_serie = ma.numero_serie
  JOIN modelo_inversor AS mo ON mo.id_modelo   = i.id_modelo
  JOIN usina           AS u  ON u.id_cliente   = i.id_cliente
                            AND u.nome_usina   = i.nome_usina
  JOIN cliente         AS c  ON c.id_cliente   = u.id_cliente
  JOIN tecnico         AS t  ON t.id_tecnico   = ma.id_tecnico;

-- -----------------------------------------------------------------------------
-- VIEW 2: painel por cliente (quantas usinas, inversores, kWp e gasto total)
-- Subconsultas correlacionadas evitam a "multiplicação" de linhas que
-- aconteceria se juntássemos usina e manutencao no mesmo GROUP BY.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_resumo_cliente AS
SELECT c.id_cliente,
       c.nome,
       c.telefone,
       (SELECT COUNT(*)
          FROM usina u WHERE u.id_cliente = c.id_cliente)                  AS qtd_usinas,
       (SELECT COALESCE(SUM(u.potencia_instalada_kwp), 0)
          FROM usina u WHERE u.id_cliente = c.id_cliente)                  AS kwp_total,
       (SELECT COUNT(*)
          FROM inversor i WHERE i.id_cliente = c.id_cliente)               AS qtd_inversores,
       (SELECT COUNT(*)
          FROM manutencao ma
          JOIN inversor i ON i.numero_serie = ma.numero_serie
         WHERE i.id_cliente = c.id_cliente)                                AS qtd_manutencoes,
       (SELECT COALESCE(SUM(ma.custo), 0)
          FROM manutencao ma
          JOIN inversor i ON i.numero_serie = ma.numero_serie
         WHERE i.id_cliente = c.id_cliente)                                AS gasto_total
  FROM cliente AS c;

-- -----------------------------------------------------------------------------
-- VIEW 3: inversores que precisam de visita preventiva
-- Regra de negócio: preventiva a cada 12 meses. Entram na lista os inversores
-- ativos cuja última manutenção (de qualquer tipo) tem mais de 365 dias, ou
-- que nunca foram atendidos.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_inversores_pendentes AS
SELECT i.numero_serie,
       c.nome                         AS cliente,
       c.telefone,
       i.nome_usina,
       u.cidade,
       MAX(ma.data_servico)           AS ultima_manutencao,
       DATEDIFF(CURRENT_DATE, COALESCE(MAX(ma.data_servico), i.data_instalacao))
                                      AS dias_sem_visita
  FROM inversor   AS i
  JOIN usina      AS u  ON u.id_cliente = i.id_cliente AND u.nome_usina = i.nome_usina
  JOIN cliente    AS c  ON c.id_cliente = u.id_cliente
  LEFT JOIN manutencao AS ma ON ma.numero_serie = i.numero_serie
 WHERE i.status = 'ATIVO'
 GROUP BY i.numero_serie, c.nome, c.telefone, i.nome_usina, u.cidade, i.data_instalacao
HAVING dias_sem_visita > 365;

-- -----------------------------------------------------------------------------
-- Uso das views
-- -----------------------------------------------------------------------------
SELECT data_servico, cliente, nome_usina, numero_serie, tecnico, tipo, custo
  FROM vw_historico_manutencao
 WHERE cidade = 'Capitólio'
 ORDER BY data_servico DESC
 LIMIT 10;

SELECT * FROM vw_resumo_cliente ORDER BY gasto_total DESC;

SELECT * FROM vw_inversores_pendentes ORDER BY dias_sem_visita DESC;

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 05_funcoes_procedures.sql
-- =============================================================================
--  ARQUIVO: 05_funcoes_procedures.sql  -  FUNCTION e STORED PROCEDURE
-- -----------------------------------------------------------------------------
--  FUNÇÃO   : devolve UM valor e pode ser usada dentro de SELECT/WHERE.
--  PROCEDURE: executa uma rotina (pode ter vários comandos, transação,
--             parâmetros IN/OUT) e é chamada com CALL.
--  DELIMITER: troca o terminador de ";" para "$$" para que o MySQL não
--             interprete o ";" de dentro do corpo como fim do CREATE.
-- =============================================================================

USE ger_equi_solar;

DROP FUNCTION  IF EXISTS fn_dias_sem_manutencao;
DROP FUNCTION  IF EXISTS fn_gasto_cliente;
DROP PROCEDURE IF EXISTS sp_registrar_manutencao;
DROP PROCEDURE IF EXISTS sp_relatorio_tecnico;

DELIMITER $$

-- -----------------------------------------------------------------------------
-- FUNÇÃO 1: fn_dias_sem_manutencao(numero_serie)
-- Contexto: a equipe de agendamento precisa saber há quantos dias um inversor
-- está sem visita. Se nunca foi atendido, conta a partir da instalação.
-- Retorna NULL se o número de série não existir.
-- READS SQL DATA: a função só lê dados (exigido pelo MySQL com binlog ativo).
-- -----------------------------------------------------------------------------
CREATE FUNCTION fn_dias_sem_manutencao(p_numero_serie VARCHAR(30))
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_referencia DATE;

    SELECT COALESCE(MAX(ma.data_servico), i.data_instalacao)
      INTO v_referencia
      FROM inversor AS i
      LEFT JOIN manutencao AS ma ON ma.numero_serie = i.numero_serie
     WHERE i.numero_serie = p_numero_serie
     GROUP BY i.data_instalacao;

    RETURN DATEDIFF(CURRENT_DATE, v_referencia);   -- NULL se não achou
END$$

-- -----------------------------------------------------------------------------
-- FUNÇÃO 2: fn_gasto_cliente(id_cliente, ano)
-- Contexto: faturamento por cliente em um ano (ano NULL = todos os anos).
-- -----------------------------------------------------------------------------
CREATE FUNCTION fn_gasto_cliente(p_id_cliente INT UNSIGNED, p_ano SMALLINT)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
    DECLARE v_total DECIMAL(12,2);

    SELECT COALESCE(SUM(ma.custo), 0)
      INTO v_total
      FROM manutencao AS ma
      JOIN inversor   AS i ON i.numero_serie = ma.numero_serie
     WHERE i.id_cliente = p_id_cliente
       AND (p_ano IS NULL OR YEAR(ma.data_servico) = p_ano);

    RETURN v_total;
END$$

-- -----------------------------------------------------------------------------
-- PROCEDURE 1: sp_registrar_manutencao
-- Contexto: registrar um atendimento é mais do que um INSERT:
--   1) valida se o técnico está ativo e se o inversor não está desativado;
--   2) insere a manutenção;
--   3) atualiza o status do inversor (CORRETIVA -> volta a ATIVO após o reparo).
-- Tudo dentro de uma TRANSAÇÃO: ou faz os passos todos, ou nenhum.
-- O EXIT HANDLER captura qualquer erro SQL, faz ROLLBACK e repassa o erro
-- (RESIGNAL) para quem chamou (Workbench ou aplicação).
-- -----------------------------------------------------------------------------
CREATE PROCEDURE sp_registrar_manutencao(
    IN  p_numero_serie  VARCHAR(30),
    IN  p_id_tecnico    INT UNSIGNED,
    IN  p_data_servico  DATE,
    IN  p_tipo          VARCHAR(12),
    IN  p_relatorio     TEXT,
    IN  p_custo         DECIMAL(10,2),
    OUT p_id_manutencao INT UNSIGNED
)
BEGIN
    DECLARE v_status_inv  VARCHAR(15);
    DECLARE v_tec_ativo   BOOLEAN;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    -- FOR UPDATE bloqueia a linha do inversor até o fim da transação,
    -- evitando que outra sessão altere o status ao mesmo tempo.
    SELECT status INTO v_status_inv
      FROM inversor
     WHERE numero_serie = p_numero_serie
       FOR UPDATE;

    IF v_status_inv IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inversor não encontrado.';
    ELSEIF v_status_inv = 'DESATIVADO' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Inversor desativado não recebe manutenção.';
    END IF;

    SELECT ativo INTO v_tec_ativo FROM tecnico WHERE id_tecnico = p_id_tecnico;

    IF v_tec_ativo IS NULL OR v_tec_ativo = FALSE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Técnico inexistente ou inativo.';
    END IF;

    INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo)
    VALUES (p_numero_serie, p_id_tecnico, p_data_servico, p_tipo, p_relatorio, p_custo);

    SET p_id_manutencao = LAST_INSERT_ID();

    IF p_tipo = 'CORRETIVA' THEN
        UPDATE inversor SET status = 'ATIVO' WHERE numero_serie = p_numero_serie;
    END IF;

    COMMIT;
END$$

-- -----------------------------------------------------------------------------
-- PROCEDURE 2: sp_relatorio_tecnico
-- Contexto: fechamento mensal - quanto cada técnico produziu em um período.
-- Devolve um result set (pode ser chamado pela aplicação).
-- -----------------------------------------------------------------------------
CREATE PROCEDURE sp_relatorio_tecnico(
    IN p_data_inicio DATE,
    IN p_data_fim    DATE
)
BEGIN
    IF p_data_inicio > p_data_fim THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Data inicial maior que a final.';
    END IF;

    SELECT t.id_tecnico,
           t.nome,
           t.especialidade,
           COUNT(ma.id_manutencao)                          AS atendimentos,
           SUM(ma.tipo = 'PREVENTIVA')                      AS preventivas,
           SUM(ma.tipo = 'CORRETIVA')                       AS corretivas,
           SUM(ma.tipo = 'INSPECAO')                        AS inspecoes,
           COALESCE(SUM(ma.custo), 0)                       AS faturado
      FROM tecnico AS t
      LEFT JOIN manutencao AS ma
             ON ma.id_tecnico = t.id_tecnico
            AND ma.data_servico BETWEEN p_data_inicio AND p_data_fim
     GROUP BY t.id_tecnico, t.nome, t.especialidade
     ORDER BY faturado DESC;
END$$

DELIMITER ;

-- =============================================================================
-- Testes
-- =============================================================================

-- Funções usadas dentro de SELECT
SELECT numero_serie,
       fn_dias_sem_manutencao(numero_serie) AS dias_sem_visita
  FROM inversor
 ORDER BY dias_sem_visita DESC
 LIMIT 10;

SELECT id_cliente, nome,
       fn_gasto_cliente(id_cliente, 2025) AS gasto_2025,
       fn_gasto_cliente(id_cliente, NULL) AS gasto_total
  FROM cliente
 ORDER BY gasto_total DESC;

-- Procedure de relatório
CALL sp_relatorio_tecnico('2026-01-01', '2026-11-30');

-- Procedure de registro (caminho feliz): o inversor SGW22905427 estava
-- EM_MANUTENCAO; após a corretiva ele volta a ATIVO.
CALL sp_registrar_manutencao('SGW22905427', 2, '2026-11-21', 'CORRETIVA',
     'Troca do módulo IGBT da fase B. Testes de carga aprovados.', 2850.00, @novo_id);
SELECT @novo_id AS id_gerado;
SELECT numero_serie, status FROM inversor WHERE numero_serie = 'SGW22905427';

-- Caminho de erro (descomente): técnico 7 é inativo -> erro 45000 + ROLLBACK
-- CALL sp_registrar_manutencao('FRO22224906', 7, '2026-11-21', 'PREVENTIVA',
--      'Teste com técnico inativo.', 300.00, @id_erro);

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 06_triggers.sql
-- =============================================================================
--  ARQUIVO: 06_triggers.sql  -  Gatilhos (TRIGGER)
-- -----------------------------------------------------------------------------
--  Dois usos clássicos:
--   (A) REGRA DE INTEGRIDADE que CHECK não consegue expressar:
--       - data_servico não pode estar no futuro  -> CHECK não aceita CURRENT_DATE
--         (função não determinística);
--       - data_servico não pode ser anterior à instalação do inversor
--         -> CHECK não consegue olhar outra tabela.
--   (B) AUDITORIA: todo INSERT/UPDATE/DELETE em manutencao é registrado em
--       auditoria_manutencao com os valores antigos/novos em JSON, o usuário
--       do banco e a data/hora.
--
--  OLD = linha antes da alteração | NEW = linha depois da alteração
--  Observação: ações em cascata de FK (ON DELETE CASCADE) NÃO disparam
--  gatilhos no MySQL - limitação conhecida do InnoDB.
-- =============================================================================

USE ger_equi_solar;

DROP TRIGGER IF EXISTS trg_manutencao_bi_valida;
DROP TRIGGER IF EXISTS trg_manutencao_bu_valida;
DROP TRIGGER IF EXISTS trg_manutencao_ai_auditoria;
DROP TRIGGER IF EXISTS trg_manutencao_au_auditoria;
DROP TRIGGER IF EXISTS trg_manutencao_ad_auditoria;

DELIMITER $$

-- -----------------------------------------------------------------------------
-- (A) Validação - BEFORE INSERT
-- -----------------------------------------------------------------------------
CREATE TRIGGER trg_manutencao_bi_valida
BEFORE INSERT ON manutencao
FOR EACH ROW
BEGIN
    DECLARE v_instalacao DATE;

    IF NEW.data_servico > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'data_servico não pode ser uma data futura.';
    END IF;

    SELECT data_instalacao INTO v_instalacao
      FROM inversor
     WHERE numero_serie = NEW.numero_serie;

    IF NEW.data_servico < v_instalacao THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'data_servico anterior à instalação do inversor.';
    END IF;

    -- Normalização simples do texto digitado
    SET NEW.relatorio = TRIM(NEW.relatorio);
END$$

-- -----------------------------------------------------------------------------
-- (A) Validação - BEFORE UPDATE (mesma regra ao editar)
-- -----------------------------------------------------------------------------
CREATE TRIGGER trg_manutencao_bu_valida
BEFORE UPDATE ON manutencao
FOR EACH ROW
BEGIN
    DECLARE v_instalacao DATE;

    IF NEW.data_servico > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'data_servico não pode ser uma data futura.';
    END IF;

    SELECT data_instalacao INTO v_instalacao
      FROM inversor
     WHERE numero_serie = NEW.numero_serie;

    IF NEW.data_servico < v_instalacao THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'data_servico anterior à instalação do inversor.';
    END IF;
END$$

-- -----------------------------------------------------------------------------
-- (B) Auditoria - AFTER INSERT / UPDATE / DELETE
-- AFTER: só registra se a operação realmente aconteceu.
-- -----------------------------------------------------------------------------
CREATE TRIGGER trg_manutencao_ai_auditoria
AFTER INSERT ON manutencao
FOR EACH ROW
BEGIN
    INSERT INTO auditoria_manutencao (id_manutencao, operacao, dados_antigos, dados_novos, usuario_bd)
    VALUES (NEW.id_manutencao, 'INSERT', NULL,
            JSON_OBJECT('numero_serie', NEW.numero_serie, 'id_tecnico', NEW.id_tecnico,
                        'data_servico', NEW.data_servico, 'tipo', NEW.tipo,
                        'custo', NEW.custo),
            CURRENT_USER());
END$$

CREATE TRIGGER trg_manutencao_au_auditoria
AFTER UPDATE ON manutencao
FOR EACH ROW
BEGIN
    INSERT INTO auditoria_manutencao (id_manutencao, operacao, dados_antigos, dados_novos, usuario_bd)
    VALUES (NEW.id_manutencao, 'UPDATE',
            JSON_OBJECT('numero_serie', OLD.numero_serie, 'id_tecnico', OLD.id_tecnico,
                        'data_servico', OLD.data_servico, 'tipo', OLD.tipo,
                        'custo', OLD.custo, 'relatorio', OLD.relatorio),
            JSON_OBJECT('numero_serie', NEW.numero_serie, 'id_tecnico', NEW.id_tecnico,
                        'data_servico', NEW.data_servico, 'tipo', NEW.tipo,
                        'custo', NEW.custo, 'relatorio', NEW.relatorio),
            CURRENT_USER());
END$$

CREATE TRIGGER trg_manutencao_ad_auditoria
AFTER DELETE ON manutencao
FOR EACH ROW
BEGIN
    INSERT INTO auditoria_manutencao (id_manutencao, operacao, dados_antigos, dados_novos, usuario_bd)
    VALUES (OLD.id_manutencao, 'DELETE',
            JSON_OBJECT('numero_serie', OLD.numero_serie, 'id_tecnico', OLD.id_tecnico,
                        'data_servico', OLD.data_servico, 'tipo', OLD.tipo,
                        'custo', OLD.custo, 'relatorio', OLD.relatorio),
            NULL,
            CURRENT_USER());
END$$

DELIMITER ;

-- =============================================================================
-- Testes
-- =============================================================================

-- 1) Auditoria de UPDATE: reajuste de 5% numa manutenção específica
UPDATE manutencao
   SET custo = ROUND(custo * 1.05, 2)
 WHERE numero_serie = 'SGW24818461'
   AND data_servico = '2026-11-17'
   AND id_tecnico   = 2;

-- 2) Auditoria de INSERT + DELETE
INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo)
VALUES ('WEG25768695', 5, '2026-11-20', 'INSPECAO', 'Teste do gatilho de auditoria.', 0);

DELETE FROM manutencao
 WHERE numero_serie = 'WEG25768695'
   AND data_servico = '2026-11-20'
   AND id_tecnico   = 5;

SELECT id_auditoria, id_manutencao, operacao,
       dados_antigos ->> '$.custo' AS custo_antigo,
       dados_novos   ->> '$.custo' AS custo_novo,
       usuario_bd, data_hora
  FROM auditoria_manutencao
 ORDER BY id_auditoria;

-- 3) Regra de integridade (descomente - cada um gera erro 45000)
-- Data futura:
-- INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo)
-- VALUES ('FRO22224906', 1, CURRENT_DATE + INTERVAL 10 DAY, 'PREVENTIVA', 'Agendamento indevido.', 300);
-- Antes da instalação (inversor instalado em 2025-10-20):
-- INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo)
-- VALUES ('HWE25194020', 1, '2024-01-01', 'PREVENTIVA', 'Data impossível.', 300);

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 07_indices.sql
-- =============================================================================
--  ARQUIVO: 07_indices.sql  -  Índices + demonstração com EXPLAIN
-- -----------------------------------------------------------------------------
--  O que já existe: o InnoDB cria índice automaticamente para toda PRIMARY
--  KEY, UNIQUE e FOREIGN KEY. Logo, buscas por numero_serie, id_tecnico,
--  (id_cliente, nome_usina) etc. já são indexadas.
--
--  O que NÃO existe: índice em manutencao.data_servico. Só que as consultas
--  mais frequentes do sistema filtram por PERÍODO (relatório mensal,
--  sp_relatorio_tecnico, tela de histórico). Sem índice o MySQL faz
--  "full table scan": lê TODAS as linhas para achar as do período.
--
--  Também criamos índice em usina.cidade (filtro da tela de busca por cidade).
--
--  Custo de um índice: ocupa espaço e deixa INSERT/UPDATE/DELETE um pouco
--  mais lentos (a árvore B+ também precisa ser atualizada). Por isso só se
--  indexa coluna muito usada em WHERE/JOIN/ORDER BY e com boa seletividade.
-- =============================================================================

USE ger_equi_solar;

-- #############################################################################
-- PARTE 1 - Na tabela real
-- #############################################################################

-- ANALYZE TABLE atualiza as estatísticas que o otimizador usa para estimar
-- quantas linhas cada plano vai ler (sem isso, logo após o povoamento, o
-- EXPLAIN pode mostrar estimativas erradas, como rows = 1).
ANALYZE TABLE manutencao;

-- ANTES: type = ALL (varredura completa), key = NULL, rows = todas (~268)
EXPLAIN
SELECT id_manutencao, numero_serie, data_servico, custo
  FROM manutencao
 WHERE data_servico BETWEEN '2026-10-01' AND '2026-10-31';

CREATE INDEX idx_manutencao_data ON manutencao (data_servico);
CREATE INDEX idx_usina_cidade    ON usina (cidade);
ANALYZE TABLE manutencao, usina;

-- DEPOIS: type = range, key = idx_manutencao_data e rows ~ 10
EXPLAIN
SELECT id_manutencao, numero_serie, data_servico, custo
  FROM manutencao
 WHERE data_servico BETWEEN '2026-10-01' AND '2026-10-31';

EXPLAIN
SELECT * FROM usina WHERE cidade = 'Contagem';

SHOW INDEX FROM manutencao;

-- Observação honesta: com ~270 linhas, a diferença de TEMPO é imperceptível;
-- para intervalos grandes (ex.: um ano inteiro) o otimizador pode até preferir
-- o full scan, porque ler 270 linhas em sequência é barato.
-- Para medir o efeito de verdade, a Parte 2 usa uma massa de 300 mil linhas.


-- #############################################################################
-- PARTE 2 - Benchmark com volume (tabela separada, apagada no final)
-- #############################################################################

DROP TABLE IF EXISTS manutencao_benchmark;
CREATE TABLE manutencao_benchmark (
    id            INT UNSIGNED  NOT NULL AUTO_INCREMENT PRIMARY KEY,
    numero_serie  VARCHAR(30)   NOT NULL,
    data_servico  DATE          NOT NULL,
    tipo          VARCHAR(12)   NOT NULL,
    custo         DECIMAL(10,2) NOT NULL
) ENGINE = InnoDB;

-- Gera 300.000 linhas com datas espalhadas em ~10 anos usando CTE recursiva.
SET SESSION cte_max_recursion_depth = 300000;

INSERT INTO manutencao_benchmark (numero_serie, data_servico, tipo, custo)
WITH RECURSIVE seq (n) AS (
    SELECT 1
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 300000
)
SELECT CONCAT('BENCH', LPAD(n MOD 5000, 6, '0')),
       DATE('2017-01-01') + INTERVAL (n * 7919 MOD 3650) DAY,
       ELT(1 + n MOD 3, 'PREVENTIVA', 'CORRETIVA', 'INSPECAO'),
       ROUND(100 + (n * 31 MOD 3000), 2)
  FROM seq;

ANALYZE TABLE manutencao_benchmark;

-- SEM índice: EXPLAIN ANALYZE executa e mostra o tempo real de cada etapa.
-- Procure por "Table scan on manutencao_benchmark" e o tempo (actual time).
EXPLAIN ANALYZE
SELECT COUNT(*), SUM(custo)
  FROM manutencao_benchmark
 WHERE data_servico BETWEEN '2024-03-01' AND '2024-03-31';

CREATE INDEX idx_bench_data ON manutencao_benchmark (data_servico);

-- COM índice: agora aparece "Index range scan ... using idx_bench_data"
-- e o número de linhas lidas cai de 300 mil para alguns milhares.
EXPLAIN ANALYZE
SELECT COUNT(*), SUM(custo)
  FROM manutencao_benchmark
 WHERE data_servico BETWEEN '2024-03-01' AND '2024-03-31';

-- Armadilha: função aplicada sobre a coluna impede a busca por faixa (range).
-- O MySQL precisa calcular YEAR() de TODAS as linhas (type = index/ALL,
-- rows ~ 300 mil). Compare o plano:
EXPLAIN
SELECT COUNT(*) FROM manutencao_benchmark WHERE YEAR(data_servico) = 2024;
-- Forma "sargável" (usa o índice):
EXPLAIN
SELECT COUNT(*) FROM manutencao_benchmark
 WHERE data_servico >= '2024-01-01' AND data_servico < '2025-01-01';

-- Limpeza do benchmark
DROP TABLE manutencao_benchmark;

-- >>>>>>>>>>>>>>>>>>>>>>>>>>>>>> 08_transacoes.sql
-- =============================================================================
--  ARQUIVO: 08_transacoes.sql  -  Transações (START TRANSACTION/COMMIT/ROLLBACK)
-- -----------------------------------------------------------------------------
--  Por padrão o MySQL está em AUTOCOMMIT: cada comando é uma transação
--  sozinho. START TRANSACTION abre uma transação explícita que só termina com
--  COMMIT (grava tudo) ou ROLLBACK (desfaz tudo).
--
--  Propriedades ACID (garantidas pelo InnoDB):
--   A - Atomicidade : os passos são "tudo ou nada". (undo log)
--   C - Consistência: o banco sai de um estado válido para outro válido;
--                     PK, FK, CHECK e gatilhos continuam sendo verificados.
--   I - Isolamento  : outras sessões não enxergam as alterações antes do
--                     COMMIT (nível padrão REPEATABLE READ, com MVCC e
--                     bloqueios de linha).
--   D - Durabilidade: após o COMMIT, os dados sobrevivem a queda de energia
--                     ou reinício do servidor. (redo log gravado em disco)
--
--  IMPORTANTE no Workbench: execute este arquivo BLOCO A BLOCO (Ctrl+Enter)
--  para enxergar o estado no meio da transação.
-- =============================================================================

USE ger_equi_solar;

SELECT @@autocommit AS autocommit, @@transaction_isolation AS isolamento;

-- #############################################################################
-- CENÁRIO 1 - COMMIT: troca de um inversor queimado
-- -----------------------------------------------------------------------------
-- O inversor SMA23334130 (Laticínios Serra Azul, Usina Laticínio Filial)
-- queimou e foi substituído por um novo. São TRÊS operações que precisam
-- acontecer juntas. Se só uma delas fosse gravada, teríamos inconsistência
-- (ex.: inversor novo cadastrado, mas o velho ainda "ATIVO" - potência
-- contada em dobro nos relatórios).
-- #############################################################################

START TRANSACTION;

    -- 1) desativa o equipamento antigo
    UPDATE inversor
       SET status = 'DESATIVADO'
     WHERE numero_serie = 'SMA23334130';

    -- 2) cadastra o substituto na mesma usina
    INSERT INTO inversor (numero_serie, id_modelo, id_cliente, nome_usina, data_instalacao, status)
    VALUES ('SMA26100001', 6, 2, 'Usina Laticínio Filial', '2026-11-24', 'ATIVO');

    -- 3) registra o serviço de troca (com custo) no equipamento novo
    INSERT INTO manutencao (numero_serie, id_tecnico, data_servico, tipo, relatorio, custo)
    VALUES ('SMA26100001', 3, '2026-11-24', 'INSPECAO',
            'Comissionamento do inversor substituto do SMA23334130 (queimado por surto).', 950.00);

    -- Dentro da transação, ESTA sessão já vê as mudanças.
    -- Abra outra aba de conexão no Workbench e rode o SELECT abaixo:
    -- ela ainda NÃO vê o inversor novo (Isolamento).
    SELECT numero_serie, status FROM inversor
     WHERE nome_usina = 'Usina Laticínio Filial' AND id_cliente = 2;

COMMIT;   -- a partir daqui, as 3 alterações são permanentes (Durabilidade)


-- #############################################################################
-- CENÁRIO 2 - ROLLBACK: reajuste feito por engano
-- -----------------------------------------------------------------------------
-- Um usuário aplicou reajuste de 8% em todas as manutenções de 2026, mas o
-- reajuste deveria valer só para 2027. Como estava dentro de uma transação,
-- basta ROLLBACK.
-- #############################################################################

SELECT SUM(custo) AS total_2026_antes
  FROM manutencao
 WHERE data_servico >= '2026-01-01' AND data_servico < '2027-01-01';

START TRANSACTION;

    UPDATE manutencao
       SET custo = ROUND(custo * 1.08, 2)
     WHERE data_servico >= '2026-01-01'
       AND data_servico <  '2027-01-01'
       AND id_manutencao > 0;            -- satisfaz o "Safe Updates" do Workbench

    SELECT SUM(custo) AS total_2026_durante   -- valor reajustado (só nesta sessão)
      FROM manutencao
     WHERE data_servico >= '2026-01-01' AND data_servico < '2027-01-01';

ROLLBACK; -- desfaz TODAS as linhas alteradas (Atomicidade)

SELECT SUM(custo) AS total_2026_depois      -- igual ao "antes"
  FROM manutencao
 WHERE data_servico >= '2026-01-01' AND data_servico < '2027-01-01';


-- #############################################################################
-- CENÁRIO 3 - ROLLBACK após erro (Consistência)
-- -----------------------------------------------------------------------------
-- Cadastro de usina + inversor para o cliente 11. O segundo INSERT viola a
-- FK (modelo 99 não existe). Sem transação, a usina ficaria cadastrada sem
-- inversor. Com transação, desfazemos o que já tinha sido feito.
--
-- Como um erro interrompe a execução do script, a demonstração está dentro
-- de um procedimento temporário com EXIT HANDLER: ao detectar o erro ele
-- faz ROLLBACK sozinho - exatamente o que a aplicação faz no bloco except.
-- #############################################################################

DROP PROCEDURE IF EXISTS sp_demo_rollback;
DELIMITER $$
CREATE PROCEDURE sp_demo_rollback()
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SELECT 'Erro detectado: ROLLBACK executado, usina NÃO foi gravada.' AS resultado;
    END;

    START TRANSACTION;

        INSERT INTO usina (id_cliente, nome_usina, cidade, uf, potencia_instalada_kwp)
        VALUES (11, 'Usina Chácara', 'Anápolis', 'GO', 10.00);

        -- ERRO PROPOSITAL: id_modelo 99 não existe -> Error 1452 (FK)
        INSERT INTO inversor (numero_serie, id_modelo, id_cliente, nome_usina, data_instalacao)
        VALUES ('XXX26000001', 99, 11, 'Usina Chácara', '2026-11-25');

    COMMIT;
    SELECT 'Tudo gravado.' AS resultado;
END$$
DELIMITER ;

CALL sp_demo_rollback();
DROP PROCEDURE sp_demo_rollback;

-- Conferência: só a usina antiga do cliente 11 existe ('Residência Goiânia')
SELECT * FROM usina WHERE id_cliente = 11;

-- Versão manual (para fazer ao vivo na apresentação, linha a linha):
-- START TRANSACTION;
-- INSERT INTO usina (id_cliente, nome_usina, cidade, uf, potencia_instalada_kwp)
-- VALUES (11, 'Usina Chácara', 'Anápolis', 'GO', 10.00);
-- INSERT INTO inversor (numero_serie, id_modelo, id_cliente, nome_usina, data_instalacao)
-- VALUES ('XXX26000001', 99, 11, 'Usina Chácara', '2026-11-25');   -- Error 1452
-- SELECT * FROM usina WHERE id_cliente = 11;   -- a 'Usina Chácara' aparece (ainda não confirmada)
-- ROLLBACK;
-- SELECT * FROM usina WHERE id_cliente = 11;   -- sumiu


-- #############################################################################
-- EXTRA - SAVEPOINT: desfazer só parte da transação
-- #############################################################################
START TRANSACTION;

    UPDATE tecnico SET especialidade = 'ELETRONICA' WHERE id_tecnico = 8;
    SAVEPOINT apos_tecnico;

    UPDATE cliente SET telefone = '00000000000' WHERE id_cliente = 1;  -- engano
    ROLLBACK TO SAVEPOINT apos_tecnico;   -- desfaz só o telefone

COMMIT;  -- grava a especialidade do técnico 8

SELECT id_tecnico, nome, especialidade FROM tecnico WHERE id_tecnico = 8;
SELECT id_cliente, nome, telefone      FROM cliente WHERE id_cliente = 1;
