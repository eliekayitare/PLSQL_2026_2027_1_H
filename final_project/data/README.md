# Dataset notes

Bundled source file: `raw/AWS_Honeypot_marx-geo.csv`

- Original source: [AWS Honeypot Attack Data](https://www.kaggle.com/datasets/casimian2000/aws-honeypot-attack-data)
- Publisher account: `casimian2000`
- License shown on Kaggle: CC0 / public domain
- File size: about 48.85 MB
- Rows: 451,581
- Source period: 2013-03-03 through 2013-09-08
- Source file has 16 parsed fields, including a mostly blank trailing field caused by 83 malformed, unquoted `Washington, D.C.` location values.
- SHA-256 is recorded in `analysis_summary.json`.

The original CSV is retained unchanged. See `analysis_summary.json` for reproducible counts and the results of the targeted repair. The database ETL first stages the source fields and retains rejected records with reasons; it does not silently drop repeated rows.
