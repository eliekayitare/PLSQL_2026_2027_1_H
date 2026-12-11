import pandas as pd

df = pd.read_csv("food_filtered.csv", low_memory=False)
print("Rows:", len(df))
print("Columns:", df.columns.tolist())
print("Rwanda:", df["countries_en"].str.contains("Rwanda", case=False, na=False).sum())
print("Missing sugar:", df["sugars_100g"].isna().sum())
print("Missing barcode:", df["code"].isna().sum())