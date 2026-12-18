# StockSense O - Simulator Spec

Status: DRAFT v2. Date: 2026-12-18. Every number below is a provisional placeholder to be calibrated and reviewed; none is a fact. No generator code is written until this spec is approved.

## 1. Purpose

Generate synthetic worlds in which true demand is known, so we can test whether the planning engine beats the baseline "last year x 1.0". Synthetic results show that the method works on invented worlds, not on real stores.

## 2. First world (S01)

- 60 stores in 6 clusters of uneven size (provisional)
- 6 categories, 40 recipes, 3 colours x 5 sizes per recipe
- 13-week season; 6 history seasons plus 1 target season to predict
- Unit of measure: one garment (provisional; verify against real data)
- Stage 1 data is loaded into schema s01. Weekly sales are written to files in data\s01\ (not in git). True demand is stored in schema truth; the engine's database role has no access to it. The generator code and the seeds are in git.
- Full scale (440 stores) only after S01 works.

## 3. True demand

Expected level for store s, recipe r, season t:

lambda = store_base(s) x affinity(cluster(s), category(r)) x trend(category(r), t) x popularity(r, t)

- store_base: lognormal, median 100 units per store-recipe-season, sigma 0.4
- affinity: 0.6 to 1.6 per cluster-category pair
- trend: +/-10% per season per category
- popularity: lognormal, sigma 0.5, slow drift between seasons

Level noise: epsilon is lognormal with mean 1 and CV 15%, one draw per store-recipe-season, shared by all its weeks. This is the "15% demand noise".

Count noise: weekly demand d_w ~ Poisson(lambda x epsilon x w_w), where w_w is the weekly weight (section 4). Season demand is then Poisson(lambda x epsilon).

Relative noise: total CV = sqrt(1/lambda + 0.15^2), about 18% at 100 units and about 35% at 10 units.

Why: this separates the 15% level noise (unknowable in advance) from small-number noise, with no extra dispersion parameter. It behaves like a negative binomial.

## 4. Weekly profile

- Each category has 13 weekly weights that sum to 1: ramp-up, one festival peak, then taper (shapes provisional).
- History and target seasons use the same shape; in S09 the peak moves 2 weeks in the target season only.
- Sales are stored weekly at store x recipe level (about 31,200 rows per season, 218,400 per scenario). Colour and size are split at season level only, using the size curve (provisional).

## 5. Receipts, sales and stockouts

- Season 1 (no earlier season): receipts = true season demand x f, where f is lognormal, median 0.9, sigma 0.25, drawn per row.
- Seasons 2 to 7: receipts = planner base x planner factor. Planner base = last season's units SOLD (what the planner sees, censored by stockouts). The planner factor is lognormal with median m and sigma p; calibrate m and p until about 20% of store-recipe rows sell out early, and report the achieved rate per scenario and season.
- Weekly sales = min(weekly demand, stock remaining).
- Early stockout: at least 95% of receipts sold by the end of week 11 (about 87% of the season). Record the first week stock reaches zero.
- Because weekly demand is weighted, the fraction of the season elapsed differs from the fraction of demand sold. This is deliberate: it tests the method.
- True demand is never visible to the engine.

## 6. Scenarios (locked before any run)

Set A (tuning, 14): S01 baseline; S02 new stores (10% have no history); S03 stockout-heavy; S04 noisy; S05 closures; S06 category trend shock; S07 sparse history; S08 tight budget; S09 festival shift; S10 dirty data; S11 stockout-heavy v2; S12 noisy v2; S13 new stores v2; S14 closures v2.

Set B (held out, 6): S15 baseline; S16 new stores; S17 stockout-heavy; S18 noisy; S19 closures; S20 trend shock.

The v2 variants use stronger parameters than their first versions; the values are set when each scenario is written.

Seeds: 5 per scenario. Scenario k in A (k = 1..14): seed = 10*k + i, i = 1..5 (11 to 145). Scenario k in B (k = 15..20): seed = 1000 + 10*(k-14) + i (1011 to 1065). The ranges never overlap (A within 1-999, B within 1001-1999).

## 7. Dirty data (S10)

Known counts of extra spaces, fake nulls (-1, 9999, N/A), duplicates and bad dates are injected. An injection log is kept so the checks can be scored.

## 8. Acceptance rule

Written before any engine run, at the decision gate. Set B mirrors the six types of set A (baseline, new stores, stockout-heavy, noisy, closures, trend shock), so a B result shows generalisation across seeds and parameter variants within those types, not across new kinds of worlds. Types that appear only in A (sparse history, tight budget, festival shift, dirty data) are reported from A and labelled as tuning-set results. The baseline "last year x 1.0" is built first. Metrics: WAPE, bias, sell-through, dead-stock units and value, revenue, budget shortfall, store-level fairness. The report includes where the engine loses.

## 9. Build order

1. Calibration check: can the planner factor reach about 20% early stockouts without drifting over the seasons?
2. Generator for S01, then load the Stage 1 data into s01.
3. Baseline "last year x 1.0" score on S01.
4. Add scenarios one at a time; full scale only after S01 works.

## 10. Open points (owner decides)

- Weekly sales at store x recipe level, with the colour/size split at season level
- 13-week season and the weekly weight shapes
- Planner base = last season's units sold (not received)
- Season 1 factor: median 0.9
- Database role names (engine, generator, evaluator) for the truth schema
