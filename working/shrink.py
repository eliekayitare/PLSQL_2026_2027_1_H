import pandas as pd

f = "../raw_data/en.openfoodfacts.org.products.csv.gz"
cols = ["code", "product_name", "brands", "categories_en",
        "countries_en", "manufacturing_places", "labels_en",
        "created_datetime", "energy_100g", "fat_100g",
        "sugars_100g", "salt_100g", "additives_n",
        "additives_en", "additives_tags", "nutriscore_grade"]

parts = []
for chunk in pd.read_csv(f, sep="\t", usecols=cols, chunksize=100000,
                         low_memory=False, on_bad_lines="skip",
                         compression="gzip"):
    keep = chunk[chunk["countries_en"].str.contains(
        "Rwanda|Kenya|Uganda|Tanzania|Burundi|Congo|South Africa|United Arab Emirates|India|China",
        case=False, na=False)]
    parts.append(keep)

result = pd.concat(parts)
result.to_csv("food_filtered.csv", index=False)
print(len(result), "rows saved")