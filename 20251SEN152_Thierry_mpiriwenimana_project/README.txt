 Pharma Predict – Medicine Supply and Price Database

**Course:** INSY 8311 – Database Development with PL/SQL
**Project:** Final Project
**Student:** Thierry Mpiriwenimana
**Student ID:** 20251SEN152

1. Project Overview

Pharma Predict is an Oracle database application designed to manage medicine shipment information, monitor supply chain performance, analyse medicine prices, and forecast future price changes.

The system uses real-world medicine shipment and inflation datasets. PL/SQL is used to clean and process the data, enforce business rules, manage user access, record database activities, and generate forecasts.

It also includes a simple interface through which users can access reports and results. An additional AI feature allows users to ask questions about the database using ordinary language.

2. Main Objectives

The project aims to:

- Manage medicine shipment and supplier information.
- Clean and validate imported datasets using PL/SQL.
- Monitor shipment delays and transportation costs.
- Analyse medicine prices and their relationship with inflation.
- Forecast medicine prices for the next five years.
- Control database access through different user roles.
- Record important database changes using audit triggers.
- Allow users to retrieve information through a simple interface and an AI assistant.

3. User Roles

The system has three main roles:

| Role       | Responsibilities                                                                    |
| ---------- | ----------------------------------------------------------------------------------- |
| ADMIN      | Manages users, shipments, deliveries, forecasts, and reports.                       |
| ANALYST    | Manages shipment information, updates statuses, handles alerts, and runs forecasts. |
| PHARMACIST | Views shipments, reports, forecasts, and alerts.                                    |

Every important operation checks the user's account status and permissions before allowing access.

The system includes test accounts for checking different access levels, including an inactive account.

4. Data Sources

The project uses two datasets:

| Dataset               | Description                                                   | Records |
| --------------------- | ------------------------------------------------------------- | ------: |
| Medicine Supply Chain | Medicine shipments from 2006 to 2015 across 43 countries.     |  10,324 |
| World Bank Inflation  | Annual consumer price inflation data for different countries. |   8,971 |


The original CSV files are stored in the `data/` folder and are not modified during processing.

The datasets are accessed through Oracle external tables before being processed and transferred into the main database tables.

5. Database Structure

The database contains 15 main related tables and two external staging tables.

The tables are organised into the following groups:

| Category             | Main Tables                                                       |
| -------------------- | ----------------------------------------------------------------- |
| User Management      | ROLES, APP_USERS                                                  |
| Reference Data       | COUNTRIES, VENDORS, MANUFACTURING_SITES, PRODUCT_GROUPS, PRODUCTS |
| Main Records         | SHIPMENTS, INFLATION_RATES                                        |
| Analysis and Results | PRICE_FORECASTS, FORECAST_BACKTEST, ALERTS                        |
| Database Control     | LOAD_REPORT, REJECTED_ROWS, AUDIT_LOG                             |

Primary keys, foreign keys, unique constraints, and check constraints are used to maintain data integrity.

The `SHIPMENTS` table is the central table connecting the main supply chain information.

 6. Data Cleaning and Processing

The `PKG_DATA_CLEAN` package is responsible for importing, cleaning, and validating the raw data.

It processes records in batches using `BULK COLLECT` and `FORALL`, allowing large datasets to be handled efficiently.

The cleaning process includes:

- Rejecting records with invalid or zero unit prices.
- Identifying and removing duplicate records.
- Converting shipment dates into valid Oracle date formats.
- Handling missing transportation costs and shipment weights.
- Standardising country names.
- Identifying unusual prices, freight costs, and delivery dates.
- Keeping rejected records with their reasons for later review.

Data processing results:

| Dataset            | Records Read | Loaded | Rejected |
| ------------------ | -----------: | -----: | -------: |
| Medicine Shipments |       10,324 | 10,217 |      107 |
| Inflation          |        8,971 |  8,971 |        0 |

Rejected records are stored in the `REJECTED_ROWS` table instead of being permanently discarded.

7. PL/SQL Packages and Triggers

The project uses PL/SQL packages to organise database operations.

### Main Packages

| Package        | Purpose                                              |
| -------------- | ---------------------------------------------------- |
| PKG_DATA_CLEAN | Imports and cleans the datasets.                     |
| PKG_SECURITY   | Checks user accounts, roles, and permissions.        |
| PKG_USERS      | Creates, activates, and deactivates users.           |
| PKG_SUPPLY     | Manages shipments, deliveries, statuses, and alerts. |
| PKG_FORECAST   | Generates and evaluates price forecasts.             |
| PKG_APP        | Provides procedures for accessing system functions.  |

Database Triggers

Triggers automate important operations, including:

- Updating shipment status and calculating delivery delays.
- Preventing future delivery dates.
- Creating alerts for unusually high medicine prices.
- Identifying significantly delayed deliveries.
- Recording shipment changes.
- Recording user account changes.
- Keeping a history of alert resolutions.

The `AUDIT_LOG` table stores information about who performed an action, what changed, and when it happened.

## 8. Data Analysis and Findings

The system provides five main analytical views:

| Question                                               | Database View           |
| ------------------------------------------------------ | ----------------------- |
| Which medicines experienced the greatest price growth? | V_Q1_PRICE_GROWTH       |
| Which vendors have the most shipment delays?           | V_Q2_VENDOR_DELAYS      |
| What are the five-year price forecasts?                | V_Q3_FORECAST           |
| Which countries have the highest freight costs?        | V_Q4_FREIGHT_BY_COUNTRY |
| How are medicine prices related to inflation?          | V_Q5_PRICE_VS_INFLATION |

The analysis showed that:

- The median medicine price is lower than the average, indicating that some expensive products influence the overall average.
- Most shipments are delivered on time, although some experience significant delays.
- Ocean transportation has a longer average delivery time than the other analysed shipping methods.
- Medicine prices do not show a strong relationship with the inflation rates of receiving countries.

Additional statistical analysis and charts are available in the `charts/` folder and the `10_eda.sql` script.

9. Price Forecasting

The `PKG_FORECAST` package predicts average medicine prices for five future years.

Two forecasting methods are compared:

1. Linear Regression.
2. Three-year Moving Average.

The system uses historical data for training and the most recent three years for testing. It compares the models using MAE, RMSE, and R-squared.

The method with the lower RMSE is selected for the final forecast.

Forecast Results

| Product Group | Selected Method   | Forecast Result                     |
| ------------- | ----------------- | ----------------------------------- |
| ARV           | Moving Average    | 0.2189 USD per year                 |
| HRDT          | Linear Regression | Increases from 2.98 USD to 3.28 USD |

The forecasts are stored in `PRICE_FORECASTS`, while model evaluation results are stored in `FORECAST_BACKTEST`.

The system also creates an alert when the forecast indicates a price increase above 10% over five years.

These predictions are indicative and should not be treated as exact future prices.

10. AI Question and Answer Feature

The project includes an AI assistant in `notebooks/ask_pharma.ipynb`.

It allows users to ask questions about the database using normal language.

The assistant uses a locally installed Ollama model (`qwen2.5-coder:3b`) to generate SQL queries.

For security, the AI feature:

- Uses approved database views only.
- Allows SELECT queries only.
- Connects through a separate read-only database account.
- Limits query results to 50 records.
- Generates answers based on the actual results returned by Oracle.

This prevents the AI assistant from directly modifying or deleting database records.

11. Running the Project

### Requirements

Before running the project, install the following:

- Oracle Database 21c XE.
- Oracle SQL Developer.
- Python 3.10 or newer.
- Visual Studio Code or Jupyter Notebook.
- Ollama (for the AI feature).

Database Setup

Follow these steps in order:

| Step | File or Operation                                                                    | Connection        |
| ---- | ------------------------------------------------------------------------------------ | ----------------- |
| 1    | Run `00_setup_user.sql` and configure the database user and external data directory. | SYSTEM            |
| 2    | Run `01_tables.sql` to create the database tables.                                   | PHARMA            |
| 3    | Run `02_pkg_data_clean.sql` to create the data cleaning package.                     | PHARMA            |
| 4    | Run `03_security_and_rules.sql` to configure security and business rules.            | PHARMA            |
| 5    | Run `04_triggers.sql` to create the database triggers.                               | PHARMA            |
| 6    | Run `14_audit_alerts.sql` to configure alert audit history.                          | PHARMA            |
| 7    | Execute `PKG_DATA_CLEAN.RUN_ALL` to import and clean the datasets.                   | PHARMA            |
| 8    | Run `06_question_views.sql` to create the analytical views.                          | PHARMA            |
| 9    | Run `07_forecast.sql` and execute the forecasting procedure.                         | PHARMA            |
| 10   | Run `08_interface.sql` to create the application interface.                          | PHARMA            |
| 11   | Run `09_ai_user.sql` to configure the read-only AI account.                          | SYSTEM and PHARMA |
| 12   | Run `10_eda.sql` to perform additional statistical analysis.                         | PHARMA            |

Important:Update the placeholder passwords and external data directory in the setup scripts before execution. Do not upload real passwords to GitHub.

Accessing the System

After completing the database setup, enable output in SQL Developer and use the `PKG_APP` procedures to access the system.

For example, users can:

- Display available system operations.
- View vendor delivery performance.
- View price forecasts.
- Check active alerts.
- Generate data quality reports.

Each operation checks the user's permissions before displaying the requested information.

Running the Python Notebooks

Install the required Python libraries:

`pip install oracledb requests pandas numpy scipy scikit-learn matplotlib`

Open the notebooks in Visual Studio Code or Jupyter Notebook.

The database password is requested when connecting and is not stored in the notebook.

For the AI assistant, install and start Ollama and make sure the required model is available.



 Conclusion

Pharma Predict demonstrates how Oracle Database and PL/SQL can be used to manage real-world medicine supply chain information.

The project combines database design, data cleaning, user security, business rules, triggers, auditing, statistical analysis, and price forecasting in one system.

It also demonstrates how an AI assistant can be connected to an Oracle database while maintaining read-only access and protecting the underlying data.

The main goal is to make medicine supply and price information easier to manage, analyse, and understand.
