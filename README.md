# Food Product Safety and Nutrition Monitoring System

| **Item**   | **Details**                                                                                                                                |
|------------|--------------------------------------------------------------------------------------------------------------------------------------------|
| Student    | Consolee Kibibi, 20251SEN208                                                                                                               |
| Branch     | 20251SEN208_consolee_kibibi_finalproject                                                                                                   |
| Course     | Database with PL/SQL                                                                                                                       |
| Instructor | Elie Kayitare                                                                                                                              |
| Database   | Oracle Database XE (pluggable database XEPDB1), schema FOOD_ADMIN                                                                          |
| Interface  | **Option A:** a simple Flask website (working/app.py) that calls the PL/SQL packages, plus a Python notebook for charts and the AI feature |

# 1. The problem

According to the National Institute of Statistics of Rwanda,
non-communicable diseases (hypertension, diabetes, obesity, stroke) are
a growing cause of death, and daily diet is one of the main causes.
Packaged food labels are hard to read. They can be in a foreign
language, use E-codes instead of names, or list additives most people
don't know.

This system stores packaged products, both made in Rwanda and imported.
It checks them against limits set by a nutritionist and raises alerts
for inspectors. It also gives consumers advice on how often to eat a
product, based on their health profile.

# 2. Users and roles

| **Role**     | **What they can do in the system**                                                            |
|--------------|-----------------------------------------------------------------------------------------------|
| CONSUMER     | Search a product by barcode, get weekly advice for their health profile, keep a watchlist     |
| INSPECTOR    | Search products, close alerts (a closing note is required), add inspection notes              |
| NUTRITIONIST | Change nutrient limits, read the forecast                                                     |
| ADMIN        | Activate or deactivate users, view the audit history, refresh the prediction, reload the data |

Every action first checks that the user exists, is active and has the
right role. Demo users: admin1, inspector1, nutri1, consumer1.

# 3. Business rules

| **\#** | **Rule**                                                                                             | **Where it is enforced**                                                           |
|--------|------------------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------|
| 1      | Sugar, salt and fat must be between 0 and 100 g per 100 g                                            | CHECK constraints, the cleaning view v_stg_clean, change_limit                     |
| 2      | A product above a nutrient limit gets an alert                                                       | Trigger trg_nutrition_alerts                                                       |
| 3      | A product containing a flagged additive gets an alert                                                | Trigger trg_additive_alert and the post-load step                                  |
| 4      | Only an inspector can close an alert, and a closing note is required                                 | food_safety_pkg.close_alert, constraint ck_alerts_closed, trigger trg_alert_closed |
| 5      | Only a nutritionist can change a limit, and every change is logged (old value, new value, who, when) | food_safety_pkg.change_limit, trigger trg_limit_history                            |
| 6      | An inactive user cannot perform any action                                                           | check_user / check_role in every package, plus the secure wrappers                 |
| 7      | Duplicate barcodes are rejected                                                                      | UNIQUE key on products.barcode, cleaning view                                      |

Starting limits (per 100 g): **sugar 22.5 g, salt 1.5 g, fat 17.5 g**.
These are the usual "high" thresholds in traffic-light food labelling.

# 4. Questions the system answers

| **\#** | **Question**                                                  | **Answered by**              |
|--------|---------------------------------------------------------------|------------------------------|
| Q1     | Which food categories have the highest average sugar?         | v_q1_category_sugar          |
| Q2     | Which brands have the most products flagged for high salt?    | v_q2_brand_salt              |
| Q3     | Which additives (E-codes) are the most common?                | v_q3_additives               |
| Q4     | Which countries sell the most high-sugar products?            | v_q4_country_sugar           |
| Q5     | How has the share of Nutri-Score A products changed per year? | v_q5_nutriscore_year         |
| Q6     | Which products on my watchlist have open alerts?              | food_safety_pkg.my_watchlist |

# 5. Dataset

- **Source:** Open Food Facts, official full export (free and public)

- **Link:**
  https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz

- **Size:** about 0.9 GB compressed, about 9 GB uncompressed,
  tab-separated

- **Total products:** 4,946,052, of which 305 are sold in Rwanda

## Preparing the working file

The scripts count.py, shrink.py and check_file.py are in working/ and
are run from that folder, next to raw_data/. The full file is too large
for a spreadsheet and too slow to load into Oracle in full. Python
(pandas) read it in chunks and kept:

- products sold in Rwanda, Kenya, Uganda, Tanzania, Burundi, DR Congo,
  South Africa, the UAE, India and China

- the 16 columns the project needs: code, product_name, brands,
  categories_en, countries_en, manufacturing_places, labels_en,
  created_datetime, energy_100g, fat_100g, sugars_100g, salt_100g,
  additives_n, additives_en, additives_tags, nutriscore_grade

The result, food_filtered.csv, has **50,673 rows**, including all 305
Rwandan products. Python only filtered rows and columns. All the
cleaning is done in PL/SQL.

![count.py: 4,946,052 products, 305 sold in Rwanda](screenshots/01_count.png)
*count.py: 4,946,052 products, 305 sold in Rwanda*

![check_file.py: 50,673 rows and 16 columns in food_filtered.csv](screenshots/02_check_file.png)
*check_file.py: 50,673 rows and 16 columns in food_filtered.csv*

The
raw .gz file is kept untouched and is not committed to Git because of
its size. Use the link above to download it.

# 6. Database design

24 tables, with primary keys, foreign keys, UNIQUE and CHECK
constraints.

| **Group**            | **Tables**                                                               |
|----------------------|--------------------------------------------------------------------------|
| Users                | roles, users, health_profiles                                            |
| Reference            | brands, categories, countries, labels, additives, nutriscore_grades      |
| Products             | products, nutrition_values (1-to-1 with products)                        |
| Links (many-to-many) | product_categories, product_countries, product_labels, product_additives |
| Rules                | nutrient_limits, alerts                                                  |
| History              | audit_log, limit_history                                                 |
| Users' data          | watchlist, inspection_notes                                              |
| Prediction           | predictions                                                              |
| Loading              | stg_products (all text), rejected_rows                                   |

**Main design choices:**

- **Staging is all text.** Raw files contain values like "abc" in number
  columns. Loading as text means no row fails on import, and PL/SQL
  decides what to keep.

- **Link tables use composite primary keys** for the many-to-many
  relationships (for example, a product with many additives).

- **Energy is stored in kcal.** The file has kJ, so cleaning divides by
  4.184.

- **No NULL nutrition values** in the clean tables. Incomplete products
  are rejected with a reason, never deleted.

- **Two "Rwanda" flags:** is_local (made in Rwanda, from
  manufacturing_places) and sold_in_rwanda (from the countries list).
  Being sold in Rwanda doesn't mean a product is made there.

![ER diagram (part 1)](screenshots/03_er_diagram_1.png)
*ER diagram (part 1)*

![ER diagram (part 2)](screenshots/04_er_diagram_2.png)
*ER diagram (part 2)*

![ER diagram (part 3)](screenshots/05_er_diagram_3.png)
*ER diagram (part 3)*

# 7. Loading and cleaning
1.  food_filtered.csv was imported into stg_products with the SQL
    Developer import wizard (columns matched by name).

2.  The view v_stg_clean converts the text and gives every row either a
    rejection reason or none. When a row has several problems, it gets
    the reason for the first rule it fails.

3.  data_load_pkg loads the accepted rows with **BULK COLLECT and
    FORALL** (batches of 2,000) and stores every rejected row in
    rejected_rows with its reason. A custom exception, e_empty_staging,
    stops the load if the CSV was never imported.

## Load report

|            | **Rows**   |
|------------|------------|
| Staging    | 50,673     |
| **Loaded** | **16,841** |
| Rejected   | 33,832     |

| **Rejection reason**                       | **Rows** |
|--------------------------------------------|----------|
| Missing or non-numeric nutrition values    | 27,129   |
| Missing product name                       | 5,726    |
| Invalid barcode (must be 8 to 14 digits)   | 536      |
| Nutrient value out of range 0-100 (rule 1) | 213      |
| Energy inconsistent with fat and sugar     | 206      |
| Energy value out of range                  | 22       |
| Duplicate barcode (rule 7)                 | 0        |

16,841 + 33,832 = 50,673, so no row was lost.

## Data problems found and how they were handled

| **Problem**                                                      | **Decision**                                                                                             |
|------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------|
| 58% of rows have no sugar value                                  | Rejected with a reason (no NULLs in clean tables)                                                        |
| Energy in kJ                                                     | Converted to kcal (÷ 4.184)                                                                              |
| Nutri-Score in lowercase, plus unknown and not-applicable        | Converted to uppercase A to E, other values stored as NULL. Only about 16% of products have a real grade |
| Several categories, countries, labels or additives in one cell   | Split into the link tables                                                                               |
| Barcodes shorter than 8 digits                                   | Rejected                                                                                                 |
| A product with 42 g fat but only 69 kcal (physically impossible) | New consistency rule: reject when energy is below half of what fat and sugar imply. It rejected 206 rows |
| manufacturing_places almost always empty                         | Added sold_in_rwanda next to is_local                                                                    |

After cleaning: **58 products sold in Rwanda** (2 of them made in
Rwanda) and 16,783 other products.

![Load report: 50,673 in staging, 16,841 loaded, 33,832 rejected](screenshots/06_load_report.png)
*Load report: 50,673 in staging, 16,841 loaded, 33,832 rejected*

![Rejection reasons](screenshots/07_rejected_reasons.png)
*Rejection reasons*

# 8. PL/SQL objects and the website

**Easy way to use the system: Option A, a simple website
(`working/app.py`, Flask).** It has no rules of its own. Every button
calls a PL/SQL procedure, which checks the user's role and active status
first. Changing a rule never needs website code.

| **Object**                                                        | **Type**  | **Purpose**                                                                                     |
|-------------------------------------------------------------------|-----------|-------------------------------------------------------------------------------------------------|
| data_load_pkg                                                     | package   | reset_data, load_products, load_links, print_report, run_all                                    |
| food_safety_pkg                                                   | package   | search_product, close_alert, change_limit, set_user_active, add_watchlist, my_watchlist, advice |
| staff_pkg                                                         | package   | add_inspection_note (inspector), view_audit (admin)                                             |
| prediction_pkg                                                    | package   | run_prediction, show_forecast (nutritionist only)                                               |
| run_prediction_secure                                             | procedure | Admin-only wrapper to refresh the forecast, logged                                              |
| run_load_secure                                                   | procedure | Admin-only wrapper to reload the data, logged                                                   |
| trg_nutrition_alerts                                              | trigger   | Rule 2: opens an alert when a nutrient goes above its limit (no duplicates for open alerts)     |
| trg_additive_alert                                                | trigger   | Rule 3: opens an alert when a product is linked to a flagged additive                           |
| trg_limit_history                                                 | trigger   | Rule 5: saves old value, new value, who and when, and writes to audit_log                       |
| trg_alert_closed                                                  | trigger   | Fills the closing date and writes to audit_log                                                  |
| v_stg_clean, v_product_tokens                                     | views     | Cleaning rules, splitting of list columns                                                       |
| v_q1 to v_q5, v_alert_summary, v_yearly_share, v_prediction_chart | views     | Answers, charts, prediction, AI feature                                                         |
| app.py                                                            | website   | Option A interface: one form, every action calls one of the procedures above                    |

PL/SQL features used: procedures, functions, cursors, packages,
triggers, custom exceptions with clear error messages, and BULK COLLECT
with FORALL.

## Error messages users see

| **Situation**                   | **Message**                                            |
|---------------------------------|--------------------------------------------------------|
| Unknown user                    | ERROR: User not found.                                 |
| Inactive user                   | ERROR: Your account is inactive. No action is allowed. |
| Wrong role                      | ERROR: Your role is not allowed to do this action.     |
| Closing an alert without a note | ERROR: A closing note is required to close an alert.   |
| Limit outside 0 to 100          | ERROR: Value must be between 0 and 100.                |
| Unknown barcode or alert        | ERROR: Record not found.                               |

![Website: inspector1 closes an alert with a note](screenshots/08_website.png)
*Website: inspector1 closes an alert with a note*

# 9. Innovation: weekly advice by health profile

Each consumer has a health profile with its own limits:

| **Profile**  | **Sugar limit (g/100 g)** | **Salt limit (g/100 g)** |
|--------------|---------------------------|--------------------------|
| HEALTHY      | 22.5                      | 1.5                      |
| DIABETES     | 5.0                       | 1.5                      |
| HYPERTENSION | 22.5                      | 0.3                      |
| OBESITY      | 12.5                      | 1.5                      |

food_safety_pkg.advice compares the product with the user's profile:

- nothing high: Within your limits: fine to eat regularly.

- one nutrient high: One nutrient is high for your profile: at most 3
  times a week.

- both high: Sugar and salt are both high for your profile: at most once
  a week.

The same product can get different advice for a healthy person and a
diabetic. The thresholds are starting values, and a nutritionist can
change them.

![Same product, different advice for HEALTHY and DIABETES](screenshots/09_advice_profiles.png)
*Same product, different advice for HEALTHY and DIABETES*

# 10. Answers and findings

After cleaning, there are 12,767 open alerts: FAT 5,242, SUGAR 3,343,
SALT 3,326, ADDITIVE 856 (one additive alert per product).

**Finding 1: sugar is concentrated in sweet categories.** Sugars (77.3
g/100 g), honeys (69.9 g), sweeteners (69 g) and candies (58.5 g) lead
Q1. Sweet spreads, which people eat daily, average 57.4 g across 140
products, far above the 22.5 g limit.

**Finding 2: a few imported brands have the most high-salt products.**
Woolworths (121 alerts) and Maggi (111) lead, followed by Haldiram's
(64) and Lay's (48). These counts describe this dataset, not each
brand's full range.

**Finding 3: India, South Africa and the UAE sell the most high-sugar
products** (1,986, 622 and 562). This reflects the countries chosen when
the file was filtered.

**Also:** citric acid (E330) is the most common additive (1,476
products). Sodium benzoate (E211), one of the flagged additives, appears
in 433 products.

**Caveats:**

- Q5 is noisy. Only graded products count, and early years are tiny (10
  products in 2012). The share of grade A moves between about 7.5% and
  25% with no clear trend.

- Q1 includes ingredient categories (sugars, honeys) as well as ready
  foods.

- Some additive codes mean the same thing (E322 and E322I are both
  lecithin).

![Q1: average sugar by category](screenshots/10_chart_q1.png)
*Q1: average sugar by category*

![Q2: brands with the most high-salt alerts](screenshots/11_chart_q2.png)
*Q2: brands with the most high-salt alerts*

![Q3: most common additives](screenshots/12_chart_q3.png)
*Q3: most common additives*

![Q4: countries selling the most high-sugar products](screenshots/13_chart_q4.png)
*Q4: countries selling the most high-sugar products*

# 11. Prediction

**Target:** the yearly share of new products above the sugar limit.
v_yearly_share reads the limit from nutrient_limits, so the prediction
follows the nutritionist's limit.

**Training data:** only years with at least 400 products (2018 to 2026).
Earlier years have 10 to 132 products, so their shares are noise.

**Two methods**, tested with a backtest (each method predicts 2021 to
2026 using only earlier years):

| **Method**                                     | **Average error (percentage points)** |
|------------------------------------------------|---------------------------------------|
| **3-year moving average**                      | **2.2**                               |
| Linear regression (REGR_SLOPE, REGR_INTERCEPT) | 2.6                                   |

**Forecast for 2027:** 19.32% (moving average); linear gives 18.86%.
About 1 in 5 new products is expected to exceed the sugar limit. The
difference between the two methods is small, and errors reached 5 to 6
points in 2021 to 2023, so this is a rough guide.

![Q5: share of Nutri-Score A per year](screenshots/14_chart_q5.png)
*Q5: share of Nutri-Score A per year*

# 12. Ask your system (AI feature)

**Notebook:** working/ask_system.ipynb. **Model:** llama3.2 (3B),
running locally with Ollama. It's free and offline.

How it works:

1.  The user types any question in plain words. Questions are not
    hard-coded.

2.  The AI chooses one of 7 allowed views, or NONE.

3.  Python builds the SQL itself (SELECT \* FROM view ...). The AI never
    writes SQL, so injection is not possible.

4.  The data is read by food_reader, a user with SELECT on 7 views only.
    It cannot insert, update or delete anything.

5.  The rows and the summary line are printed straight from the
    database. The AI only understands the question and chooses the view,
    so it cannot invent or misread a number.

6.  An unrelated question gets: "Sorry, I don't have that information in
    my database."

## Testing for over- and under-confidence

The router was given 42 labelled example questions (34 about the data, 8
unrelated). They were split 80/20: 33 shown to the AI as examples, 9
kept hidden as a test.

| **Result on the hidden 20%**                | **Value** |
|---------------------------------------------|-----------|
| Correct                                     | 9 / 9     |
| Overconfident (unrelated question answered) | 0         |
| Underconfident (valid question refused)     | 0         |
| Wrong view                                  | 0         |

The hidden test has only 9 questions, so treat this as a rough check,
not a precise score.

![Ask your system: answer, refusal and blocked DELETE](screenshots/15_ask_system.png)
*Ask your system: answer, refusal and blocked DELETE*

# 13. Charts (live)
The charts are cells in the same notebook. Each one re-reads the views
through food_reader, so a change committed in SQL shows up when the cell
is run again.

**Live demo:**

1.  Run the "Alerts by type and status" chart cell (v_alert_summary).

2.  On the website, log in as inspector1 and close an open alert with a
    note (or call food_safety_pkg.close_alert in SQL Developer).

3.  Re-run the chart cell. The CLOSED bar goes up by 1 and the OPEN bar
    goes down by 1.

# 14. How to run from scratch

**Step 0, as SYSTEM in local XE:**

```
ALTER SESSION SET CONTAINER = XEPDB1;
CREATE USER food_admin IDENTIFIED BY food123 DEFAULT TABLESPACE users
QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE TO food_admin;
```

Connect as food_admin (host localhost, port 1521, service name XEPDB1).
Then, as food_admin, in this order:

| **File**                             | **Contents**                                                                                                                                    |
|--------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------|
| 01_create_tables.sql                 | All tables, keys and constraints                                                                                                                |
| 02_reference_data.sql                | Roles, users, Nutri-Score grades, health profiles, nutrient limits                                                                              |
| Import                               | Import food_filtered.csv into STG_PRODUCTS (SQL Developer, Import Data, match by name)                                                          |
| 03_cleaning_views_and_load_pkg.sql   | v_stg_clean, v_product_tokens, data_load_pkg                                                                                                    |
| 04_triggers.sql                      | The 4 triggers. They must exist before the load, because they create the nutrient alerts                                                        |
| 05_food_safety_pkg.sql               | Main package                                                                                                                                    |
| 06_prediction.sql                    | v_yearly_share, prediction_pkg, v_prediction_chart                                                                                              |
| 07_staff_pkg_and_secure_wrappers.sql | Inspection notes, audit view, run_prediction_secure, run_load_secure                                                                            |
| 08_question_views_and_ai_reader.sql  | Q1 to Q5 views, v_alert_summary, grants to food_reader. The CREATE USER food_reader lines are commented out and must be run as SYSTEM in XEPDB1 |
| 09_post_load_and_tests.sql           | Steps after each load, plus demo tests (commented)                                                                                              |

**After every load** (run_load_secure('admin1')), run the post-load
steps in file 09: the sold_in_rwanda update and the additive alerts. Do
not insert nutrient alerts by hand, because the trigger already creates
them. Then refresh the forecast with run_prediction_secure('admin1').

**Notebook** (Ollama and Oracle must both be running):

```
py -m pip install oracledb requests notebook pandas matplotlib
ollama pull llama3.2
py -m notebook
```

**Website** (run inside working/, then open http://localhost:5000;
Oracle must be running):

```
py -m pip install flask oracledb
py app.py
```

# 15. Repository structure

```
README.md
20251SEN208_consolee_kibibi.pdf (report)
01_create_tables.sql ... 09_post_load_and_tests.sql
working/
ask_system.ipynb (AI feature and charts)
count.py shrink.py check_file.py (data preparation)
app.py (website, Option A)
screenshots/
01_count.png ... 15_ask_system.png
```
