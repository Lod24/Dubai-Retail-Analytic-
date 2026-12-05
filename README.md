# Dubai Retail Chain — Executive Performance & Inventory Audit

An end-to-end multi-branch retail analytics pipeline modeled across **6 Dubai hypermarket branches** and **8 product departments**, integrating structured retail data modeling, a **PostgreSQL 17** relational schema with pre-aggregated KPI views, and an interactive **Power BI** executive dashboard.

---

## Executive Dashboard Preview

![Dubai Retail Executive Dashboard](Assets/executive_dashboard.png)

*(Note: Ensure the image filename above matches the exact file inside your `Assets/` folder.)*

---

## Business Problem & Architecture

Regional retail leadership needed a unified, zero-latency executive audit view to track revenue against departmental quotas, benchmark store space efficiency, pinpoint inventory shrinkage root causes, and flag stockout risks across high-velocity SKUs.

### Data Pipeline & Tech Stack
1. **Data Modeling (Excel / Relational Schema):** Structured 6 core entities (`store_branches`, `products`, `targets`, `sales_transactions`, `sales_items`, `inventory`) covering 6 Dubai locations (Deira City Centre, Al Barsha Mall, Dubai Marina Walk, Mirdif Grand, Jumeirah Plaza, and DIP Mega) across 8 departments.
2. **Database Layer (`02_sql_database/` — PostgreSQL 17):** Engineered normalized relational tables with foreign-key constraints and built pre-aggregated executive SQL views (`Department Profitability`, `Store Performance`, `Inventory Shrinkage`, `Product Velocity`) to push heavy aggregations upstream.
3. **Business Intelligence Layer (`03_powerbi_dashboard/` — Power BI Desktop):** Connected directly to the PostgreSQL views to deliver a single-page executive scorecard with custom typography, conditional stockout alerts, and multi-metric combo visuals.

---

## Key Business Insights

* **Top-Line Performance:** The chain generated **14.50M AED** in total net revenue and **2.83M AED** in gross profit (**19.5%** overall gross margin) with an average basket value of **581.04 AED**.
* **Revenue Concentration:** **Electronics (7.7M AED)** and **Home & Appliances (3.4M AED)** account for over **76%** of total company revenue, whereas **Bakery (0.1M AED)** and **Beverages (0.3M AED)** represent the smallest revenue share.
* **Branch Revenue vs. Space Efficiency:** **Deira City Centre Hypermarket** leads total branch volume (**>3.0M AED**), while **Dubai Marina Walk Hypermarket** achieves the highest space efficiency (**AED per sq. ft.**), outperforming larger-footprint locations like DIP Mega Hypermarket.
* **Inventory Shrinkage Drivers:** Total shrinkage reached **1.00M AED** (**~6.9%** of net revenue), heavily concentrated in **Electronics** (driven by spoilage/damage and theft) and **Home & Appliances**.
* **Stockout Exposure:** Multiple high-velocity **Fresh Food** SKUs (`SKU-0005`, `SKU-0034`, `SKU-0038`) currently sit at **0 units in stock (0 days of supply)** and are flagged **`OUT OF STOCK`**, creating immediate lost-sales exposure.

---

## Strategic Recommendations

1. **Automated Reorder Triggers for Fresh Food:** Implement automated minimum-threshold replenishment alerts at **3 days of supply** for fast-moving Fresh Food SKUs to eliminate zero-stockout windows.
2. **High-Value Shrinkage Controls in Electronics:** Audit warehouse handling and store-floor security protocols in Electronics and Home & Appliances, where over two-thirds of total shrinkage losses occur.
3. **Space Optimization at Lower-Yield Branches:** Apply Dubai Marina Walk's high-margin assortment mix and shelf-allocation strategy to **DIP Mega** and **Jumeirah Plaza** to lift revenue per square foot.

---

## Repository Structure

```text
├── 02_sql_database/        # PostgreSQL DDL schema and executive KPI views
├── 03_powerbi_dashboard/   # Interactive Power BI report (.pbix)
├── Assets/                 # Dashboard screenshots and visual documentation
└── README.md               # Project overview, architecture, and business insights
