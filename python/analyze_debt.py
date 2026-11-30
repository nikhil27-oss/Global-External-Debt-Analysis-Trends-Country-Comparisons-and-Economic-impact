"""
Global External Debt Analysis
Loads the five project CSV tables, validates them, creates summary outputs and charts.
Run from the repository root: python python/analyze_debt.py
"""
from pathlib import Path
import pandas as pd
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parents[1]
DATA, OUT = ROOT / "data", ROOT / "outputs"
OUT.mkdir(exist_ok=True)

def load(name):
    path = DATA / f"{name}.csv"
    return pd.read_csv(path) if path.exists() else pd.DataFrame()

countries = load("countries")
debt = load("external_debt")
ind = load("indicators_2024")
lmic = load("lmic_totals")
gov = load("govt_debt_2025")

# Validation: missing values remain missing; no automatic zero-filling.
checks = []
def check(label, passed, detail):
    checks.append({"check": label, "passed": bool(passed), "detail": detail})

if not debt.empty:
    check("Duplicate country-year keys", not debt.duplicated(["country_code","year"]).any(),
          f"{debt.duplicated(['country_code','year']).sum()} duplicate rows")
    check("Negative debt values", not (debt["total_debt_usd_mn"].dropna() < 0).any(),
          "Debt values must be non-negative")
    check("Valid year range", debt["year"].dropna().between(1900, 2100).all(),
          "Years must be plausible")
else:
    check("Country debt data supplied", False, "external_debt.csv is an empty template; add the original source data")

if not countries.empty and not debt.empty:
    unknown = set(debt.country_code.dropna()) - set(countries.country_code.dropna())
    check("Country foreign keys", not unknown, f"Unknown country codes: {sorted(unknown)}")
else:
    check("Country dimension supplied", False, "countries.csv is an empty template")

pd.DataFrame(checks).to_csv(OUT/"validation_report.csv", index=False)

# Summaries from available country-year table
if not debt.empty:
    debt["total_debt_usd_bn"] = debt["total_debt_usd_mn"] / 1000
    yearly = debt.groupby("year", as_index=False).agg(
        countries=("country_code","nunique"),
        total_debt_usd_bn=("total_debt_usd_bn","sum"),
        average_debt_usd_bn=("total_debt_usd_bn","mean"))
    yearly.to_csv(OUT/"debt_by_year.csv", index=False)
    if not countries.empty:
        top = debt[debt.year.eq(debt.year.max())].merge(countries, on="country_code", how="left")
        top.nlargest(10,"total_debt_usd_bn").to_csv(OUT/"top_borrowers_latest_year.csv", index=False)

# Available embedded chart data from the supplied presentation
if not lmic.empty:
    actual = lmic.dropna(subset=["actual_usd_trillion"])
    if not actual.empty:
        plt.figure(figsize=(9,5))
        plt.plot(actual.year, actual.actual_usd_trillion, marker="o", label="Actual")
        plt.title("External debt of low- and middle-income countries")
        plt.xlabel("Year"); plt.ylabel("US$ trillion"); plt.grid(alpha=.25); plt.legend()
        plt.tight_layout(); plt.savefig(OUT/"lmic_debt_trend.png", dpi=160); plt.close()

if not gov.empty:
    g = gov.dropna(subset=["advanced_debt_to_gdp","developing_debt_to_gdp"], how="all")
    if not g.empty:
        plt.figure(figsize=(10,5))
        x=range(len(g))
        plt.bar([i-.2 for i in x], g.advanced_debt_to_gdp.fillna(0), width=.4, label="Advanced")
        plt.bar([i+.2 for i in x], g.developing_debt_to_gdp.fillna(0), width=.4, label="Developing")
        plt.xticks(list(x),g.country_name,rotation=45,ha="right")
        plt.ylabel("% of GDP"); plt.title("Government debt-to-GDP by selected economy (2025)")
        plt.legend(); plt.tight_layout(); plt.savefig(OUT/"government_debt_2025.png",dpi=160); plt.close()

print(f"Validation report: {OUT/'validation_report.csv'}")
print("Note: full country-level outputs require the original three country datasets.")
