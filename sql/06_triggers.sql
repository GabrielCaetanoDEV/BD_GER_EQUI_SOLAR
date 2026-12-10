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
