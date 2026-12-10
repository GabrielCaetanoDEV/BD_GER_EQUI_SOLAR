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
