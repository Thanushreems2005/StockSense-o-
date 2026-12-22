# StockSense O - Simulator Spec

Status: DRAFT v3.1. Date: 2026-12-22. Every number below is a provisional placeholder to be calibrated and reviewed; none is a fact. No generator code is written until this spec is approved.

## 1. Purpose

Generate synthetic worlds in which true demand is known, so we can test whether the planning engine beats the baseline "last year x 1.0". Synthetic results show that the method works on invented worlds, not on real stores.

## 2. First world (S01)

- 60 stores (S01 default; the store count is a configuration option from 1 to 440 or more) in about one cluster per 10 stores, minimum 1, of uneven size (provisional)
- 6 categories, 40 recipes, 3 colours x 5 sizes per recipe
- 13-week season; 6 history seasons plus 1 target season to predict
- Unit of measure: one garment (provisional; verify against real data)
- Stage 1 data is loaded into schema s01. Weekly sales are written to files in data\s01\ (not in git). True demand is stored in schema truth; engine_role has no access to it. The generator code and the seeds are in git.
- Database roles (names approved): engine_role, generator_role, evaluator_role. Exact privileges are set when the roles are created.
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

Price and cost (for evaluation only; provisional):
- Price per recipe: category base price x lognormal(sigma 0.2), drawn once per recipe. Category base prices are placeholders set in the generator config. Price is constant within a scenario (no markdown).
- Cost per recipe (optional): price x a ratio drawn uniformly from 0.40 to 0.60 per recipe. Some scenarios omit cost, to test the margin-if-cost-exists path.
- Revenue = units sold x price. Margin = revenue - units sold x cost (only if cost exists). Dead-stock value = dead-stock units x cost, or x price when cost does not exist.
- Currency units are abstract.

## 4. Weekly profile

- Each category has 13 weekly weights that sum to 1: ramp-up, one festival peak, then taper (shapes provisional).
- History and target seasons use the same shape; in S09 the peak moves 2 weeks in the target season only.
- Sales are stored weekly at store x recipe level (about 31,200 rows per season, 218,400 per scenario). Colour and size are split at season level only, using the size curve (provisional).

## 5. Receipts, sales and stockouts

- Season 1 (no earlier season): receipts = true season demand x f, where f is lognormal with sigma 0.25 and median about 1.19 (calibration check, tools/calibration_check.py: with the provisional weekly weights about 92% of demand falls in the first 11 weeks, so the cut-off on f is about 0.96), calibrated so that about 20% of season-1 rows sell out early. (A median of 0.9 would give about 45% early stockouts.)
- Seasons 2 to 7: receipts = planner base x planner factor. Planner base = last season's units SOLD (what the planner sees, censored by stockouts). The planner factor is lognormal with median m and sigma p; calibrate m and p until about 20% of store-recipe rows sell out early, and report the achieved rate per scenario and season.
- Calibration result (provisional, 100 simulated worlds): planner factor median 1.30, sigma 0.15 keeps the early-stockout rate between 19.6% and 20.7% in every season 2-7 (spread across worlds about 2.6 points), with about 24% dead stock and about 76% sell-through. With a median of 1.15 or less the rate climbs every season (about 35% to 45% at 1.15 and 50% to 78% at 1.00, sigma 0.20) because the planner base, last season's units sold, is capped by receipts.
- Weekly sales = min(weekly demand, stock remaining).
- Early stockout: at least 95% of receipts sold by the end of week 11 (about 85% of the season; the guide's trigger range is 85 to 90%). A row sells out early when receipts <= (cumulative demand weight through week 11) / 0.95 x true demand, about 0.89 for flat weights; calibration uses simulation, not this approximation. Record the first week stock reaches zero.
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

1. Calibration check (done 2026-12-22; tools/calibration_check.py). Rule: each season's MEAN early-stockout rate stays within 17-23% in seasons 2-7; the spread across worlds is reported (about 2.6 points).
2. Generator for S01, then load the Stage 1 data into s01.
3. Baseline "last year x 1.0" score on S01.
4. Add scenarios one at a time; full scale only after S01 works.

## 10. Decisions and open points

Decided (2026-12-18, owner):
- Weekly sales are stored at store x recipe level; colour and size are split at season level.
- 13-week season.
- Planner base = last season's units sold (not received).
- Season 1 factor: median about 1.19 after calibration (see section 5).
- Planner factor for S01 (provisional): median 1.30, sigma 0.15.
- Database roles: engine_role, generator_role, evaluator_role.

Open:
- Weekly weight shapes per category (provisional; set when the generator is written).
- Does the engine receive the true clusters or derive them? Default for S01: it receives the true clusters; revisit at the decision gate.
- The tight-budget definition for S08 is decided at the decision gate.
- Definition of 'last year' for the baseline: last year's units sold (as the planner base) or units received. Suggested: report both, because last year's units sold x 1.0 is weak by construction when the planner adds about 30%.
- Network size is a parameter (1 to 440+ stores). Size sweep at 1, 5, 20, 60 and 440 stores; results are reported by size. The fallback when clusters are too small (network-wide prior, or the store's own history only) is decided at the decision gate.
- Assortment: some store-recipe pairs are not carried (provisional: about 30% missing); the engine recommends only for carried pairs. Store tier and capacity are deferred.
