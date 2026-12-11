/* Task 30: 30_fix_ai_returns_view.sql
   I fix the view the AI reads for return rates. Products with fewer
   than 500 units bought, or none bought, would give empty or
   misleading rates, so the AI view keeps only products with at
   least 500 units bought. My analysis view stays the same. */

CREATE OR REPLACE VIEW v_ai_product_returns AS
SELECT stock_code, description, bought_qty, returned_qty, return_rate_pct
FROM v_q3_product_returns
WHERE bought_qty >= 500;