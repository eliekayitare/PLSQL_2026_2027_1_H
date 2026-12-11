import pandas as pd

f = "../raw_data/en.openfoodfacts.org.products.csv.gz"
total = 0
rwanda = 0

for chunk in pd.read_csv(f, sep="\t", usecols=["code", "countries_en"],
                         chunksize=200000, low_memory=False,
                         on_bad_lines="skip", compression="gzip"):
    total += len(chunk)
    rwanda += chunk["countries_en"].str.contains(
        "Rwanda", case=False, na=False).sum()

print("Total products:", total)
print("Rwanda products:", rwanda)












