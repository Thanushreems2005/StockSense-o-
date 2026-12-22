"""calibration_check.py - THROWAWAY check for docs/simulator_spec.md (section 9, step 1).

Question: can a planner factor keep early stockouts near 20% in seasons 2 to 7,
or does the rate drift? (Planner base = last season's units SOLD, which is
censored by stockouts, so a drift is possible.)

This is NOT the generator. It uses no database and writes no files.
All numbers are the provisional placeholders from the spec.
Run:  python tools/calibration_check.py          (needs numpy)
"""
import argparse                      # read command-line options
import numpy as np                   # random numbers and array maths

# ---------- provisional world parameters (spec sections 2 to 5) ----------
N_STORES = 60                        # stores
N_CLUSTERS = 6                       # clusters of uneven size
N_CATEGORIES = 6                     # categories
N_RECIPES = 40                       # recipes (about 6-7 per category)
N_WEEKS = 13                         # weeks per season
N_SEASONS = 7                        # 6 history seasons + 1 target season
STORE_BASE_MEDIAN = 100.0            # units per store-recipe-season (median)
STORE_BASE_SIGMA = 0.4               # lognormal spread of the store base
AFFINITY_LOW, AFFINITY_HIGH = 0.6, 1.6   # cluster-category affinity range
TREND_STEP = 0.10                    # category trend moves by up to +/-10% a season
POP_SIGMA = 0.5                      # lognormal spread of recipe popularity
POP_DRIFT_SIGMA = 0.05               # slow drift of popularity between seasons
LEVEL_NOISE_CV = 0.15                # the "15% demand noise" (level noise)
EARLY_WEEK = 11                      # early stockout = sold out by the end of this week
EARLY_SHARE = 0.95                   # ... meaning at least this share of receipts sold
F1_SIGMA = 0.25                      # spread of the season-1 receipts factor
TARGET_RATE = 0.20                   # wanted early-stockout rate
BAND = (0.17, 0.23)                  # acceptable band for the rate
BASE_SEED = 5001                     # outside the A (1-999) and B (1001-1999) seed ranges


def make_weights(rng):
    """13 weekly weights per category: ramp-up, one festival peak, taper (sum to 1)."""
    weeks = np.arange(1, N_WEEKS + 1)                                # weeks 1..13
    peak = rng.integers(5, 10, size=N_CATEGORIES)                    # festival week per category
    shape = 0.3 + np.exp(-0.5 * ((weeks[None, :] - peak[:, None]) / 2.2) ** 2)  # bump + floor
    return shape / shape.sum(axis=1, keepdims=True)                  # normalise each row to 1


def make_world(rng):
    """Draw one random world: expected level lam[s, r, t] and weekly weights."""
    cluster_p = np.array([0.25, 0.20, 0.18, 0.15, 0.12, 0.10])       # uneven cluster sizes
    cluster = rng.choice(N_CLUSTERS, size=N_STORES, p=cluster_p)     # cluster of each store
    category = np.arange(N_RECIPES) % N_CATEGORIES                   # category of each recipe
    base = STORE_BASE_MEDIAN * np.exp(STORE_BASE_SIGMA * rng.standard_normal(N_STORES))  # store base
    affinity = rng.uniform(AFFINITY_LOW, AFFINITY_HIGH, size=(N_CLUSTERS, N_CATEGORIES))  # affinity
    steps = rng.uniform(-TREND_STEP, TREND_STEP, size=(N_CATEGORIES, N_SEASONS))          # trend steps
    steps[:, 0] = 0.0                                                # season 1 starts at trend 1
    trend = np.cumprod(1.0 + steps, axis=1)                          # category trend per season
    log_pop = POP_SIGMA * rng.standard_normal(N_RECIPES)[:, None]    # season-1 popularity (log)
    drift = POP_DRIFT_SIGMA * rng.standard_normal((N_RECIPES, N_SEASONS))  # slow drift
    drift[:, 0] = 0.0                                                # no drift in season 1
    pop = np.exp(log_pop + np.cumsum(drift, axis=1))                 # popularity per season
    lam = (base[:, None, None]                                       # store base
           * affinity[cluster][:, category][:, :, None]              # affinity of (store cluster, recipe category)
           * trend[category][None, :, :]                             # category trend
           * pop[None, :, :])                                        # recipe popularity
    return lam, make_weights(rng), category


def draw_demand(lam, weights, category, rng):
    """Weekly demand d[s, r, t, w] = Poisson(lam * eps * weight); eps = level noise."""
    sigma = np.sqrt(np.log(1.0 + LEVEL_NOISE_CV ** 2))               # lognormal sigma for CV 15%
    eps = np.exp(sigma * rng.standard_normal(lam.shape) - sigma ** 2 / 2)  # mean 1 level noise
    rate = (lam * eps)[:, :, :, None] * weights[category][None, :, None, :]  # weekly Poisson rate
    return rng.poisson(rate)                                         # integer weekly demand


def simulate(demand, m1, m, p, z1, z):
    """Run 7 seasons with one planner policy; return per-season stats.

    m1 = median of the season-1 receipts factor f; (m, p) = median and spread of
    the planner factor g for seasons 2..7.  z1, z = fixed standard-normal draws
    (shared by all policies, so policies are compared on the same randomness).
    """
    total = demand.sum(axis=3)                                       # season demand D[s, r, t]
    cum_early = demand[:, :, :, :EARLY_WEEK].sum(axis=3)             # demand up to the early week
    rate, dead, sellthru = [], [], []                                # results per season
    sold_prev = None                                                 # last season's units sold
    for t in range(N_SEASONS):
        if t == 0:
            f = m1 * np.exp(F1_SIGMA * z1)                           # season-1 factor f
            receipts = np.maximum(1, np.rint(total[:, :, 0] * f))    # receipts = D x f (no earlier season)
        else:
            g = m * np.exp(p * z[:, :, t])                           # planner factor g
            receipts = np.maximum(1, np.rint(sold_prev * g))         # receipts = planner base x g
        sold = np.minimum(total[:, :, t], receipts)                  # sales are capped by receipts
        sold_early = np.minimum(cum_early[:, :, t], receipts)        # units sold by the end of week 11
        early = sold_early >= EARLY_SHARE * receipts                 # early stockout flag per row
        rate.append(early.mean())                                    # share of rows that sold out early
        dead.append((receipts - sold).sum() / receipts.sum())        # dead-stock share of receipts
        sellthru.append(sold.sum() / receipts.sum())                 # overall sell-through
        sold_prev = sold                                             # becomes next season's planner base
    return np.array(rate), np.array(dead), np.array(sellthru)


def main():
    ap = argparse.ArgumentParser()                                   # command-line options
    ap.add_argument("--reps", type=int, default=30, help="replicate worlds per setting")
    ap.add_argument("--fine", action="store_true", help="fine grid around the best zone")
    args = ap.parse_args()                                           # read them
    worlds = []                                                      # pre-draw all replicate worlds
    for rep in range(args.reps):
        rng = np.random.default_rng(BASE_SEED + rep)                 # one seed per replicate
        lam, weights, category = make_world(rng)                     # random world
        demand = draw_demand(lam, weights, category, rng)            # its true weekly demand
        z1 = rng.standard_normal((N_STORES, N_RECIPES))              # fixed draws for season-1 factor
        z = rng.standard_normal((N_STORES, N_RECIPES, N_SEASONS))    # fixed draws for planner factor
        worlds.append((demand, z1, z))                               # keep them

    # ---- 1. season 1: find the receipts-factor median that gives about 20% ----
    print("SEASON 1: early-stockout rate vs median of f (sigma %.2f)" % F1_SIGMA)
    grid1 = [0.90, 0.95, 1.00, 1.05, 1.07, 1.10, 1.15, 1.20]        # candidate medians
    rates1 = []                                                      # mean rate per candidate
    for m1 in grid1:
        r = np.mean([simulate(d, m1, 1.0, 0.2, z1, z)[0][0] for d, z1, z in worlds])  # mean season-1 rate
        rates1.append(r)                                             # store it
        print("  m1=%.2f  rate=%.3f" % (m1, r))                      # print one line per candidate
    m1_star = float(np.interp(TARGET_RATE, rates1[::-1], grid1[::-1]))  # interpolate (rate falls as m1 rises)
    print("  -> m1 for 20%% early stockouts: about %.3f\n" % m1_star)

    # ---- 2. seasons 2..7: grid over the planner factor (m, p), season 1 at m1_star ----
    print("SEASONS 2-7 with m1 = %.3f (%d replicate worlds each)" % (m1_star, args.reps))
    print("  m     p    | mean rate by season 2..7            | sd across worlds | stable | dead%% | sell-thru")
    m_grid = [0.95, 1.00, 1.05, 1.10, 1.15, 1.20, 1.30]              # coarse grid
    p_grid = [0.10, 0.20, 0.30]                                      # coarse grid
    if args.fine:                                                    # --fine: look closely around the best zone
        m_grid = [round(1.20 + 0.02 * i, 2) for i in range(11)]      # 1.20 .. 1.40
        p_grid = [0.10, 0.15, 0.20, 0.25]
    results = []                                                     # keep rows for ranking
    for m in m_grid:
        for p in p_grid:
            R, D, S = [], [], []                                     # per-world results
            for d, z1, z in worlds:
                r, dd, ss = simulate(d, m1_star, m, p, z1, z)        # run one world
                R.append(r); D.append(dd); S.append(ss)              # collect
            R, D, S = np.array(R), np.array(D), np.array(S)          # worlds x seasons
            mean_r = R[:, 1:].mean(axis=0)                           # mean rate over worlds, seasons 2..7
            sd_r = R[:, 1:].std(axis=0).mean()                       # typical spread across worlds
            stable = bool((mean_r >= BAND[0]).all() and (mean_r <= BAND[1]).all())  # every season's MEAN inside the band
            results.append((m, p, mean_r, sd_r, stable, D[:, 1:].mean(), S[:, 1:].mean()))  # store
            print("  %.2f  %.2f | %s |      %4.1f pts     | %-6s | %4.1f | %.3f" % (
                m, p, " ".join("%.3f" % x for x in mean_r), 100 * sd_r,
                "YES" if stable else "no", 100 * D[:, 1:].mean(), S[:, 1:].mean()))
    good = [x for x in results if x[4]]                              # settings whose MEAN rate stays in the band every season
    print("\nSettings where the mean rate stays inside %.2f-%.2f in ALL seasons 2-7: %d"
          % (BAND[0], BAND[1], len(good)))
    for m, p, mr, sd, st, dd, ss in good:
        print("  m=%.2f p=%.2f  rates %.3f..%.3f  spread across worlds %.1f pts  dead stock %.1f%%  sell-through %.3f"
              % (m, p, mr.min(), mr.max(), 100 * sd, 100 * dd, ss))

if __name__ == "__main__":
    main()
