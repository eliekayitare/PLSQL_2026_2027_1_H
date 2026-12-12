# Presentation UI and Oracle connection guide

This project includes a small Streamlit UI. It connects to Oracle from your computer, displays live database views, asks questions through the read-only question feature, and calls the existing PL/SQL packages for changes. The presentation UI does not replace the database rules.

## What you need

- The project folder, including `streamlit_app.py`, `sql/`, and `data/raw/AWS_Honeypot_marx-geo.csv`.
- An Oracle Database 19c or later connection (your course database is fine).
- Permission from the Oracle DBA to create the project schema objects, database accounts, trusted context, and server directory used by the external table.
- Python 3.10 or later on the computer that will run the UI.

## Connect the project schema to Oracle

1. Ask the DBA for the Oracle host, port, and **service name**. For example, if SQL Developer connects to host `db.example.edu`, port `1521`, service `orclpdb1`, the Python DSN is `db.example.edu:1521/orclpdb1`. The DSN format is an Oracle Easy Connect string; SQL Developer's JDBC URL may use a different syntax. See the [python-oracledb connection guide](https://python-oracledb.readthedocs.io/en/stable/user_guide/connection_handling.html).
2. In SQL Developer, connect as the project schema owner. Run `sql/install.sql` using **Run Script (F5)**. The schema owner needs the context creation permission described at the top of `sql/03_security_pkg.sql`.
3. The external table reads from the database server's disk, not your laptop. Give the DBA the CSV file and ask them to place it in a server folder Oracle can read. Ask them to create `DATA_DIR` for that folder and grant the project schema `READ` and `WRITE` on the directory. Use the example in `README.md`, then run `sql/07_external_table.sql` as the project schema owner.
4. Run `sql/bootstrap_admin.sql` as the schema owner to create the first in-system `SYSTEM_ADMIN` account. This is a separate username/password from the Oracle schema login.
5. Have the DBA create the two small Oracle connection accounts below (choose different strong passwords), and grant `CREATE SESSION`. Then run `sql/10_view_only_grants.sql` as the project schema owner. The reader gets `SELECT` only on approved views and a narrow read-only login package. The writer gets `EXECUTE` on the PL/SQL action packages and no direct table DML.

   ```sql
   CREATE USER CYBER_AI_READER IDENTIFIED BY "<reader-password>";
   GRANT CREATE SESSION TO CYBER_AI_READER;
   CREATE USER CYBER_ANALYST_WRITER IDENTIFIED BY "<writer-password>";
   GRANT CREATE SESSION TO CYBER_ANALYST_WRITER;
   ```

6. Log in once in SQL Developer as the initial application admin and use `CYBER_UI_PKG.REGISTER_USER` to create a presentation account with a suitable role, for example `SECURITY_ANALYST`. The login name you enter in the Streamlit sidebar is an **application** account. Oracle checks it and its role on every action. In SQL Developer, enable `DBMS Output` (or use SQLcl with `SET SERVEROUTPUT ON`) and run:

   ```sql
   SET SERVEROUTPUT ON
   BEGIN
     cyber_ui_pkg.login('YOUR_ADMIN_USERNAME','YOUR_ADMIN_PASSWORD');
     cyber_ui_pkg.register_user('PRESENTER','<12-or-more-character-password>','SECURITY_ANALYST');
     COMMIT;
   END;
   /
   ```

   Replace both example credentials before running. This is a one-time app-account setup step.

## Start the presentation UI

Open PowerShell in the project folder:

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
Copy-Item .env.example .env
notepad .env
```

In `.env`, set the reader/writer DSN and the database passwords you just created. For a course server, both DSNs normally use the same host and service name. Keep `.env` private; it is ignored by Git. A DSN example is `db.example.edu:1521/orclpdb1`.

Then start the app:

```powershell
streamlit run streamlit_app.py
```

If PowerShell blocks environment activation, skip the activation line and run `.\.venv\Scripts\python.exe -m pip install -r requirements.txt` followed by `.\.venv\Scripts\python.exe -m streamlit run streamlit_app.py`.

Streamlit opens a local page in your browser. Sign in on the left using the application account from step 6. The technical Oracle reader/writer passwords stay in `.env`; don't type them into the application sign-in box. Streamlit's official install and run steps are in the [Streamlit documentation](https://docs.streamlit.io/get-started/installation/command-line).

## Optional local AI model

For a local natural-language model, install [Ollama](https://ollama.com/) and download the model named in `.env` (default `llama3.2:3b`) with `ollama pull llama3.2:3b`. Keep the Ollama service running while presenting. If Ollama is unavailable, the app gives a short deterministic answer based on the same approved Oracle view. The first answer can take about a minute on a CPU-only computer while the model loads. Questions use fixed, allowlisted `VW_AI_*` queries; user text is never inserted into SQL. The AI connection starts a read-only transaction and cannot change data.

## A simple presentation flow

1. **Dashboard:** show the live count, recorded date range, countries, protocols, and daily trend. Explain that the data is historical honeypot telemetry from 2013.
2. **Ask the system:** try “Which countries have the most recorded events?” or “How many rows were rejected?” The answer cites the view used.
3. **Forecast:** compare the last-day method and trailing seven-day mean, then save the lower-MAE forecast. Oracle stores the method, user, date, and threshold; a database trigger checks whether an alert is needed.
4. **Investigations:** open an incident, add a note, or request a status change with a reason. Try an invalid transition to show the clear PL/SQL error, then choose a valid action. Acknowledge an open alert if one exists.
5. **Import data:** run the external-table load **once** after confirming the CSV is in the Oracle server's `DATA_DIR`. Wait for the status `PROMOTED` (about 451,581 rows loaded, 0 rejected); do not refresh or click again while it runs, because a second run loads the data twice. Importing requires the administrator or a data importer, not the analyst account. It may take several minutes for the full CSV.

For live Q&A, the application account needs a report role (`SECURITY_ANALYST`, `IT_ADMIN`, `SYSTEM_ADMIN`, `DATA_IMPORTER`, or `DECISION_MAKER`). Investigation actions require an analyst, IT admin, or system admin; importing requires a data importer or system admin. Oracle packages enforce those role limits even if someone skips the UI.

The scripts were tested on Oracle Database 21c Express Edition (see `FIXES.md`). On your own local XE you can act as the DBA: run `sql/00_dba_setup_local_xe.sql` as SYS, then the install scripts as `CYBER_OWNER`, then `sql/create_admin_and_user.sql` to create the first administrator and an analyst account in one step. The app finds the packages and views through `CYBER_SCHEMA` in `.env` (default `CYBER_OWNER`). For troubleshooting, confirm you can connect to the same service in SQL Developer, that `sql/install.sql`, `sql/07_external_table.sql`, and `sql/10_view_only_grants.sql` completed successfully, and that the Oracle server can read the CSV in `DATA_DIR`.
