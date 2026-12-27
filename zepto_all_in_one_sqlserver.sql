-- All 12 answers in one result (SQL Server / T-SQL syntax). Q6 and Q7 are partial.
WITH parsed AS (
  SELECT o.*,
         DATEADD(MINUTE, CASE WHEN source_system = 'legacy_pos' THEN 330 ELSE 0 END,
                 CONVERT(DATETIME2, REPLACE(REPLACE(created_at,'T',' '),'Z',''))) AS ts_ist
  FROM orders o
),
ranked AS (
  SELECT p.*, ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY source_system) AS rn
  FROM parsed p
  WHERE LOWER(CAST(is_test AS VARCHAR(5))) IN ('false','0') AND customer_id <> 'C_TEST_QA'
),
clean AS (SELECT * FROM ranked WHERE rn = 1),
refunds AS (
  SELECT REPLACE(order_id,'-R','') AS order_id, SUM(-gmv) AS refund
  FROM clean WHERE status = 'REFUNDED' GROUP BY REPLACE(order_id,'-R','')
),
delivered AS (
  SELECT c.*, COALESCE(r.refund,0) AS refund,
         CASE WHEN DATEPART(HOUR, c.ts_ist) < 4 THEN 'Night' ELSE 'Day' END AS seg
  FROM clean c LEFT JOIN refunds r ON r.order_id = c.order_id
  WHERE c.status = 'DELIVERED'
),
since_launch AS (SELECT * FROM delivered WHERE ts_ist >= CONVERT(DATETIME2, '2026-09-28')), per_group AS (
  SELECT e.experiment_group, COUNT(s.order_id) * 1e0 / COUNT(DISTINCT e.customer_id) AS per_user
  FROM experiment_assignment e
  LEFT JOIN since_launch s ON s.customer_id = e.customer_id AND s.seg = 'Night'
  GROUP BY e.experiment_group
)
SELECT 'Q01' AS question, 'delivered orders' AS item, CAST(COUNT(*) AS DECIMAL(18,4)) AS answer FROM delivered
UNION ALL
SELECT 'Q02' AS question, st.city AS item, CAST(SUM(gmv-refund) AS DECIMAL(18,4)) AS answer FROM since_launch JOIN stores st ON st.store_id = since_launch.store_id GROUP BY st.city
UNION ALL
SELECT 'Q03' AS question, 'night share %' AS item, CAST(100.0*AVG(CASE WHEN seg='Night' THEN 1.0 ELSE 0 END) AS DECIMAL(18,4)) AS answer FROM since_launch
UNION ALL
SELECT 'Q04' AS question, seg AS item, CAST(AVG(gmv) AS DECIMAL(18,4)) AS answer FROM since_launch GROUP BY seg
UNION ALL
SELECT 'Q05' AS question, seg AS item, CAST(100.0*AVG(CASE WHEN delivered_minutes<=promised_minutes THEN 1.0 ELSE 0 END) AS DECIMAL(18,4)) AS answer FROM since_launch GROUP BY seg
UNION ALL
SELECT 'Q06 partial' AS question, s.seg AS item, CAST(AVG(s.delivery_fee - s.discount - k.rider_cost_per_order) AS DECIMAL(18,4)) AS answer FROM since_launch s JOIN cost_rider_by_hour k ON k.[hour] = DATEPART(HOUR, s.ts_ist) GROUP BY s.seg
UNION ALL
SELECT 'Q07 partial' AS question, st.city AS item, CAST(AVG(s.delivery_fee - s.discount - k.rider_cost_per_order) AS DECIMAL(18,4)) AS answer FROM since_launch s JOIN cost_rider_by_hour k ON k.[hour] = DATEPART(HOUR, s.ts_ist) JOIN stores st ON st.store_id=s.store_id WHERE s.seg='Night' GROUP BY st.city
UNION ALL
SELECT 'Q08' AS question, 'night repeat %' AS item, CAST(100.0*AVG(CASE WHEN n>=2 THEN 1.0 ELSE 0 END) AS DECIMAL(18,4)) AS answer FROM (SELECT customer_id, COUNT(*) AS n FROM since_launch WHERE seg='Night' GROUP BY customer_id) x
UNION ALL
SELECT 'Q09' AS question, seg AS item, CAST(100.0*SUM(refund)/SUM(gmv) AS DECIMAL(18,4)) AS answer FROM since_launch GROUP BY seg
UNION ALL
SELECT 'Q10' AS question, 'duplicate rows' AS item, CAST(COUNT(*)-COUNT(DISTINCT order_id) AS DECIMAL(18,4)) AS answer FROM orders
UNION ALL
SELECT 'Q11' AS question, 'UTC rows' AS item, CAST(COUNT(*) AS DECIMAL(18,4)) AS answer FROM orders WHERE CAST(created_at AS VARCHAR(40)) LIKE '%Z'
UNION ALL
SELECT 'Q12' AS question, experiment_group AS item, CAST(per_user AS DECIMAL(18,4)) AS answer FROM per_group
UNION ALL
SELECT 'Q12' AS question, 'lift %' AS item, CAST(100.0*(MAX(CASE WHEN experiment_group='free_delivery' THEN per_user END)/MAX(CASE WHEN experiment_group='control' THEN per_user END)-1) AS DECIMAL(18,4)) AS answer FROM per_group
ORDER BY question, item;
