# Changelog

## 1.6.0 — 2026-12-01

Method release.  Decisions and evidence: the 1.6 simulation study (listwise CP
vs TP terms, pairwise rules, CRR; 440 conditions x 2,000 replications).

### Estimation
- **Unbalanced designs: analogous TP terms replace the CP terms.** The
  estimator for unbalanced (listwise) data is now Henderson's Method 1, the
  analogous TP terms of Brennan (2001, Sec. 11.1.2):
  T(b) = sum_b n_b (ybar_b - ybar)(ybar_b - ybar)',
  K[b,a] = sum n_ba^2/n_b - sum_a n_a^2/n.
  Like the centred CP terms of 1.5.2 it is unbiased and invariant to adding a
  constant, and it equals the SSCP/ANOVA path on balanced data. In simulations
  it was never meaningfully less precise and reduced the SD of interaction and
  residual components by up to 65%; it almost never gives negative residual
  variances. **Results on unbalanced data change** (on the D1-D8 test fixtures
  typically by 0.01-0.03, up to 0.12 for the lowest-level components, e.g.
  D3 sigma2(p#i#h) of x2 0.612 -> 0.719). **Balanced results are unchanged.**
  The rank-deficient harmonic-mean fallback is kept; its warning now names the
  TP-terms matrix.
- **New option `missing(listwise|pairwise)`** (default `listwise`, the
  previous behaviour). Under `pairwise` only rows with every outcome missing are
  dropped; outcomes observed on identical rows are estimated together (SSCP or
  TP terms; balance decided per group), and the covariance of two outcomes
  observed on different rows uses cross-pattern CP terms (Brennan, 2001,
  Sec. 11.1.3), centred. A rank-deficient cross-pattern system falls back to
  the listwise estimator on the jointly observed rows; outcomes never observed
  together give error 2000. On complete data `pairwise` equals `listwise`.
- New stored results: `r(N)`, `r(npsd)`, `r(missing)`, `r(method)`,
  `r(n_pair)`, `r(pair_method)` (per-element method codes 0-4) and, under
  pairwise, `r(df_outcome)`. `r(cp_solved)` keeps its meaning (exact
  unbalanced solution, no harmonic fallback).
- A note reports component matrices that are not positive semidefinite (both
  rules). Under pairwise, notes give each outcome's n and method, every
  cross-pattern pair, any element not estimable on its rows, and say when all
  outcomes share one pattern (then pairwise equals listwise).
- The test hook `c.force_cp_solve()` is renamed `c.force_unbal_solve()` (TP
  path).

### Bootstrap
- Replicates are re-estimated with the same `missing()` rule and keep partly
  missing rows. A replicate is skipped when it needs a fallback estimator that
  the original estimate did not (1.5.2: a rank-deficient CP system in an
  unbalanced original). Per-replicate means are taken per outcome over its
  observed rows. An element that is not estimable in the original data (df <= 0
  on its rows) is missing in the bootstrap summary, with no SE or interval. The D-study
  and CRR bootstraps (and the replicate-count notes) treat a replicate as valid when it
  was stored, so such an element no longer invalidates every replicate.

### mvdstudy
- `current` uses the facet levels of the estimation sample (under pairwise:
  rows with at least one outcome observed).

### mvcrr
- **Removed** (deprecated in 1.5.1): the option `biascorrect` and the results
  `r(crr_bc)`, `r(lambda_bc)`, `r(varC)`; the aliases `r(crr_orth)`,
  `r(lambda_orth)`, `r(erho2_orth)` (use `r(crr)`, `r(lambda)`,
  `r(erho2_cov)`). `r(crr_table)` always has 9 rows. `r(var_obj_orth)` and
  `r(err_orth)` are kept.
- Under `missing(pairwise)`: Abar, Jbar and mu_pi (and the `pwmeans`
  versions) use each outcome's observed rows; in single-replication mode each
  disattenuation term is averaged over the objects that enter that element.
  Complete data give the 1.5.2 results.

## 1.5.2 — 2026-12-01

Bug-fix release (issues found while porting the package to Python;
`STATA_FIXES.md` S1-S41).  Results change only where an item below says so.

### Estimation
- **S1** Unbalanced designs: the CP-terms estimator is now invariant to
  adding a constant to the outcomes. Each CP term is centred at the unweighted
  mean of its own cell means, CP*(b) = sum_b (ybar_b - u)(ybar_b - u)', and the
  coefficients are re-derived for the centred terms (m x m system, no
  grand-mean equation):
  K*[b,a] = sum (n_ba/n_b)^2 - (1/n_b) sum_a (sum_b n_ba/n_b)^2.
  Brennan's (2001, Sec. 11.1.3) uncentred CP terms are unbiased but their
  sampling variance grows with the square of the outcome mean (D1 example:
  sigma2(p) 1.006 at the data's origin, -1.707 after adding 100). The centred
  form is exactly invariant and unbiased, and at least as precise as the
  uncentred one at its best case. **Unbalanced estimates change**, slightly at
  mean-zero data (largest changes 0.005-0.037 on the D1-D8 test designs, e.g.
  D1 sigma2(p) 1.006 -> 1.015) and substantially when outcomes have a large
  mean. Balanced results are unchanged (the two forms coincide), and the
  rank-deficient fallback is triggered in the same cases. New public test hook
  `c.force_cp_solve()`.
- **S2** An effect with df <= 0 (possible on the rank-deficient harmonic-mean
  fallback, where df comes from observed cell counts, and for a facet with one
  level) is not estimable: its component, and that of every effect contained in
  it, is set to missing with a note. Up to 1.5.1 the SSCP was divided by the
  non-positive df (sign-flipped or missing components).
- **S3** Nested facets are renumbered within each combination of their parent
  facets, and their level count is the maximum number of children per parent.
  Globally unique child IDs now give the same results as IDs that restart within
  each parent (before, a balanced nested design with unique IDs went through the
  CP path and `current` D-study sizes were total counts).
- **S39** Unbalanced designs with an effect that has a single cell (e.g. a
  facet with one level) no longer stop with r(3200) in the CP-terms
  coefficients.  This also affected every unbalanced bootstrap whose jackknife
  deletes one of two levels (a 2-level bootunit facet, or a nested bootunit
  with 2 parent combinations).

### Input handling
- **S4** Rows with a missing outcome are excluded before facet levels, the
  balance check and the codes are determined (balanced designs included); a
  note gives the number excluded.
- **S5** Missing facet values in the estimation sample exit with r(416).
- **S6** String facet variables exit with r(109) (they gave all-missing
  components).  Facet names must now match a variable exactly.
- **S7** Repeated combinations of the facet variables (replicates within a
  cell) exit with r(459).
- **S8** `=` is accepted with or without spaces (`x2=p` dropped tokens).
  Duplicate effects (same facet set), a longest term lacking a facet, a facet
  repeated in a term and malformed terms (`i||p`, `p#`, `i|`) exit with r(198).
- **S38** `mvgstudy` that stops with an error (e.g. r(459) in input
  validation) leaves no results in memory: `mvdstudy` and `mvcrr` then exit
  with r(301).  An empty results object was left, and `mvdstudy` returned rc 0
  with no results.
- **S9** The Mata class initializes `quiet_`, so the unbalanced-design note
  (now with the count of empty cells), the excluded-rows note and the
  rank-deficient warning are printed; they never were.

### mvdstudy
- **S10** `bootstrap` with `fix()`: the fixed-facet augmentation is applied to
  every bootstrap and jackknife replicate (replicates were read in the original
  effect numbering against the reduced design).
- **S11** `facetnum()` sizes are matched to facets by name in the sweep (they
  were matched by position, which shifted sizes when a facet appears in no
  error effect).
- **S12** The object facet is removed from error effects as a whole token (a
  facet whose name contains the object name, e.g. `pr` with object `p`, was
  corrupted).
- **S13** `fix()` targets are matched by facet set (typed order `p#i` vs `i#p`
  silently discarded components); a facet repeated in `fix()` and a
  non-numeric value exit with r(198) (also in `mvcrr`, also for `nfacet()`).
- **S14** The fixed-facet state is restored when `facetnum()` validation fails.
- **S37** A missing (non-estimable, S2) variance component that enters the
  error variance makes Error and Rel. missing; it was summed as 0.
- **S15** The `facetnum()` length error states the number given and expected.

### mvcrr
- **S16** d(eps) is the exact product of the D-study sizes, and `r(d_eps)` is
  returned without rounding through `%9.0g`.
- **S26** `pwmeans` with `fix()`: person-weighted means are grouped by the
  object's column of the data (the column was looked up in the reduced facet
  list, so a fixed facet sorting before the object shifted it).
- **S33** Truncation of negative variances in the CRR core ignores values
  within 1e-12 x the largest variance of zero (rounding noise), as S31 does
  for D-study replicates.
- **S27** Single-replication mode reads `n0var()`/`n1var()` from exactly the
  observations `mvgstudy` used (after `if`/`in` and missing-outcome
  exclusion); `mvcrr` exits with r(459) if the data in memory changed since
  `mvgstudy` (data signature and estimation-row values).  Before, all
  observations were read, guarded only by `_N`.

### Bootstrap
- **S23** With a nested bootunit the BCa jackknife leaves out one parent
  combination at a time (the groups within which children are resampled); it
  left out levels of the alphabetically first parent.  Unchanged for a single
  parent (e.g. `i|p`).
- **S24** Facet-level counts of every bootstrap/jackknife replicate are taken
  from the replicate's own rows (balance detection and df of replicates).
- **S25** BCa z0 counts replicates equal to the point estimate (within 1e-12
  relative) as one half.
- **S28** Summaries no longer crash when a replicate value is missing
  (`select(x, !missing(x))` selected nothing); a note reports when fewer than
  all bootstrap/jackknife replicates are usable.
- **S29** A balanced replicate of an unbalanced design is kept (it was
  discarded as "rank-deficient" because `cp_solved` is 0 on the balanced path).
- **S30** A facet that is only crossed inside a nested term (`p` in `p#i|h`) is
  no longer treated as nested: the default bootstrap of `p h i|h p#h p#i|h`
  resampled persons within h and destroyed the p component.
- **S31** D-study replicate truncation ignores components within 1e-12 x the
  replicate's largest component of zero (rounding noise).
- **S34** With several bootunit facets (e.g. `bootunit(p i)`) the BCa
  jackknife deletes one level of each bootunit facet in turn (n_p + n_i
  units), and the acceleration centres the jackknife values within each facet;
  only the first facet was jackknifed.
- **S40** Jackknife replicates skipped for a rank-deficient CP coefficient
  matrix are reported in a note (as skipped bootstrap replicates are), with a
  warning when fewer than 2 remain (acceleration set to 0); the component
  summary note counts them in its jackknife denominator.
- **S41** A facet named more than once in `bootunit()` exits with r(198) (it
  was accepted and resampled wrongly).
- **S32** When the BCa adjustment is unstable (1 - a(z0 + z) <= 0) the
  percentile interval is reported for that quantity, with a note (bounds could
  come out reversed); `bca_ci()` is now a public method.

### Housekeeping
- **S17** Removed three declared-but-undefined Mata methods.
- **S18** No leaked Stata scalars (`_min_diag_*`, `_boot_B_ds`) or Mata `loc`.
- **S19** `r(emcp_table_<i>)` (effect index) when `emcp_table_<effect>` would
  exceed 32 characters.
- **S20** CP-terms K coefficients no longer assume alphabetical facet order (no
  numeric change).
- **S21** Help files updated (stored results `r(cp_solved)`, `r(varlist)`,
  `r(effects)`, `r(dboot_composite)`; D-study columns; `facetnum()` order;
  abbreviations; data requirements and new error codes).
- **S22** Version 1.5.2 on all banners.
- **S35** Results are built in temporary matrices: `mvgstudy`/`mvdstudy` no
  longer overwrite user matrices named `emcp#`, like an outcome, or
  `composite` (r() names unchanged).
- **S36** `gen_mvcrrexampledata_plr.do` pins the RNG type and sort seed and
  is reproducible in any session; the shipped `mvcrrexampledata_plr.dta` is
  regenerated from it (values differ from 1.5.1's copy, same design).

## 1.5.1 — 2026-08-27

### Breaking
- **`r(crr)` and `r(lambda)` now return the covariance-inclusive values**
  (in 1.5.0 they duplicated the zero-covariance `r(crr_zc)`, `r(lambda_zc)`,
  which are unchanged). Scripts that read `r(crr)` as the zero-covariance
  coefficient must switch to `r(crr_zc)`.

### Changed
- The `mvcrr` panel is reduced to five members displayed in reading order:
  **CRR_zc** (ranking statistic), **delta_beta** (alignment check), **CRR**
  (covariance-inclusive point estimate of the estimand; "CRR_orth" in 1.5.0),
  **Jbar**, **Abar**. Labels follow the notation of Erickson and Wong (2026) (CRR /
  CRR_zc, lambda / lambda_zc, Erho2 covariance-inclusive / zero-covariance).
- Small-sample warning rewritten: rank on CRR_zc, read CRR as a point
  estimate (sampling SD about .15 at 12 objects), bootstrap for intervals.
- `r(crr_table)` is 9 x 4: rows crr_zc, dbeta, crr, Jbar, Abar, lambda_zc,
  lambda, erho2_zc, erho2_cov (was 10 x 4). The Mata library is rebuilt.
- Help file: panel item 3, small-sample remarks and Stored results rewritten
  on the Simulation 4 v2 evidence; new *Remarks: deprecated*.

### Deprecated (removal in 1.6)
- `r(crr_orth)`, `r(lambda_orth)`, `r(erho2_orth)` — aliases of `r(crr)`,
  `r(lambda)`, `r(erho2_cov)`.
- CRR_bc: the undocumented option `biascorrect` restores the Wishart
  bias-corrected coefficient (`r(crr_bc)`, `r(lambda_bc)`, `r(varC)`, one
  extra display line, two rows appended to `r(crr_table)`); without it these
  results are not returned.

### Added
- `r(erho2_cov)`: Erho2_DCF:O on the covariance-inclusive path.

### Why
Simulation 4 v2 (reference cell recalibrated to the empirical survivors:
mu_pi = .20, sigma_pi = .07, Jbar = .55, CRR_zc = .55) showed that the
[CRR_bc, CRR_orth] "sensitivity bracket" of 1.5.0 does not bracket the
truth: at 12 objects both members sit below it for delta_beta above about
-.2 — CRR_orth is nearly unbiased (-.02 to -.04, upward only where the truth
is near zero) while CRR_bc is uniformly over-conservative (-.15 to -.27; -.05
at 50 objects). The covariance-inclusive coefficient is therefore reported as
a point estimate, and its uncertainty as a bootstrap interval. Every retained
quantity is identical to 1.5.0 (`test_mvcrr.do` Test 20).

## 1.5.0 — 2026-08-26

### Changed
- **mvcrr generalized to any G-study design** (`spec_generalized_mvcrr.md`
  rev. 3.1). `nl()` is replaced by `nfacet(facet # ...)` | `current`, and
  `fix(facet # ...)` passes through the mixed-design augmentation used by
  `mvdstudy`. The object effect and every effect containing the object facet
  enter (relative-error convention); each effect's error is divided by the
  product of its random facets' D-study sizes, and sigma2_eps by the product
  of all random non-object facets' sizes. `nl(#)` is kept as a deprecated
  synonym when exactly one random facet remains. After
  `mvgstudy (A J pi = p l|p)`, `mvcrr, object(p) nfacet(l #)` reproduces
  1.4.0 to machine precision.
- **Covariance-inclusive reporting panel, always displayed:** CRR_zc (the
  1.4.0 zero-covariance coefficient; ranking statistic), delta_beta =
  beta - Jbar (alignment check), CRR_orth (orthogonal decomposition,
  lambda = corr(tau, pi)^2) and CRR_bc (Wishart-moment bias-corrected) as a
  sensitivity bracket, plus Jbar and Abar. Second-order terms follow the
  ordered-pair union-effect rule of the derivation (Part II.2); estimated
  matrices are PSD-repaired on the orthogonal path. All members propagate
  through `bootstrap` (`r(crr_table)` now 10 x 4).
- Single-replication mode also reports the panel: the disattenuation now
  subtracts the full sampling covariance matrix (Cov(A,J) = -nu0^2/n0).
- A small-sample warning is printed whenever the number of objects is below 50.

### Added
- `r(crr_zc)`, `r(dbeta)`, `r(beta)`, `r(crr_orth)`, `r(crr_bc)`,
  `r(lambda_zc)`, `r(lambda_orth)`, `r(lambda_bc)`, `r(erho2)`,
  `r(erho2_orth)`, `r(varC)`, `r(psdfix)`, `r(ub)`, `r(n_obj)`, `r(d_eps)`,
  `r(var_obj_zc)`, `r(var_obj_orth)`, `r(err_zc)`, `r(err_orth)`, macros
  `r(object) r(nfacet) r(fix) r(avar) r(jvar) r(pvar)`, matrices
  `r(covcomps)` (effects x 6, orthogonal path) and `r(errors)`
  (error effects x 3: divisor, err_zc, err_orth). `r(components)` now has one
  row per effect used.
- `mvgstudy` class: `apply_fixed_facets()` records the augmentation weights
  (`aug_w`) so post-estimation commands can re-apply `fix()` per bootstrap
  replicate.

### Added (example data)
- `mvcrrexampledata_plr.dta`: a crossed persons x lessons x raters example
  (200 x 6 x 3, `Ahat Jhat pihat`) for the generalized `mvcrr` examples;
  generator `mvcrr_dev/gen_mvcrrexampledata_plr.do` documents the population
  parameters and the closed-form CRR (~.24 at `nfacet(l 4 r 2)`).

### Fixed
- `help mvgstudy` no longer lists "facet name prefix collision" as a known
  limitation: effect membership has been token-based since the 1.4.0 rewrite
  (`_facet_in_effect`), and a design with facets `p` and `pr` now estimates
  identically to the same design with non-overlapping names (verified for
  balanced and unbalanced data, bootstrap, `mvdstudy fix()`).

### Note
- `r(crr)`, `r(lambda)`, `r(erho2_dcfpl)` / `r(erho2_dcfp)` keep their 1.4.0
  (zero-covariance) meaning. Existing users must reinstall:
  `net install mvgstudy, from(...) replace`.

## 1.4.0 — 2026-08-24

### Fixed
- **mvdstudy / mvcrr unrecognized after `net install`** (`bugs/2026-08-24_single_file_autoload.md`).
  All three commands lived in `mvgstudy.ado`, so Stata could only autoload
  `mvgstudy`: in a fresh session `mvdstudy` and `mvcrr` were "unrecognized"
  until `mvgstudy` had been called, and after a long bootstrap Stata's
  autoload cache could drop them again mid-script with the same error.
- **mvdstudy** called with no G-study in memory now exits 301 with
  "no mvgstudy results in memory; run mvgstudy first" (as `mvcrr` already did)
  instead of failing inside Mata.

### Changed
- One command per file: `mvgstudy.ado`, `mvdstudy.ado`, `mvcrr.ado`, plus the
  private helper `_mvg_parse_equation.ado`.
- The Mata engine is compiled into `lmvgstudy.mlib`; the source is kept as
  `mvgstudy.mata` and rebuilt with `build_mlib.do`. Rebuild the `.mlib`
  whenever the `.mata` changes.
- The undeclared dependency on moremata (`mm_cond()` in one helper) is removed.
- **Requires Stata 19.** The package has always been written for Stata 19
  (`version 19` in every program); the `.pkg` previously misstated 16.

### Note
- Existing users must reinstall: `net install mvgstudy, from(...) replace`.
- Numerical results are unchanged from 1.3.4; every regression log diffs clean
  apart from timestamps and the version banner.

## 1.3.4 — 2026-08-24

### Fixed
- **mvdstudy, bootstrap**: negative variance components inside bootstrap and
  jackknife replicates are now truncated at zero before the D-study ratios are
  formed, so replicate reliability coefficients (Eρ², Φ) stay within [0, 1].
  Previously a replicate with a negative object or error component could make
  the ratio explode (SEs in the hundreds, BCa limits far outside [0, 1]).
  Point estimates are never truncated; a note reports the number of truncated
  components when any occur.

### Added
- **mvgstudy, bootstrap**: warns when the BCa jackknife has fewer than 10
  leave-out units. This typically means the nesting direction in the termlist
  is reversed (`a|b` means *a* nested within *b*; lessons within persons is
  `l|p`, not `p|l`), which makes the cluster bootstrap resample the wrong unit.
- Help files document both behaviours (`help mvgstudy` › Bootstrap › Jackknife
  size warning; `help mvdstudy` › Bootstrap D-study Details › Truncation).

## 1.3.3 — 2026-08-15
- Initial public release: mvgstudy, mvdstudy, mvcrr.
