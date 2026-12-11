SELECT 'cap=' || cap_pct || '% | payout=' ||
       ROUND(SUM(calc_payout(sum_insured, trigger_mm, exit_mm, season_rainfall_mm, cap_pct))) AS q3
FROM v_policy_season_rainfall
CROSS JOIN (SELECT 40 AS cap_pct FROM dual UNION ALL SELECT 60 FROM dual
            UNION ALL SELECT 80 FROM dual UNION ALL SELECT 100 FROM dual)
GROUP BY cap_pct ORDER BY cap_pct;