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
