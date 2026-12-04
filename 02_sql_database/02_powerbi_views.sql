/*
===============================================================================
FILE    : 02_powerbi_views.sql
AUTHOR  : Ashiraf Nkugwa
DATE    : December 2026
PURPOSE : Creates 4 pre-aggregated PostgreSQL analytical views for direct
          import into Power BI Desktop (Dubai Retail Analytics Dashboard).
===============================================================================
*/

-- 1. Department Profitability & Margin vs. Target
CREATE OR REPLACE VIEW vw_dept_profitability AS
WITH dept_sales AS (
    SELECT 
        p.department,
        SUM(si.quantity) AS total_units_sold,
        ROUND(SUM(si.line_revenue_aed), 2) AS net_revenue_aed,
        ROUND(SUM(si.quantity * p.unit_cost_aed), 2) AS total_cogs_aed,
        ROUND(SUM(si.line_revenue_aed - (si.quantity * p.unit_cost_aed)), 2) AS gross_profit_aed,
        ROUND(
            (SUM(si.line_revenue_aed - (si.quantity * p.unit_cost_aed)) / NULLIF(SUM(si.line_revenue_aed), 0)) * 100, 
            2
        ) AS actual_gross_margin_pct
    FROM sales_items si
    JOIN products p ON si.product_id = p.product_id
    GROUP BY p.department
),
dept_targets AS (
    SELECT 
        department,
        ROUND(SUM(target_revenue_aed), 2) AS target_revenue_aed,
        ROUND(AVG(target_gross_margin_pct), 2) AS target_gross_margin_pct
    FROM targets
    GROUP BY department
)
SELECT 
    ds.department,
    ds.total_units_sold,
    ds.net_revenue_aed,
    dt.target_revenue_aed,
    ROUND(ds.net_revenue_aed - dt.target_revenue_aed, 2) AS revenue_variance_aed,
    ds.total_cogs_aed,
    ds.gross_profit_aed,
    ds.actual_gross_margin_pct,
    dt.target_gross_margin_pct,
    ROUND(ds.actual_gross_margin_pct - dt.target_gross_margin_pct, 2) AS margin_variance_pct
FROM dept_sales ds
LEFT JOIN dept_targets dt ON ds.department = dt.department;
-- 2. Store Performance, Net Average Basket Value & Space Productivity
CREATE OR REPLACE VIEW vw_store_performance AS
SELECT 
    s.branch_id,
    s.branch_name,
    s.region,
    s.store_sqft,
    COUNT(DISTINCT st.transaction_id) AS total_receipts,
    ROUND(SUM(si.quantity), 3) AS total_units_sold,
    ROUND(SUM(si.line_revenue_aed), 3) AS total_line_revenue_aed,
    ROUND(
        SUM(si.line_revenue_aed) / NULLIF(COUNT(DISTINCT st.transaction_id), 0), 
        2
    ) AS net_avg_basket_value,
    ROUND(
        SUM(si.line_revenue_aed) / NULLIF(s.store_sqft, 0), 
        2
    ) AS revenue_per_sqft_aed
FROM store_branches s
LEFT JOIN sales_transactions st ON s.branch_id = st.branch_id
LEFT JOIN sales_items si ON st.transaction_id = si.transaction_id
GROUP BY s.branch_id, s.branch_name, s.region, s.store_sqft;


-- 3. Product Velocity, Department Ranking & Reorder Alert
CREATE OR REPLACE VIEW vw_product_velocity AS
WITH sales_velocity AS (
    SELECT 
        si.product_id,
        SUM(si.quantity) AS total_units_sold,
        ROUND(SUM(si.line_revenue_aed), 2) AS total_revenue_aed,
        ROUND(
            SUM(si.quantity) / NULLIF((MAX(st.transaction_date)::DATE - MIN(st.transaction_date)::DATE + 1), 0),
            2
        ) AS avg_daily_units_sold
    FROM sales_items si
    JOIN sales_transactions st ON si.transaction_id = st.transaction_id
    GROUP BY si.product_id
),
latest_branch_stock AS (
    SELECT DISTINCT ON (branch_id, product_id)
        branch_id,
        product_id,
        log_date,
        closing_stock_qty
    FROM inventory
    ORDER BY branch_id, product_id, log_date DESC
),
company_stock AS (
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
LEFT JOIN company_stock cs ON p.product_id = cs.product_id;


-- 4. Inventory Shrinkage & Stock Loss Audit
CREATE OR REPLACE VIEW vw_inventory_shrinkage AS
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
   AND ss.department = bdt.department;






