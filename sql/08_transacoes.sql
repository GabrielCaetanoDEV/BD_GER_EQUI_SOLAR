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
