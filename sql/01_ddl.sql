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
