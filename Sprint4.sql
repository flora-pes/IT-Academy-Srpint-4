--- NIVEL 1

---Ejercicio 1: Consulta sobre Tabla no Optimizada (Diagnóstico)


SELECT *
FROM `sprint3-analytics-floraporto.sprint3_silver.transactions_clean` AS tc
JOIN `sprint3-analytics-floraporto.sprint3_silver.companies_clean` AS cc
  ON tc.business_id = cc.company_id
WHERE tc.timestamp = '2022-03-12' AND cc.country = "Germany";

--- Ejercicio 2: Re-arquitectura y Optimización del Almacenamiento (Partition & Cluster)


CREATE OR REPLACE TABLE `sprint3-analytics-floraporto.sprint3_silver.transactions_recent`
AS
SELECT
  * EXCEPT (timestamp),
  TIMESTAMP_SUB(
    CURRENT_TIMESTAMP(),
    INTERVAL CAST(RAND() * 50 AS INT64) DAY) AS timestamp
FROM `sprint3-analytics-floraporto.sprint3_silver.transactions_clean` AS tc;

CREATE OR REPLACE TABLE `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized`
  PARTITION BY date(timestamp)
  CLUSTER BY business_id
AS
SELECT *
FROM `sprint3-analytics-floraporto.sprint3_silver.transactions_recent` AS tr;


---  Ejercicio 3: La Prueba del Algodón (Benchmark)



SELECT *
FROM `sprint3-analytics-floraporto.sprint3_silver.transactions_recent` AS tr
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY);

SELECT *
FROM
  `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized` AS fto
WHERE timestamp >= TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL 30 DAY);


--- Ejercicio 4: Smart Caching (Vistas Materializadas)


CREATE MATERIALIZED VIEW `sprint3-analytics-floraporto.sprint3_gold.mv_daily_sales`
AS
SELECT
  DATE(timestamp) AS fecha,
  SUM(amount) AS Total_ventas
FROM
  `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized` AS fto
WHERE declined = 0
GROUP BY fecha;

SELECT fecha, ROUND(Total_ventas, 2) AS Total_ventas
FROM `sprint3-analytics-floraporto.sprint3_gold.mv_daily_sales` AS mvds;

--- Nivel 2: SQL Analítico Avanzado


--- Ejercicio 1: Perfilado de Clientes VIP (Métricas Agregadas con CTEs)


WITH
  VIP_Stats AS (
    SELECT
      fto.user_id,
      ROUND(SUM(fto.amount), 2) AS total_gastat,
      COUNT(fto.transaction_id) AS num_compras,
      ROUND(AVG(fto.amount), 2) AS ticket_medio,
      MAX(fto.amount) AS max_compra
    FROM
      `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized`
        AS fto
    WHERE fto.declined = 0
    GROUP BY fto.user_id
    HAVING total_gastat > 500
  )
SELECT
  vs.user_id,
  CONCAT(uc.name, ' ', uc.surname) AS nombre_completo,
  uc.email,
  vs.num_compras,
  vs.total_gastat,
  vs.ticket_medio,
  vs.max_compra,
FROM VIP_Stats AS vs
JOIN `sprint3-analytics-floraporto.sprint3_silver.users_combined` AS uc
  ON vs.user_id = uc.user_id
ORDER BY vs.total_gastat DESC;



--- Ejercicio 2: Análisis de Tendencias (Window Functions sobre Vistas)


SELECT
  fecha,
  ROUND(Total_ventas, 2) AS Ventas_Hoy,
  ROUND(LAG(Total_ventas) OVER (ORDER BY fecha ASC), 2) AS Ventas_Ayer,
  ROUND(
    SAFE_DIVIDE(
      Total_ventas - LAG(Total_ventas) OVER (ORDER BY fecha ASC),
      LAG(Total_ventas) OVER (ORDER BY fecha ASC))
      * 100,
    2) AS Diff_Percentual
FROM `sprint3-analytics-floraporto.sprint3_gold.mv_daily_sales` AS mvds
ORDER BY fecha ASC;



--- Ejercicio 3: Totales Acumulados (Running Totales sobre Vistas)


SELECT
  fecha AS Fecha,
  ROUND(Total_ventas, 2) AS Ventas_del_dia,
  ROUND(
    SUM(Total_ventas)
      OVER (
        PARTITION BY EXTRACT(YEAR FROM fecha)
        ORDER BY fecha ASC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
      ),
    2) AS Ventas_Acumuladas_YTD
FROM `sprint3-analytics-floraporto.sprint3_gold.mv_daily_sales` AS mvds
ORDER BY fecha ASC;



--- Ejercicio 4: Fidelización y Valor del Cliente (Filtraje Avanzado)


WITH
  primeras_tres_compras AS (
    SELECT
      fto.user_id,
      fto.timestamp,
      fto.amount,
      ROW_NUMBER()
        OVER (PARTITION BY user_id ORDER BY timestamp ASC)
        AS cantidad_compras
    FROM
      `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized`
        AS fto
    WHERE declined = 0
    QUALIFY cantidad_compras <= 3
  ),
  info_tres_compras AS (
    SELECT
      ptc.user_id,
      ROUND(AVG(ptc.amount), 2) AS media_gastos,
      MAX(CASE WHEN cantidad_compras = 3 THEN timestamp END) AS fecha_compra3,
      MAX(CASE WHEN cantidad_compras = 3 THEN amount END) AS importe_compra3
    FROM primeras_tres_compras AS ptc
    GROUP BY ptc.user_id
    HAVING COUNT(*) = 3
  )
SELECT
  itc.user_id,
  CONCAT(uc.name, ' ', uc.surname) AS nombre_completo,
  uc.email,
  itc.fecha_compra3,
  itc.importe_compra3,
  itc.media_gastos
FROM info_tres_compras AS itc
JOIN `sprint3-analytics-floraporto.sprint3_silver.users_combined` AS uc
  ON itc.user_id = uc.user_id
ORDER BY itc.media_gastos DESC;



--- Nivel 3: Analytics Engineering (Arrays & Automatización)


--- Ejercicio 1: Desanimiento y Allanamiento de Datos (Unnesting)



CREATE OR REPLACE TABLE `sprint3-analytics-floraporto.sprint3_gold.dim_transactions_flat`
AS
SELECT
  fto.transaction_id,
  fto.timestamp,
  fto.amount AS total_ticket,
  pc.product_id AS product_sku,
  pc.name AS product_name,
  pc.price AS product_price
FROM
  `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized` AS fto
CROSS JOIN UNNEST(fto.product_ids) AS prod_id
JOIN `sprint3-analytics-floraporto.sprint3_silver.products_clean` AS pc
  ON prod_id = pc.product_id
WHERE declined = 0
ORDER BY fto.transaction_id;

--- Ejercicio 2: El Ranking de Ventas (Agregación Simple)



SELECT
  product_name,
  COUNT(transaction_id) AS unidades_vendidas
FROM `sprint3-analytics-floraporto.sprint3_gold.dim_transactions_flat`
GROUP BY product_name
ORDER BY unidades_vendidas DESC
LIMIT 5;


SELECT
product.sku,
  product_name,
  COUNT(transaction_id) AS unidades_vendidas
FROM `sprint3-analytics-floraporto.sprint3_gold.dim_transactions_flat`
GROUP BY product.sku,product_name
ORDER BY unidades_vendidas DESC
LIMIT 5;



--- Ejercicio 3: Automatización del Pipeline y Visualización



CREATE OR REPLACE FUNCTION `sprint3-analytics-floraporto.sprint3_gold.calculate_tax`(amount FLOAT64)
RETURNS FLOAT64
AS (
  ROUND(amount * 1.21, 2)
);

CREATE OR REPLACE TABLE `sprint3-analytics-floraporto.sprint3_gold.dim_transactions_flat` AS
SELECT
  fto.transaction_id,
  fto.timestamp,
  fto.amount AS total_ticket,
  pc.product_id AS product_sku,
  pc.name AS product_name,
  pc.price AS product_unit_price,
  `sprint3-analytics-floraporto.sprint3_gold.calculate_tax`(pc.price) AS product_price_tax_inc
FROM `sprint3-analytics-floraporto.sprint3_gold.fact_transactions_optimized` AS fto
CROSS JOIN UNNEST(fto.product_ids) AS pid
JOIN `sprint3-analytics-floraporto.sprint3_silver.products_clean` AS pc
  ON pid = pc.product_id
WHERE fto.declined = 0;

