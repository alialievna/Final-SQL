CREATE DATABASE Customers_transactions;

UPDATE customers SET Gender = NULL WHERE Gender = '';
UPDATE customers SET Age = NULL WHERE Age = '';

ALTER TABLE customers MODIFY AGE INT NULL;

SELECT * FROM transactions;
SELECT * FROM customers;

CREATE TABLE transactions(
date DATE,
Id_check INT,
ID_client INT,
Count_products DECIMAL(10,3),
Sum_payment DECIMAL(10,2));


LOAD DATA LOCAL INFILE '/Users/alikhuazkhan/transactions_info.csv'
INTO TABLE transactions
FIELDS TERMINATED BY ','
LINES TERMINATED BY '\n'
IGNORE 1 LINES;

SHOW VARIABLES LIKE 'secure_file_priv';


#1
WITH tx AS (
  SELECT
      t.ID_client,
      t.date,
      t.Sum_payment
  FROM transactions t
  WHERE t.date >= '2015-06-01' AND t.date < '2016-06-01'
),
client_month AS (
  SELECT
      ID_client,
      date,
      COUNT(*) AS operations_m,
      SUM(Sum_payment) AS amt_m
  FROM tx
  GROUP BY ID_client, date
),
per_client AS (
  SELECT
      ID_client,
      COUNT(DISTINCT date) AS months_active,
      SUM(operations_m) AS operations_year,
      SUM(amt_m) AS amt_year,
      SUM(amt_m) / NULLIF(SUM(operations_m),0) AS avg_check_year,     
      SUM(amt_m) / 12 AS avg_amount_per_month 
  FROM client_month
  GROUP BY ID_client
)
SELECT
    ID_client,
    ROUND(avg_check_year,2) AS avg_check,
    ROUND(avg_amount_per_month,2) AS avg_month_amount,
    operations_year AS operations_count_year
FROM per_client
WHERE months_active = 12
ORDER BY ID_client;

#2.1
WITH params AS(
	SELECT t.date, t.ID_client, t.Sum_payment
    FROM transactions t
),
m AS(
	SELECT 
		date,
        COUNT(*) AS operations_m,
        SUM(Sum_payment) AS amt_m,
        COUNT(DISTINCT ID_client) AS clients_m,
        AVG(Sum_payment) AS avg_check_m,
        COUNT(*)/NULLIF(COUNT(DISTINCT ID_client),0) AS avg_ops_per_client_m
	FROM params
    GROUP BY date
),
total AS(
	SELECT 
		SUM(operations_m) AS operations_y,
        SUM(amt_m) AS amt_y
	FROM m
)
SELECT 
	m.date,
    m.avg_check_m AS avg_check_month,
    m.avg_ops_per_client_m AS avg_operations_per_client_month,
    m.clients_m AS clients_in_month,
    m.operations_m/total.operations_y * 100.00 AS share_ops_of_year,
    m.amt_m/total.amt_y * 100.00 AS share_amount_of_year
FROM m
CROSS JOIN total
ORDER BY m.date;

#2.2 % соотношение M/F/NA
WITH tx AS (
  SELECT
      t.date,
      t.ID_client,
      t.Sum_payment
  FROM transactions t
),
txg AS (
  SELECT
      x.date,
      IFNULL(c.Gender,'NA')        AS gender,
      COUNT(*)                     AS ops_gm,
      COUNT(DISTINCT x.ID_client)  AS clients_gm,
      SUM(x.Sum_payment)           AS amt_gm
  FROM tx x
  LEFT JOIN customers c
         ON c.Id_client = x.ID_client
  GROUP BY x.date, IFNULL(c.Gender,'NA')
),
month_tot AS (
  SELECT
      date,
      SUM(ops_gm)                   AS ops_m,
      SUM(amt_gm)                   AS amt_m,
      COUNT(DISTINCT gender)        AS genders_present,
      SUM(clients_gm)               AS clients_m
  FROM txg
  GROUP BY date
)
SELECT
    g.date,
    g.gender,
    g.clients_gm,
    g.ops_gm,
    g.amt_gm AS amount_gm,
    g.clients_gm / NULLIF(m.clients_m,0) * 100.00 AS pct_clients_in_month,
    g.amt_gm / NULLIF(m.amt_m,0) * 100.00   	  AS pct_amount_in_month
FROM txg g
JOIN month_tot m USING (date)
ORDER BY g.date, g.gender;

#3.1
WITH tx AS (
  SELECT
      t.date,
      t.ID_client,
      t.Sum_payment
  FROM transactions t
),
tx_age AS (
  SELECT
      x.*,
      CASE
        WHEN c.AGE IS NULL THEN 'NA'
        ELSE CONCAT(FLOOR(c.AGE/10)*10, '-', FLOOR(c.AGE/10)*10 + 9)
      END AS age_band
  FROM tx x
  LEFT JOIN customers c
         ON c.Id_client = x.ID_client
)
SELECT
    age_band,
    COUNT(*)            AS ops_count,
    ROUND(SUM(Sum_payment),2) AS amount_sum
FROM tx_age
GROUP BY age_band
ORDER BY
  CASE WHEN age_band='NA' THEN 999 ELSE CAST(SUBSTRING_INDEX(age_band,'-',1) AS UNSIGNED) END;

#3.2
WITH tx AS (
  SELECT
      t.date,
      t.ID_client,
      t.Sum_payment
  FROM transactions t
),
tx_age AS (
  SELECT
      x.*,
      CASE
        WHEN c.AGE IS NULL THEN 'NA'
        ELSE CONCAT(FLOOR(c.AGE/10)*10, '-', FLOOR(c.AGE/10)*10 + 9)
      END AS age_band,
      CONCAT(YEAR(x.date), '-Q', QUARTER(x.date)) AS yq
  FROM tx x
  LEFT JOIN customers c
         ON c.Id_client = x.ID_client
),
q_stats AS (
  SELECT
      yq,
      COUNT(*)            AS ops_q,
      SUM(Sum_payment)    AS amt_q,
      COUNT(DISTINCT ID_client) AS clients_q
  FROM tx_age
  GROUP BY yq
),
q_band AS (
  SELECT
      yq,
      age_band,
      COUNT(*)                 AS ops_qb,
      SUM(Sum_payment)         AS amt_qb,
      AVG(Sum_payment)         AS avg_check_qb,
      COUNT(DISTINCT ID_client) AS clients_qb
  FROM tx_age
  GROUP BY yq, age_band
)
SELECT
    qb.yq,
    qb.age_band,
    qb.ops_qb,
    ROUND(qb.amt_qb,2)              AS amount_qb,
    ROUND(qb.avg_check_qb,2)        AS avg_check_qb,
    ROUND(qb.ops_qb / NULLIF(qs.ops_q,0), 4) * 100.00 AS pct_ops_in_quarter,
    ROUND(qb.amt_qb / NULLIF(qs.amt_q,0), 4) * 100.00 AS pct_amount_in_quarter,
    ROUND(qb.clients_qb / NULLIF(qs.clients_q,0), 4) * 100.00 AS pct_clients_in_quarter
FROM q_band qb
JOIN q_stats qs USING (yq)
ORDER BY qb.yq,
  CASE WHEN qb.age_band='NA' THEN 999 ELSE CAST(SUBSTRING_INDEX(qb.age_band,'-',1) AS UNSIGNED) END;

