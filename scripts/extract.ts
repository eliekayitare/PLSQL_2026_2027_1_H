// Turns the two public sources into flat CSV files that Oracle reads through
// external tables (sql/geo/staging.sql). Nothing is cleaned here on purpose:
// every cleaning rule lives in PL/SQL so rejected rows keep their reason.
//
//   bun scripts/extract.ts <knowbee-rwanda-checkout> <hotosm populated_places.geojson>
//
// Sources:
//   https://github.com/knowbee/rwanda (MIT)  provinces > districts > sectors > cells > villages
//   https://data.humdata.org/dataset/hotosm_rwa_populated_places (ODbL, OpenStreetMap contributors)

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

const [repo, geojson] = process.argv.slice(2);
if (!repo || !geojson) {
  console.error("usage: bun scripts/extract.ts <rwanda-repo> <populated_places.geojson>");
  process.exit(2);
}

const out = resolve(import.meta.dir, "../data/raw");
mkdirSync(out, { recursive: true });

const csv = (v: unknown) => {
  const s = v === null || v === undefined ? "" : String(v);
  return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
};

// 1. Administrative divisions. The dataset is nested TypeScript objects.
const mod = await import(resolve(repo, "src/data/provinces/index.ts"));
const country: Record<string, Record<string, Record<string, Record<string, string[]>>>> = mod.Rwanda;
const villages = ["province,district,sector,cell,village"];
for (const [p, districts] of Object.entries(country))
  for (const [d, sectors] of Object.entries(districts))
    for (const [s, cells] of Object.entries(sectors))
      for (const [c, names] of Object.entries(cells))
        for (const v of names) villages.push([p, d, s, c, v].map(csv).join(","));
writeFileSync(join(out, "villages.csv"), `${villages.join("\n")}\n`);

// 2. HOTOSM populated places (points with district/sector names).
const fc = JSON.parse(readFileSync(geojson, "utf8"));
const places = ["osm_id,name,name_rw,place,province,district,sector,lon,lat"];
for (const f of fc.features) {
  const p = f.properties;
  const [lon, lat] = f.geometry?.type === "Point" ? f.geometry.coordinates : [null, null];
  places.push(
    [p.id, p.name, p.name_rw, p.place, p.adm1_name, p.adm2_name, p.adm3_name, lon, lat]
      .map(csv)
      .join(","),
  );
}
writeFileSync(join(out, "places.csv"), `${places.join("\n")}\n`);

console.log(`villages.csv: ${villages.length - 1} rows, places.csv: ${places.length - 1} rows`);
