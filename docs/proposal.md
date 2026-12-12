# Umuganda QR Attendance and Reporting System
_Project proposal · Oracle Database and PL/SQL_

## 1. Title and Problem
Umuganda, Rwanda's monthly community work, still depends on paper attendance sheets and verbal reports passed from village to cell, sector and district. Sheets are lost, names are duplicated or misspelled, and consolidation is slow, so local leaders cannot quickly see who took part, what was done and what is lacking. This project builds an Oracle and PL/SQL database in which every resident has a QR code that is scanned at the session, and attendance, tasks, materials and challenges are recorded and reported automatically. It serves residents, village leaders and sector and district officials.

## 2. Users and Roles
- **Resident:** views their own QR code, attendance history and upcoming sessions; cannot see anyone else's records.
- **Village leader:** opens a session, scans QR codes, and records tasks, materials and challenges for their own village only.
- **Sector or district officer:** reviews and approves reports and views dashboards for their area; cannot edit attendance.
- **System administrator:** creates accounts, assigns roles, activates or deactivates users and manages reference data.

Every action checks the user's role in PL/SQL and an inactive account cannot do anything.

## 3. Real Data
Main source: the Rwanda administrative divisions dataset on GitHub (github.com/knowbee/rwanda). It lists the provinces, districts, sectors, cells and villages of Rwanda and holds 14,837 villages (with 2,148 cells, 416 sectors and 30 districts). Supporting source: HOTOSM Rwanda populated places on the Humanitarian Data Exchange (data.humdata.org/dataset/hotosm_rwa_populated_places), used to check place names and add locations. Both are public and free. The raw files are loaded into staging tables, cleaned with PL/SQL, and rejected rows are kept with the reason. Because individual attendance is not published, residents, sessions and attendance records will be generated on top of these real villages.

## 4. Business Rules
- A resident can be scanned only once per Umuganda session.
- Only the leader of a village can record attendance and tasks for that village's sessions.
- Attendance can be recorded only while the session is open, on its scheduled date.
- An invalid or expired QR code, or an inactive account, is rejected with a clear error message.
- Materials used in a session cannot exceed the materials allocated to it.
- A session report can be submitted only after attendance, at least one task and materials are recorded, and an approved report can no longer be changed.

## 5. Questions the System Will Answer
- What is the monthly attendance rate for each village, cell, sector and district?
- Which residents have missed three or more sessions in a row?
- How many planned tasks were completed, by district and month?
- Which materials are used most, and where do shortages occur?
- Which challenges are reported most often, and where?
- What attendance can be expected next month in each district?
