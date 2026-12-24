# Olist E-commerce Analytics: Repeat Purchases, Delivery Performance and Demand Patterns

End-to-end analysis of about 99,000 orders from a Brazilian online marketplace: data cleaning in Python, business analysis in PostgreSQL, and a 4-page Power BI dashboard.

![Executive summary](dashboards/screenshots/01_executive_summary.png)

## Key findings

All figures use delivered orders (96,478 of 99,441), Sep 2016 to Oct 2018. Revenue is items plus freight (BRL) unless stated.

| Area | Finding |
|---|---|
| Scale | BRL 15.42M revenue, average order value BRL 159.83 (median 105.28), 93,358 customers |
| Growth | Jan-Aug 2018 revenue is 143% above Jan-Aug 2017, but monthly growth slowed from 745% (Jan) to 53% (Aug) |
| Retention | Only 3.00% of customers (2,801 of 93,358) ordered more than once |
| Delivery | 91.9% of orders arrive before the promised date (median 10.2 days vs 23.2 promised), and 8.1% arrive late |
| Satisfaction | Late orders average 2.57 stars vs 4.29 for on-time orders |
| Geography | Late deliveries are concentrated in the Northeast: AL 23.9%, MA 19.7%, PI 16.0%, CE 15.3%, SE 15.2% (SP: 5.9%) |
| Concentration | Top 20% of sellers earn 82.3% of product revenue; 18 of 74 categories earn 80%; SP is 42% of orders |
| Freight | Freight is 16.6% of product revenue; only 0.35% of items ship free |
| Payments | Credit card dominates, and 66.8% of card payments are split into 2 or more installments |

<!-- Add after running the SQL files: cohort retention at month 1 to 3, share of 1-2 star reviews that come from late orders, revenue share of the top RFM segments -->

## Business problem

Olist is a marketplace where most customers buy once, and late deliveries may be hurting satisfaction. This project looks at the marketplace from Olist's side (growth, customers, operations), not at individual sellers. It answers seven questions:

1. How many customers come back, and which segments repeat more?
2. Does a bad first experience (review score) reduce repeat purchases?
3. How often are orders late, and what does lateness do to reviews?
4. Where is demand concentrated, and where is delivery weakest?
5. Which categories and sellers drive revenue, and how heavy is freight?
6. Are sales seasonal?
7. Which categories have steady demand and which are spiky?

## Dataset

[Olist Brazilian E-commerce Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle: 9 tables, about 100K orders. The raw files are not included in this repo (download them into `data/raw/`).

Limitations: no cost or margin data (profit cannot be analysed), no browsing data, about two years of history, sparse 2016 and incomplete late 2018.

## Approach

```
Kaggle CSVs -> Python (clean, features, EDA) -> Parquet -> PostgreSQL -> SQL analysis + views -> Power BI
```

1. **Cleaning (pandas):** each table audited with the same checks; every decision recorded as issue, decision and reason in `docs/cleaning_log.md`.
2. **EDA (`notebooks/02_eda.ipynb`):** 17 charts with a stated scope (delivered orders, complete months, `customer_unique_id`).
3. **SQL (PostgreSQL):** schema with keys and checks, 7 analysis scripts, 7 views for Power BI, and a cross-check script that re-computes the pandas numbers.
4. **Dashboard (Power BI):** 4 pages on top of the SQL views, with numbers validated against SQL.

### Data-quality decisions that mattered

- `customer_id` is unique per order, not per person. All customer analysis uses `customer_unique_id` (99,441 customer IDs are 96,096 real people).
- One order can have several items, payments and reviews. Items and payments are aggregated to order level before any join, so revenue is not duplicated.
- 547 orders have more than one review (202 with different scores). All rows are kept and the latest review is used for analysis.
- `is_late` is NULL, not FALSE, for delivered orders with no valid delivery date, so they are not counted as on time.
- 303 orders show a gap between payment total and items + freight. They are flagged, not adjusted.
- The raw geolocation file (about 1M rows) was reduced to one row per zip prefix after removing coordinates outside Brazil. About 0.3% of customers and sellers have prefixes with no match, so the geolocation link is documented but not enforced.
- 611 free-text seller city spellings were standardised (case, accents, encoding damage, typos, state suffixes) and checked against geolocation.

## Dashboard

| Page | Answers |
|---|---|
| ![Executive summary](dashboards/screenshots/01_executive_summary.png) | Overall performance and trends |
| ![Sales and products](dashboards/screenshots/02_sales_products.png) | Category and seller concentration, freight |
| ![Customers and retention](dashboards/screenshots/03_customers_retention.png) | Repeat rate, cohorts, RFM segments |
| ![Delivery and satisfaction](dashboards/screenshots/04_delivery_satisfaction.png) | Delay vs reviews, late rate by state |

The file is `dashboards/olist_dashboard.pbix` (Power BI Desktop, Windows). It connects to the SQL views in `sql/06_views.sql`.

## Recommendations

Based on the findings above. Impact estimates need assumptions, so they are left for the final deck.

| Recommendation | Evidence | Next step to size it |
|---|---|---|
| Focus logistics work on the Northeast states | Late rates of 15% to 24% against 5.9% in SP, and late orders score 1.7 stars lower | <estimate: reviews gained if late rate fell to the national 8.1%> |
| Test a post-purchase retention programme | 97% of customers never return, and the 2 to 3 month cohorts show <fill> | <estimate: revenue if repeat rate rose from 3.0% to 4.0%> |
| Reduce reliance on a few sellers | Top 20% of sellers earn 82.3% of revenue | <seller risk and support plan> |
| Review freight for high-burden categories | Freight is 16.6% of product revenue, and much more in some categories | <list of categories from the freight query> |

## Repository structure

```
DA_olist_ecommerce/
├── README.md
├── dashboards/
│   |
│   └── screenshots/
|       |
|       |___olist_dashboard.pbix
├── data/
│   ├── raw/            (not in git, see Dataset)
│   └── processed/      (in git, created by the notebooks)
├── docs/               (data dictionary, ER diagram, DBML, data cleaning log, eda findings,)
├── notebooks/
│   ├── 01_data_cleaning.ipynb
│   └── 02_eda.ipynb
├── reports/figures/    (EDA charts)
├── scripts/
│   ├── markdown_script.py
│   
└── sql/
    ├── 00_schema.sql
    ├── 01_kpi_queries.sql
    ├── 02_product_seller.sql
    ├── 03_customer_retention.sql
    ├── 04_rfm.sql
    ├── 05_delivery_satisfaction.sql
    ├── 06_views.sql
    └── 07_crosscheck.sql
```

## How to run

1. Download the dataset from Kaggle into `data/raw/`.
2. `pip install -r requirements.txt`
3. Run `notebooks/01_data_cleaning.ipynb` (creates the Parquet files in `data/processed/`), then `notebooks/02_eda.ipynb`.
4. Create a PostgreSQL database named `olist`, copy `.env.example` to `.env` and fill in the password, then run `python scripts/load_to_postgres.py`.
5. Run the SQL files in `sql/` in order (each in one session), then `07_crosscheck.sql`, where every row should say PASS.
6. Open `dashboards/olist_dashboard.pbix` and refresh the data source to point at your database.

## Tools

Python (pandas, matplotlib, seaborn), PostgreSQL (CTEs, window functions, views), Power BI (DAX, data modelling), Git and GitHub.

## Limitations

- Review and delay results show association, not cause. Late orders may also differ by region, category or seller.
- Customers who first ordered recently had little time to return, so the repeat rate is understated.
- Seasonality rests on one comparable year (Jan-Aug 2017 vs 2018).
- Revenue is GMV. There is no commission or cost data.

## Author

Yadnyesh| [LinkedIn](https://www.linkedin.com/) | email