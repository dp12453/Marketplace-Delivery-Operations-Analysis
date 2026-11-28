"""Reproducible Olist marketplace delivery and seller analysis.
Run from repository root after placing source CSV files in data/raw/.
Dependencies: pandas, matplotlib (optional for plots).
"""
from pathlib import Path
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
DATA_DIR = ROOT / "data" / "raw"
OUT_DIR = ROOT / "data" / "processed"
OUT_DIR.mkdir(parents=True, exist_ok=True)

REQUIRED = [
    "olist_orders_dataset.csv", "olist_order_items_dataset.csv",
    "olist_order_reviews_dataset.csv", "olist_sellers_dataset.csv",
    "olist_customers_dataset.csv", "olist_products_dataset.csv",
    "product_category_name_translation.csv",
]
missing = [name for name in REQUIRED if not (DATA_DIR / name).exists()]
if missing:
    raise FileNotFoundError(
        f"Missing source CSVs in {DATA_DIR}: {missing}. "
        "Download and extract the Olist Kaggle dataset; see docs/SQL_SETUP.md."
    )

# Read only columns used in this analysis to keep memory use manageable.
orders = pd.read_csv(
    DATA_DIR / "olist_orders_dataset.csv",
    parse_dates=["order_purchase_timestamp", "order_delivered_customer_date", "order_estimated_delivery_date"],
)
items = pd.read_csv(DATA_DIR / "olist_order_items_dataset.csv")
reviews = pd.read_csv(DATA_DIR / "olist_order_reviews_dataset.csv", usecols=["order_id", "review_score"])
sellers = pd.read_csv(DATA_DIR / "olist_sellers_dataset.csv")
customers = pd.read_csv(DATA_DIR / "olist_customers_dataset.csv", usecols=["customer_id", "customer_city", "customer_state"])
products = pd.read_csv(DATA_DIR / "olist_products_dataset.csv", usecols=["product_id", "product_category_name"])
translations = pd.read_csv(DATA_DIR / "product_category_name_translation.csv")

# Data-quality summary
quality = pd.DataFrame([
    ("orders_rows", len(orders)),
    ("distinct_order_ids", orders.order_id.nunique()),
    ("duplicate_order_ids", int(orders.order_id.duplicated().sum())),
    ("missing_actual_delivery_timestamp_all_orders", int(orders.order_delivered_customer_date.isna().sum())),
    ("item_rows", len(items)),
    ("distinct_sellers_in_items", items.seller_id.nunique()),
    ("review_rows", len(reviews)),
], columns=["check", "value"])
quality.to_csv(OUT_DIR / "data_quality_checks.csv", index=False)

# Aggregate reviews and item-level order metrics before joining to order grain.
review_order = reviews.groupby("order_id", as_index=False).agg(
    review_score=("review_score", "mean"), review_count=("review_score", "count")
)
item_order = items.groupby("order_id", as_index=False).agg(
    item_count=("order_item_id", "count"), seller_count=("seller_id", "nunique"),
    freight_total=("freight_value", "sum"), item_value=("price", "sum")
)
order_analysis = (orders
    .merge(customers, on="customer_id", how="left")
    .merge(review_order, on="order_id", how="left")
    .merge(item_order, on="order_id", how="left"))

eligible = order_analysis[
    order_analysis.order_status.eq("delivered")
    & order_analysis.order_delivered_customer_date.notna()
    & order_analysis.order_purchase_timestamp.notna()
    & order_analysis.order_estimated_delivery_date.notna()
].copy()
eligible["delivery_days"] = (
    eligible.order_delivered_customer_date - eligible.order_purchase_timestamp
).dt.total_seconds() / 86400
eligible["delay_days"] = (
    eligible.order_delivered_customer_date - eligible.order_estimated_delivery_date
).dt.total_seconds() / 86400
eligible["late_delivery"] = eligible.delay_days > 0
eligible["delivery_status"] = "Early"
eligible.loc[eligible.delay_days.eq(0), "delivery_status"] = "On Time"
eligible.loc[eligible.late_delivery, "delivery_status"] = "Late"
eligible["purchase_month"] = eligible.order_purchase_timestamp.dt.to_period("M").astype(str)

# Project KPIs
kpis = [
    ("Total orders", len(orders), "All order records"),
    ("Delivered orders", len(eligible), "Delivered with valid actual, purchase and estimated timestamps"),
    ("Late orders", int(eligible.late_delivery.sum()), "Actual delivery timestamp later than estimated timestamp"),
    ("Late delivery rate pct", eligible.late_delivery.mean() * 100, "Late orders / eligible delivered orders"),
    ("Average delivery days", eligible.delivery_days.mean(), "Elapsed purchase-to-delivery duration in days"),
    ("Median delivery days", eligible.delivery_days.median(), "Median elapsed purchase-to-delivery duration in days"),
    ("Average review score", eligible.review_score.mean(), "Mean available order-level review score, 1-5"),
    ("Canceled orders", int(orders.order_status.eq("canceled").sum()), "Order status = canceled"),
    ("Unavailable orders", int(orders.order_status.eq("unavailable").sum()), "Order status = unavailable"),
]
pd.DataFrame(kpis, columns=["metric", "value", "definition"]).to_csv(OUT_DIR / "project_kpis.csv", index=False)

# Save order-grain analysis for downstream inspection.
eligible.to_csv(OUT_DIR / "order_delivery_analysis.csv", index=False)

# Review outcomes
review_summary = (eligible.dropna(subset=["review_score"])
    .groupby("delivery_status", as_index=False)
    .agg(orders=("order_id", "nunique"), avg_review_score=("review_score", "mean"),
         low_review_rate_pct=("review_score", lambda x: (x <= 2).mean() * 100)))
review_summary.to_csv(OUT_DIR / "delivery_review_relationship.csv", index=False)

# State-level delivery performance; apply 100-order minimum.
state = (eligible.dropna(subset=["customer_state"])
    .groupby("customer_state", as_index=False)
    .agg(delivered_orders=("order_id", "nunique"), late_orders=("late_delivery", "sum"),
         late_delivery_rate_pct=("late_delivery", lambda x: x.mean() * 100),
         avg_delivery_days=("delivery_days", "mean"), avg_review_score=("review_score", "mean")))
state = state[state.delivered_orders >= 100].sort_values("late_delivery_rate_pct", ascending=False)
state.to_csv(OUT_DIR / "state_delivery_performance.csv", index=False)

# Monthly trend
monthly = (eligible.groupby("purchase_month", as_index=False)
    .agg(delivered_orders=("order_id", "nunique"),
         late_delivery_rate_pct=("late_delivery", lambda x: x.mean() * 100),
         avg_delivery_days=("delivery_days", "mean"), avg_review_score=("review_score", "mean")))
monthly.to_csv(OUT_DIR / "monthly_delivery_trends.csv", index=False)

# Category-level metrics at item-line grain; delivery status is inherited from its order.
item_enriched = (items.merge(products, on="product_id", how="left")
    .merge(translations, on="product_category_name", how="left")
    .merge(eligible[["order_id", "delivery_days", "late_delivery"]], on="order_id", how="inner"))
item_enriched["category"] = item_enriched.product_category_name_english.fillna(
    item_enriched.product_category_name.fillna("unknown"))
category = (item_enriched.groupby("category", as_index=False)
    .agg(order_lines=("order_item_id", "count"), orders=("order_id", "nunique"),
         avg_freight=("freight_value", "mean"), freight_total=("freight_value", "sum"),
         late_line_rate_pct=("late_delivery", lambda x: x.mean() * 100),
         avg_delivery_days=("delivery_days", "mean")))
category.to_csv(OUT_DIR / "category_delivery_performance.csv", index=False)

# Seller delivery scorecard: one record per seller-order pair, not per item row.
seller_order = (items[["seller_id", "order_id"]].drop_duplicates()
    .merge(eligible[["order_id", "delivery_days", "late_delivery", "review_score"]], on="order_id", how="inner"))
seller_delivery = (seller_order.groupby("seller_id", as_index=False)
    .agg(delivered_orders=("order_id", "nunique"),
         late_delivery_rate_pct=("late_delivery", lambda x: x.mean() * 100),
         avg_delivery_days=("delivery_days", "mean"), avg_review_score=("review_score", "mean")))
seller_commercial = (items.groupby("seller_id", as_index=False)
    .agg(freight_total=("freight_value", "sum"), item_sales=("price", "sum")))
seller_scorecard = (seller_delivery.merge(seller_commercial, on="seller_id", how="left")
    .merge(sellers, on="seller_id", how="left"))
seller_scorecard.to_csv(OUT_DIR / "seller_scorecard.csv", index=False)

# Top/bottom seller views require a minimum of 50 delivered seller-orders.
seller_ranked = seller_scorecard[seller_scorecard.delivered_orders >= 50].copy()
seller_ranked.sort_values(["late_delivery_rate_pct", "delivered_orders"], ascending=[False, False]).head(10).to_csv(
    OUT_DIR / "top_10_sellers_by_late_rate.csv", index=False)

print("Analysis complete")
print(f"Orders: {len(orders):,} | Eligible delivered: {len(eligible):,}")
print(f"Late orders: {int(eligible.late_delivery.sum()):,} | Late rate: {eligible.late_delivery.mean()*100:.2f}%")
print(f"Average delivery days: {eligible.delivery_days.mean():.2f}")
print(f"Outputs saved to: {OUT_DIR}")
