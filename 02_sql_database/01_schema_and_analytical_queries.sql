/*
===============================================================================
PROJECT : MULTI-BRANCH RETAIL CHAIN PERFORMANCE & INVENTORY ANALYTICS (DUBAI)
FILE    : 01_schema_and_data_audit.sql
ENGINE  : PostgreSQL 17 (pgAdmin 4)
AUTHOR  : Ashiraf Nkugwa
DATE    : December 2026
-------------------------------------------------------------------------------
OVERVIEW:
End-to-end relational database schema and data-integrity audit covering 6 retail
hypermarket branches (BR-01 to BR-06 across Old & New Dubai) and 8 departments.

TABLES INCLUDED:
  1. store_branches     (6 rows)    - Branch locations, regions & square footage
  2. products           (240 rows)  - SKU catalog, departments, pricing & COGS
  3. targets            (576 rows)  - Monthly branch-department KPI benchmarks
  4. sales_transactions (25,000)    - Order headers, channels & payment methods
  5. sales_items        (61,669)    - Line-item quantities, revenues & discounts
  6. inventory          (12,480)    - Daily closing stock & shrinkage logs

SCRIPT SECTIONS:
  - Part 1: Normalized Table Creation (DDL) & Foreign-Key Constraints
  - Part 2: Data Integrity Audit (Row-Count Verification Across All 6 Tables)
===============================================================================
*/
CREATE TABLE store_branches(
branch_id VARCHAR(10) PRIMARY KEY,
branch_name VARCHAR(100) NOT NULL,
region VARCHAR(100) NOT NULL,
zone VARCHAR(100) NOT NULL,
store_sqft NUMERIC(10, 2) NOT NULL
);

CREATE TABLE inventory(
inventory_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
log_date DATE,
branch_id VARCHAR(50) NOT NULL REFERENCES store_branches(branch_id),
product_id VARCHAR(50) NOT NULL REFERENCES products(product_id),
closing_stock_qty NUMERIC(10, 3) NOT NULL,
shrinkage_qty NUMERIC(10, 3) NOT NULL,
shrinkage_reason VARCHAR(100),
UNIQUE(log_date, branch_id, product_id)

);
CREATE TABLE products(
product_id VARCHAR(50) PRIMARY KEY,
product_name VARCHAR(50) NOT NULL,
department VARCHAR(50) NOT NULL,
unit_cost_aed NUMERIC(10, 3) NOT NULL,	
selling_price_aed NUMERIC(10, 3) NOT NULL

);
CREATE TABLE sales_items(
line_id VARCHAR(50) PRIMARY KEY,
transaction_id VARCHAR(50) NOT NULL REFERENCES sales_transactions(transaction_id),
product_id VARCHAR(50) NOT NULL REFERENCES products(product_id),
quantity NUMERIC(5, 3) NOT NULL,
unit_price_aed NUMERIC(10, 3) NOT NULL,
discount_aed NUMERIC(10, 3),
line_revenue_aed NUMERIC(10, 3) NOT NULL,
line_cogs_aed NUMERIC(10, 3) NOT NULL
);
CREATE TABLE sales_transactions(
transaction_id VARCHAR(50) PRIMARY KEY,
transaction_date DATE NOT NULL,
branch_id VARCHAR(50) NOT NULL REFERENCES store_branches(branch_id),
customer_id VARCHAR(50),
sales_channel VARCHAR(50) NOT NULL,
payment_method VARCHAR(50) NOT NULL

);
CREATE TABLE targets(
target_id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
month_start_date DATE NOT NULL,
branch_id VARCHAR(10) NOT NULL REFERENCES store_branches(branch_id),
department VARCHAR(100) NOT NULL,
target_revenue_aed NUMERIC(10, 3) NOT NULL,
target_gross_margin_pct NUMERIC(10, 3) NOT NULL,
target_ecommerce_pct NUMERIC(10, 3) NOT NULL,
max_shrinkage_pct NUMERIC(10, 3) NOT NULL,
target_holding_days INT NOT NULL,
UNIQUE (month_start_date, branch_id, department)
);
/*
===============================================================================
DATA INTEGRITY AUDIT: ROW-COUNT VERIFICATION
-------------------------------------------------------------------------------
Purpose : Validates that all 6 source CSV tables imported completely into
          PostgreSQL without missing, duplicate, or truncated records.
Method  : Counts total rows per table via COUNT(*), combines them with UNION ALL,
          and orders alphabetically by table_name.
===============================================================================
*/
-- Verify row counts across all 6 imported tables
SELECT 'store_branches'     AS table_name, COUNT(*) AS row_count FROM store_branches
UNION ALL
SELECT 'products'           AS table_name, COUNT(*) AS row_count FROM products
UNION ALL
SELECT 'targets'            AS table_name, COUNT(*) AS row_count FROM targets
UNION ALL
SELECT 'sales_transactions' AS table_name, COUNT(*) AS row_count FROM sales_transactions
UNION ALL
SELECT 'sales_items'        AS table_name, COUNT(*) AS row_count FROM sales_items
UNION ALL
SELECT 'inventory'          AS table_name, COUNT(*) AS row_count FROM inventory
ORDER BY table_name;


/*
KPI  .  
-Revenue, Gross Profit & Margin % by Department
-Store Performance & Net Average Basket Value
-Product Velocity, Department Ranking & Reorder Alert
-Inventory Shrinkage & Stock Loss Audit

these four KPIs summarise the business data
*/

-- 1. Revenue, Gross Profit & Margin % by Department
WITH revenue_metrics AS(
    SELECT
	      p.product_id,
		  p.department,
		  p.product_name,
		  ROUND(SUM(si.quantity), 3) AS total_units_sold,
		  ROUND(SUM(si.line_revenue_aed), 3) As total_line_revenue_aed,
		  ROUND(SUM(si.line_cogs_aed), 3) As total_line_cogs_aed,
		  ROUND((SUM(si.line_revenue_aed) - SUM(si.line_cogs_aed)), 3) AS gross_profits_aed
    FROM sales_items si
	JOIN products p ON si.product_id = p.product_id
	GROUP BY p.department, p.product_id
)
SELECT 
      product_id,
	  department,
	  product_name,
	  total_line_revenue_aed,
	  total_line_cogs_aed,
	  gross_profits_aed,
	  ROUND((gross_profits_aed / NULLIF(total_line_revenue_aed, 0)) * 100, 3) AS gross_margin_pct
FROM revenue_metrics
ORDER BY product_id,
		  department,
		  product_name;

---Store Performance & Net Average Basket Value
SELECT
      s.region,
	  s.branch_name,
	  s.store_sqft,
	  COUNT(DISTINCT st.transaction_id) AS total_receipts,
	  ROUND(SUM(si.quantity), 3) AS total_units_sold,
	  ROUND(SUM(si.line_revenue_aed), 3) As total_line_revenue_aed,
	  ROUND(SUM(si.line_revenue_aed) / 
	            NULLIF(s.store_sqft, 0), 2) AS revenue_per_sqft_aed,
	  ROUND(SUM(si.line_revenue_aed) / 
		        NULLIF(COUNT(DISTINCT st.transaction_id), 0), 2) 
				AS net_avg_basket_value
FROM store_branches s
LEFT JOIN sales_transactions st ON s.branch_id = st.branch_id
LEFT JOIN sales_items si ON st.transaction_id = si.transaction_id
GROUP BY  s.branch_name,
	      s.region,
		  s.store_sqft
	      
ORDER BY net_avg_basket_value DESC;
    
/*--Product Velocity, Department Ranking & Reorder Alert
WITH product_sales AS (
    SELECT 
        product_id,
        COALESCE(SUM(quantity), 0) AS total_units_sold,
        ROUND(COALESCE(SUM(line_revenue_aed), 0), 2) AS total_revenue_aed
    FROM sales_items
    GROUP BY product_id
),
product_stock AS (
    SELECT
        product_id,
        COALESCE(SUM(closing_stock_qty), 0) AS current_stock
    FROM inventory
    WHERE log_date = (SELECT MAX(log_date) FROM inventory)
    GROUP BY product_id
)
SELECT
    p.product_id,
    p.department,
    p.product_name,
    COALESCE(ps.total_units_sold, 0) AS total_units_sold,
    COALESCE(ps.total_revenue_aed, 0) AS total_revenue_aed,
    COALESCE(pst.current_stock, 0) AS current_stock,
    RANK() OVER (
        PARTITION BY p.department
        ORDER BY COALESCE(ps.total_units_sold, 0) DESC
    ) AS dept_sale_rank,
    CASE
        WHEN COALESCE(ps.total_units_sold, 0) = 0 THEN 'Dead Stock'
        WHEN COALESCE(pst.current_stock, 0) < (COALESCE(ps.total_units_sold, 0) * 0.15) THEN 'Reorder Alert'
        ELSE 'Healthy Velocity'
    END AS stock_status
FROM products p
LEFT JOIN product_sales ps ON p.product_id = ps.product_id
LEFT JOIN product_stock pst ON p.product_id = pst.product_id
ORDER BY p.department, dept_sale_rank;
*/

/*
===============================================================================
QUERY 3: PRODUCT VELOCITY, DEPARTMENT RANKING & REORDER ALERT
-------------------------------------------------------------------------------
Purpose : Evaluates SKU sales velocity, ranks products by revenue within each
          department, pulls the latest closing stock across branches, calculates
          days of supply remaining, and flags low-stock items for reorder.
===============================================================================
*/

WITH sales_velocity AS (
    SELECT 
        si.product_id,
        SUM(si.quantity) AS total_units_sold,
        ROUND(SUM(si.line_revenue_aed), 2) AS total_revenue_aed,
        -- Average daily units sold across the full active sales date span
        ROUND(
            SUM(si.quantity) / NULLIF((MAX(st.transaction_date)::DATE - MIN(st.transaction_date)::DATE + 1), 0),
            2
        ) AS avg_daily_units_sold
    FROM sales_items si
    JOIN sales_transactions st ON si.transaction_id = st.transaction_id
    GROUP BY si.product_id
),
latest_branch_stock AS (
    -- Grab only the most recent inventory log per branch and product
    SELECT DISTINCT ON (branch_id, product_id)
        branch_id,
        product_id,
        log_date,
        closing_stock_qty
    FROM inventory
    ORDER BY branch_id, product_id, log_date DESC
),
company_stock AS (
    -- Sum the latest closing stock across all 6 branches per SKU
    SELECT 
        product_id,
        MAX(log_date) AS latest_stock_date,
        SUM(closing_stock_qty) AS current_total_stock
    FROM latest_branch_stock
    GROUP BY product_id
)
SELECT 
    p.product_id,
    p.department,
    p.product_name,
    COALESCE(sv.total_units_sold, 0) AS total_units_sold,
    COALESCE(sv.total_revenue_aed, 0) AS total_revenue_aed,
    DENSE_RANK() OVER (
        PARTITION BY p.department 
        ORDER BY COALESCE(sv.total_revenue_aed, 0) DESC
    ) AS dept_revenue_rank,
    COALESCE(sv.avg_daily_units_sold, 0) AS avg_daily_units_sold,
    COALESCE(cs.current_total_stock, 0) AS current_total_stock,
    ROUND(
        COALESCE(cs.current_total_stock, 0) / NULLIF(sv.avg_daily_units_sold, 0), 
        1
    ) AS days_of_supply,
    CASE 
        WHEN COALESCE(cs.current_total_stock, 0) = 0 THEN 'OUT OF STOCK'
        WHEN (COALESCE(cs.current_total_stock, 0) / NULLIF(sv.avg_daily_units_sold, 0)) < 7 THEN 'REORDER NOW'
        WHEN (COALESCE(cs.current_total_stock, 0) / NULLIF(sv.avg_daily_units_sold, 0)) <= 14 THEN 'LOW STOCK'
        ELSE 'OK'
    END AS reorder_alert
FROM products p
LEFT JOIN sales_velocity sv ON p.product_id = sv.product_id
LEFT JOIN company_stock cs ON p.product_id = cs.product_id
ORDER BY p.department, dept_revenue_rank;



/*
===============================================================================
QUERY 4: INVENTORY SHRINKAGE & STOCK LOSS AUDIT
-------------------------------------------------------------------------------
Purpose : Quantifies total shrinkage units, financial loss (AED), and shrinkage
          rate % across branches and departments, benchmarked against the
          target ceiling (max_shrinkage_pct) with loss-reason breakdown.
===============================================================================
*/

WITH shrinkage_summary AS (
    SELECT 
        sb.branch_id,
        sb.branch_name,
        sb.region,
        p.department,
        SUM(i.shrinkage_qty) AS total_shrinkage_units,
        ROUND(SUM(i.shrinkage_qty * p.unit_cost_aed), 2) AS shrinkage_loss_aed,
        SUM(i.closing_stock_qty + i.shrinkage_qty) AS total_stock_handled,
        ROUND(
            (SUM(i.shrinkage_qty)::NUMERIC / NULLIF(SUM(i.closing_stock_qty + i.shrinkage_qty), 0)) * 100, 
            2
        ) AS shrinkage_rate_pct,
        -- Financial loss breakdown by shrinkage driver (AED)
        ROUND(SUM(CASE WHEN i.shrinkage_reason = 'Spoilage' THEN i.shrinkage_qty * p.unit_cost_aed ELSE 0 END), 2) AS spoilage_loss_aed,
        ROUND(SUM(CASE WHEN i.shrinkage_reason = 'Expired'  THEN i.shrinkage_qty * p.unit_cost_aed ELSE 0 END), 2) AS expired_loss_aed,
        ROUND(SUM(CASE WHEN i.shrinkage_reason = 'Damage'   THEN i.shrinkage_qty * p.unit_cost_aed ELSE 0 END), 2) AS damage_loss_aed,
        ROUND(SUM(CASE WHEN i.shrinkage_reason = 'Theft'    THEN i.shrinkage_qty * p.unit_cost_aed ELSE 0 END), 2) AS theft_loss_aed
    FROM inventory i
    JOIN products p ON i.product_id = p.product_id
    JOIN store_branches sb ON i.branch_id = sb.branch_id
    GROUP BY sb.branch_id, sb.branch_name, sb.region, p.department
),
branch_dept_targets AS (
    SELECT 
        branch_id,
        department,
        ROUND(AVG(max_shrinkage_pct), 2) AS max_shrinkage_pct
    FROM targets
    GROUP BY branch_id, department
)
SELECT 
    ss.branch_id,
    ss.branch_name,
    ss.region,
    ss.department,
    ss.total_shrinkage_units,
    ss.shrinkage_loss_aed,
    ss.shrinkage_rate_pct,
    bdt.max_shrinkage_pct,
    CASE 
        WHEN ss.shrinkage_rate_pct > bdt.max_shrinkage_pct THEN 'EXCEEDS LIMIT'
        ELSE 'WITHIN LIMIT'
    END AS shrinkage_status,
    ss.spoilage_loss_aed,
    ss.expired_loss_aed,
    ss.damage_loss_aed,
    ss.theft_loss_aed
FROM shrinkage_summary ss
LEFT JOIN branch_dept_targets bdt 
    ON ss.branch_id = bdt.branch_id 
   AND ss.department = bdt.department
ORDER BY ss.shrinkage_loss_aed DESC;












