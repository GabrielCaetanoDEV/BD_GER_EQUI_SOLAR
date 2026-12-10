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
