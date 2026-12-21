# Olist E-commerce Analytics: Project Checklist (4 Weeks)

## Phase 0: Setup (Day 1)
- [X] Install Python 3.10+, Jupyter/VS Code
- [X] Install libraries: pandas, numpy, matplotlib, seaborn, sqlalchemy, psycopg2-binary
- [X] Install PostgreSQL + pgAdmin/DBeaver
- [X] Install Power BI Desktop (Windows)
- [X] Install Git, create GitHub account
- [X] Create repo `olist-ecommerce-analysis` and clone it
- [ ] Create folders: data/raw, data/processed, notebooks, sql, dashboard/screenshots, reports, docs
- [X] Add .gitignore (data/raw/, .ipynb_checkpoints/, __pycache__/)
- [X] Download the 9 CSVs from Kaggle into data/raw/
- [X] Write README v1 (title, business problem, 6 questions)
- [X] First commit and push

## Phase 1: Understand the Data (Days 2-3)
- [X] Understand table relationships (orders is the center table)
- [X] Note: customer_id is unique per order, use customer_unique_id for repeat rate
- [X] Note: one order can have multiple items and multiple payment rows (risk of duplicate revenue)
- [X] Note: some orders have multiple reviews
- [X] Note: 2016 data is tiny, late 2018 is incomplete
- [X] Decide which order statuses count as revenue (usually delivered)
- [X] Draw ER diagram (draw.io) and save to repo
- [X] Write data dictionary in docs/data_dictionary.md
- [X] Can explain how to go from customer to products and reviews

## Phase 2: Data Cleaning in Python (Days 4-8)
Notebook: 01_data_cleaning.ipynb
- [X] Orders table cleaning and feature engineering
- [X] Customers table cleaning and feature engineering
- [X] Products table cleaning and feature engineering
- [ ] Geolocation table cleaning and feature engineering
- [ ] Orders_review table cleaning and feature engineering
- [ ] Orders_Items table cleaning and feature engineering
- [ ] Order_Payments table cleaning and feature engineering
- [ ] Sellers table cleaning and feature engineering
- [X] Product_Category_Name_Translation table cleaning and feature engineering
- [ ] For each table run: shape, info(), isnull().sum(), duplicated().sum(), describe()
- [ ] orders: convert 5 timestamps to datetime, check null delivery dates vs status
- [ ] order_items: check price/freight outliers and negatives
- [ ] payments: check payment types, handle zero-value rows
- [ ] reviews: remove duplicates per order (keep latest), check score range 1-5
- [ ] customers: standardize city/state, confirm customer_unique_id
- [ ] sellers: standardize city/state
- [ ] products: fill missing categories with "unknown", drop mostly-null columns
- [ ] translation: merge English category names
- [ ] geolocation: aggregate to one lat/long per zip prefix
- [ ] Create delivery_days
- [ ] Create delay_days
- [ ] Create is_late
- [ ] Create order_month
- [ ] Create order_value (price + freight per order)
- [ ] Write cleaning log after each table (Issue, Decision, Reason)
- [ ] Export clean files to data/processed/
- [ ] Commit after each table/step
- [ ] Notebook runs top to bottom without errors

## Phase 3: EDA (Days 9-11)
Notebook: 02_eda.ipynb
- [ ] Monthly orders and revenue trend
- [ ] Order status distribution
- [ ] Top 10 categories by revenue and by orders
- [ ] Payment type split and installments
- [ ] Review score distribution
- [ ] Delivery days distribution, actual vs estimated
- [ ] Late delivery % by state
- [ ] Review score: on-time vs late, and by delay bucket (1-3, 4-7, 7+ days)
- [ ] Orders by state/city (top 10)
- [ ] Repeat vs one-time customers (first look)
- [ ] One takeaway sentence under every chart
- [ ] Write EDA summary at the end
- [ ] Save key charts to reports/figures or dashboard/screenshots
- [ ] Commit

## Phase 4: SQL Layer (Days 12-18)
Database setup (Day 12)
- [ ] Create database `olist`
- [ ] Write 00_schema.sql (tables, data types, PKs, FKs)
- [ ] Load cleaned CSVs (COPY / pgAdmin import / df.to_sql)
- [ ] Verify row counts match pandas

Queries (Days 13-17)
- [ ] 01_kpi_queries.sql: revenue, orders, AOV by month, MoM growth (DATE_TRUNC, LAG)
- [ ] 02_product_seller.sql: top categories/sellers, Pareto (SUM OVER, RANK, cumulative %)
- [ ] 03_customer_retention.sql: repeat rate, cohort retention (CTEs)
- [ ] 04_rfm.sql: RFM segments (NTILE, CASE WHEN)
- [ ] 05_delivery_satisfaction.sql: delay buckets vs reviews, worst states
- [ ] Aggregate items/payments to order level in a CTE before joining
- [ ] Comment each query with the business question it answers

Views (Day 18)
- [ ] vw_monthly_kpis
- [ ] vw_category_performance
- [ ] vw_seller_performance
- [ ] vw_customer_rfm
- [ ] vw_cohort_retention
- [ ] vw_delivery_performance
- [ ] Save all in 04_views.sql
- [ ] Cross-check SQL results against pandas
- [ ] Commit

## Phase 5: Power BI Dashboard (Days 19-24)
Model (Day 19)
- [ ] Connect to PostgreSQL / import views
- [ ] Build star-style model (fact + date, customer, product, seller dimensions)
- [ ] Create proper Date table

DAX measures (Day 20)
- [ ] Total Revenue
- [ ] Total Orders
- [ ] AOV
- [ ] Late Delivery %
- [ ] Avg Review
- [ ] Repeat Rate
- [ ] MoM Growth %

Pages (Days 21-23)
- [ ] Page 1 Executive Summary: KPI cards, revenue trend, top 5 categories
- [ ] Page 2 Sales and Products: category bar, Pareto, seller ranking
- [ ] Page 3 Customers and Retention: RFM chart, cohort matrix, repeat rate by state
- [ ] Page 4 Delivery and Satisfaction: delay vs rating, state map, late % trend
- [ ] Add slicers (year, state, category)
- [ ] Consistent colour palette, page titles, takeaways
- [ ] Navigation buttons and tooltips

Finish (Day 24)
- [ ] Test every slicer
- [ ] Verify dashboard numbers match SQL
- [ ] Export page screenshots to dashboard/screenshots/
- [ ] Save .pbix file (publish if possible, or record a demo video)
- [ ] Commit

## Phase 6: Insights and Recommendations (Days 25-27)
- [ ] Write 4-5 findings: Finding (with number), Why it matters, Recommendation, Estimated impact
- [ ] Late delivery vs review score finding
- [ ] Top 20% sellers revenue share (Pareto) finding
- [ ] Low repeat rate finding
- [ ] Champions/RFM segment finding
- [ ] Impact estimate with stated assumptions
- [ ] Build 5-6 slide deck: Problem, Data and Approach, Findings, Recommendations, Impact, Next Steps
- [ ] Export deck as PDF to reports/

## Phase 7: GitHub Polish and Launch (Days 28-30)
- [ ] Finish README (title, problem, dataset, tools, approach, insights, screenshots, recommendations, how to run, contact)
- [ ] Add requirements.txt (pip freeze)
- [ ] Add ER diagram and data dictionary
- [ ] Clear noisy notebook outputs, keep key charts
- [ ] Check commit history is clean and meaningful
- [ ] Pin repo on GitHub profile
- [ ] Add repo link to resume and LinkedIn
- [ ] Write resume bullet with your real numbers
- [ ] Write and publish LinkedIn post (problem, 3 insights, screenshot, link)
- [ ] (Optional) Record a 2-minute walkthrough video

## Phase 8: Interview Preparation
- [ ] Why customer_unique_id instead of customer_id?
- [ ] How did I avoid duplicate revenue when joining payments?
- [ ] What cleaning decisions did I make and why?
- [ ] Explain cohort retention query step by step
- [ ] Why those RFM bins? What would I change?
- [ ] What are the data limitations (2016 gaps, 2 years only, no cost data)?
- [ ] What would I do next (forecasting, delivery-time prediction)?
- [ ] Prepare the 2-minute project explanation (Problem, Data, Approach, Insight, Recommendation, Impact)
- [ ] Revise SQL window functions and joins
- [ ] Revise basic statistics
- [ ] Revise DAX (CALCULATE, filter context)

## Final Deliverables
- [ ] Public GitHub repo with README
- [ ] 2 documented notebooks
- [ ] SQL files (schema, queries, views)
- [ ] Power BI .pbix + screenshots
- [ ] Insights deck (PDF)
- [ ] Resume bullet
- [ ] LinkedIn post

## Weekly Milestones
- [ ] Week 1: Repo, README draft, ER diagram, clean data, EDA done
- [ ] Week 2: Schema, 5 query files, views done
- [ ] Week 3: 4-page Power BI dashboard validated
- [ ] Week 4: Insights, deck, README, LinkedIn post, interview prep done