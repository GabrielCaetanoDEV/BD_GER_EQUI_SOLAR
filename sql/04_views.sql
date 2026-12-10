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
