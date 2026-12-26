SELECT * FROM zepto.orders;

SELECT COUNT(DISTINCT order_id) AS delivered_orders
FROM orders
WHERE status = 'DELIVERED'
  AND customer_id <> 'C_TEST_QA'
  AND UPPER(is_test) IN ('0', 'FALSE');
  
  select count(*) from orders;