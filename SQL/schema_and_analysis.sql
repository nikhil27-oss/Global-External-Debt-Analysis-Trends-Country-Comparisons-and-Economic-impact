-- PostgreSQL 16 | Global External Debt Analysis
CREATE TABLE countries (
  country_code CHAR(3) PRIMARY KEY,
  country_name TEXT NOT NULL,
  region TEXT
);

CREATE TABLE external_debt (
  country_code CHAR(3) REFERENCES countries(country_code),
  year SMALLINT NOT NULL CHECK (year BETWEEN 1900 AND 2100),
  total_debt_usd_mn NUMERIC(18,2) CHECK (total_debt_usd_mn >= 0),
  imf_credit_usd_mn NUMERIC(18,2) CHECK (imf_credit_usd_mn >= 0),
  world_bank_usd_mn NUMERIC(18,2) CHECK (world_bank_usd_mn >= 0),
  PRIMARY KEY (country_code, year)
);

CREATE TABLE indicators_2024 (
  country_code CHAR(3) PRIMARY KEY REFERENCES countries(country_code),
  gni_usd_mn NUMERIC(18,2),
  debt_to_exports_pct NUMERIC(8,2),
  debt_to_gni_pct NUMERIC(8,2),
  service_to_exports_pct NUMERIC(8,2),
  gdp_growth_pct NUMERIC(8,2)
);

CREATE TABLE lmic_totals (
  year SMALLINT PRIMARY KEY CHECK (year BETWEEN 1900 AND 2100),
  actual_usd_trillion NUMERIC(12,3),
  trend_2015_2025 NUMERIC(12,3),
  trend_2020_2025 NUMERIC(12,3)
);

CREATE TABLE govt_debt_2025 (
  country_name TEXT PRIMARY KEY,
  advanced_debt_to_gdp NUMERIC(8,2),
  developing_debt_to_gdp NUMERIC(8,2)
);

-- Load CSVs from psql. Run from the repository root.
-- \copy countries FROM 'data/countries.csv' CSV HEADER
-- \copy external_debt FROM 'data/external_debt.csv' CSV HEADER
-- \copy indicators_2024 FROM 'data/indicators_2024.csv' CSV HEADER
-- \copy lmic_totals FROM 'data/lmic_totals.csv' CSV HEADER
-- \copy govt_debt_2025 FROM 'data/govt_debt_2025.csv' CSV HEADER

-- 1. Top 10 borrowers in 2024 (country-level source table)
SELECT c.country_name, d.total_debt_usd_mn / 1000.0 AS debt_usd_bn
FROM external_debt d JOIN countries c USING (country_code)
WHERE d.year = 2024
ORDER BY d.total_debt_usd_mn DESC LIMIT 10;

-- 2. Debt trend across the country sample
SELECT year, COUNT(DISTINCT country_code) AS countries,
       SUM(total_debt_usd_mn)/1000000.0 AS sample_debt_usd_trillion
FROM external_debt GROUP BY year ORDER BY year;

-- 3. Debt burden relative to GNI
SELECT c.country_name, i.debt_to_gni_pct, i.service_to_exports_pct
FROM indicators_2024 i JOIN countries c USING(country_code)
WHERE i.debt_to_gni_pct > 40
ORDER BY i.debt_to_gni_pct DESC;

-- 4. Region-level debt comparison
SELECT c.region, SUM(d.total_debt_usd_mn)/1000.0 AS debt_usd_bn
FROM external_debt d JOIN countries c USING(country_code)
WHERE d.year = 2024 GROUP BY c.region
HAVING SUM(d.total_debt_usd_mn) > 300000
ORDER BY debt_usd_bn DESC;

-- 5. IMF + World Bank financing: rank by combined amount
SELECT c.country_name,
       RANK() OVER (ORDER BY (d.imf_credit_usd_mn+d.world_bank_usd_mn) DESC) AS creditor_rank,
       (d.imf_credit_usd_mn+d.world_bank_usd_mn)/1000.0 AS combined_usd_bn
FROM external_debt d JOIN countries c USING(country_code)
WHERE d.year=2024;

-- 6. Year-over-year change for LMIC aggregates
SELECT year, actual_usd_trillion,
       LAG(actual_usd_trillion) OVER(ORDER BY year) AS prior_year,
       actual_usd_trillion-LAG(actual_usd_trillion) OVER(ORDER BY year) AS change_usd_trillion
FROM lmic_totals ORDER BY year;

-- 7. Correlation: debt-to-GNI and GDP growth (2024 cross-section)
SELECT CORR(debt_to_gni_pct,gdp_growth_pct) AS correlation,
       REGR_R2(gdp_growth_pct,debt_to_gni_pct) AS r_squared
FROM indicators_2024;

-- 8. Reusable reporting view
CREATE OR REPLACE VIEW v_country_2024 AS
SELECT c.country_code,c.country_name,c.region,d.total_debt_usd_mn,
       i.gni_usd_mn,i.debt_to_gni_pct,i.debt_to_exports_pct,
       i.service_to_exports_pct,i.gdp_growth_pct
FROM countries c
LEFT JOIN external_debt d ON d.country_code=c.country_code AND d.year=2024
LEFT JOIN indicators_2024 i USING(country_code);

CREATE INDEX IF NOT EXISTS idx_external_debt_year ON external_debt(year);
