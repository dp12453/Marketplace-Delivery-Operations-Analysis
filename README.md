# Marketplace Delivery Reliability & Seller Operations Analysis

**Portfolio project | SQL • Python • Pandas • Excel • Power BI**

## 1. Business problem

An e-commerce marketplace needs to understand delivery reliability, regional operational variation, seller-level performance, freight patterns, and the relationship between delivery outcomes and customer reviews. This project analyses the **Olist Brazilian E-Commerce Public Dataset**, covering historical transactions from 2016–2018.

## 2. Questions answered

1. What share of eligible delivered orders arrived after the estimated delivery timestamp?
2. How long did customers wait from purchase to delivery?
3. Which customer states had the highest late-delivery rates (with a minimum-volume threshold)?
4. How do review scores differ between early and late deliveries?
5. Which sellers have high late-delivery rates after controlling for low order volume?
6. How do delivery performance and freight vary by product category and purchase month?

## 3. Dataset

Source: [Olist Brazilian E-Commerce Public Dataset (Kaggle)](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce). The source contains nine CSV tables. Raw files are **not** committed to this repository; download them from Kaggle and extract them into `data/raw/`.

Expected files include `olist_orders_dataset.csv`, `olist_order_items_dataset.csv`, `olist_order_reviews_dataset.csv`, `olist_sellers_dataset.csv`, `olist_customers_dataset.csv`, `olist_products_dataset.csv`, `olist_order_payments_dataset.csv`, `olist_geolocation_dataset.csv`, and `product_category_name_translation.csv`.

## 4. Headline findings

The prepared analysis outputs report:

- **99,441** total order records.
- **96,470** delivered orders with a valid actual delivery timestamp used in delivery-time analysis.
- **7,826 late orders**, equal to an **8.11% late-delivery rate** among those 96,470 eligible delivered orders.
- **12.56 days** average and **10.22 days** median from purchase to customer delivery.
- **4.16 / 5** average available review score.
- Late-delivered orders averaged **2.57 / 5**, versus **4.29 / 5** for early-delivered orders. This is an observed association, not evidence of causation.
- Among states with at least 100 eligible delivered orders, **Alagoas (AL)** had a 23.93% late rate (397 orders), followed by **Maranhão (MA)** at 19.67% (717 orders).

See `data/processed/` for the prepared KPI and aggregate outputs. The Python pipeline regenerates these files from the raw CSVs.

## 5. Important metric definition

The primary analysis compares full timestamps:

`late_delivery = order_delivered_customer_date > order_estimated_delivery_date`

The Excel practice sheet also contains a **calendar-date-only** classification (using `INT()` on the timestamps). That produces a different result (6.77% late in the user's workbook) because it ignores time-of-day differences. Do not mix the two definitions. This repository's headline KPI and SQL/Python analysis use the full timestamp definition, which yields 8.11%.

Delivery duration is calculated as elapsed hours divided by 24, so fractional days are retained. Delivery KPIs include delivered orders with valid actual delivery timestamps; undelivered orders and missing actual timestamps are excluded from the delivery-rate denominator and should be reviewed separately.

## 6. Methodology and data-grain controls

- Validate row counts, duplicate identifiers, and missing timestamps before analysis.
- Keep delivery performance at **one row per order**.
- Aggregate reviews to one row per `order_id` before joining to orders.
- Aggregate seller metrics at **seller-order grain** (`seller_id`, `order_id`) so multiple item lines from one seller in one order are not counted as multiple deliveries.
- Keep freight and item sales at item-line grain unless explicitly aggregated.
- Apply minimum-volume thresholds before ranking sellers or states.

## 7. Repository structure

```text
Marketplace_Delivery_Operations_Analysis/
├── data/
│   ├── raw/                 # Download Olist CSVs here (not committed)
│   └── processed/           # Prepared, reproducible aggregate outputs
├── sql/                     # SQLite setup, QA and business analysis queries
├── python/                  # Reproducible Pandas pipeline
├── notebooks/               # Google Colab/Jupyter notebook
├── excel/                   # Excel analysis workbook
├── powerbi/                 # Power BI setup and DAX guidance
├── dashboard/               # Static dashboard preview
└── docs/                    # Data dictionary, methodology and interview notes
```

## 8. How to reproduce

### Python / Google Colab

1. Download the Kaggle dataset and extract the CSV files.
2. In Colab, upload the nine CSVs or mount Google Drive and place them under `data/raw/`.
3. Open `notebooks/01_Olist_Delivery_Analysis.ipynb` and set `DATA_DIR` to the folder containing the CSVs.
4. Run all cells. The pipeline writes curated CSVs into `data/processed/`.

Alternatively run `python python/01_marketplace_analysis.py` from the repository root after placing the files in `data/raw/` and installing `pandas` and `matplotlib`.

### SQL / DB Browser for SQLite

1. Create a new SQLite database, for example `olist_marketplace.db`.
2. Import the CSVs through **File → Import → Table from CSV file**. Keep the source table names shown in `docs/SQL_SETUP.md`.
3. Open and run the scripts in `sql/` in numerical order. The scripts use SQLite syntax.
4. Run `00_setup_and_quality.sql` first to create the core analysis views.

## 9. Tools and skills demonstrated

- **SQL:** multi-table joins, aggregation, conditional metrics, CTEs, window functions (`DENSE_RANK`, `LAG`), data-quality checks, grain management.
- **Python/Pandas:** parsing timestamps, joins, groupby/aggregation, data validation, feature engineering, CSV exports, visual exploration.
- **Excel:** pivots, XLOOKUP, seller scorecards and KPI summaries.
- **Power BI:** dashboard design and DAX implementation guide.

## 10. Limitations

- The dataset is historical Brazilian marketplace data from 2016–2018; it is not current or India-specific.
- Observational data cannot establish that late delivery alone caused lower review scores.
- Delivery performance excludes undelivered orders and orders without actual delivery timestamps; cancellations and unavailable orders require separate operational analysis.
- Seller rankings are sensitive to small sample sizes; the SQL scorecard uses a minimum order threshold.
- Freight is recorded at order-item level. Joining several one-to-many tables without pre-aggregation can inflate totals.
- Some sellers may have no eligible delivered orders and therefore do not appear in the delivered-order scorecard.

## 11. Project status

This repository contains the Excel work already prepared, reproducible SQL and Python analysis assets, and documentation. The interactive Power BI report is a separate build step guided by `powerbi/Power_BI_Setup_and_DAX.md`; do not describe it as completed until the `.pbix` report has actually been created and tested.

## 12. Interview positioning

A concise project explanation and likely interview questions are in `docs/Project_Interview_Preparation.md`. Be prepared to explain why review data was aggregated to order grain, why seller delivery metrics use seller-order grain, and why full-timestamp and calendar-date classifications differ.
