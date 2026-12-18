# Data Dictionary 

## Orders
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|
| order_id|str| Unique Order IDs | e481f51cbdc54678b7cc49136f2d6af7 | Random 32 AlphaNumeri values| No | PK | Unique identifier for each order |
| customer_id | str | customer of particular order | 9ef432eb6251297304e76186b10a928d	 | Random 32 AlphaNumeri values | No | FK | This is the customer if of the customer associated with this particular order |
| order_status |str| Shows the status of order | delivered |[  'delivered',    'invoiced',     'shipped',  'processing', 'unavailable', 'canceled',     'created',    'approved'] | No | No | Will help in identifying the reviews vs cancellation ratio|
| order_purchase_timestamp |str| Purchasing datetime | 2017-10-02 10:56:33 | (2016-09-04 21:15:19) to (2018-10-17 17:30:18) | No | No | |
| order_approved_at |str| Order Approval time | 2017-10-02 11:07:15 |  (2016-09-15 12:16:38) to (2018-09-03 17:40:06) | No | No | |
| order_delivered_carrier_date |str| Delivered to carrier |2017-10-04 19:55:00 | 2016-10-08 10:34:01 to 2018-09-11 19:48:28 | No | No | |
| order_delivered_customer_date |str| Delivered to customer date | 2017-10-10 21:25:13	 | 2016-10-11 13:46:32 to 2018-10-17 13:22:46 | No | No | |
| order_estimated_delivery_date |str| Estimated delivery date | 2017-10-18 00:00:00 |  2016-09-30 00:00:00 to 2018-11-12 00:00:00 | No | No | | 

## Customers
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|
| customer_id | str | id associated with order | 06b8999e2fba1a1fbc88172c00ba8bc7 | Random 32 values | No | PK | |
| customer_unique_id | str | Unique customer id | 861eff4711a542e4b93843c6dd7febb0 | Randome 32 characters | No | | Can be used to identiy unique customers  and used to identify repeat customers| 
| customer_zip_code_prefix | int | prefix of  gelocation | 14409 | 1003 to 99990 | No | Fk | |
| customer_city | str | customer's city | franca | No range | No | No | |
| customer_state| str | customer's state | SP | No range | No | No | |

## Sellers
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

## Products
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

## Order_Items
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

## Order_Payments
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

## Order_Reviews
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

## Geolocation
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

## Product_Category_Name_Translation
| Column Name | Data Type | Description | Example Value | Allowed values / range | Nullable? | Key type |  Notes | 
|---|---|---|---|---|---|---|---|

