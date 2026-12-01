{smcl}
{* *! version 1.6.0  01dec2026}{...}
{viewerdialog mvgstudy "dialog _mvgstudy"}{...}
{viewerjumpto "Syntax" "mvgstudy##syntax"}{...}
{viewerjumpto "Description" "mvgstudy##description"}{...}
{viewerjumpto "Options" "mvgstudy##options"}{...}
{viewerjumpto "Bootstrap options" "mvgstudy##bootstrap"}{...}
{viewerjumpto "Termlist expansion" "mvgstudy##expansion"}{...}
{viewerjumpto "Unbalanced designs" "mvgstudy##unbalanced"}{...}
{viewerjumpto "Known limitations" "mvgstudy##limitations"}{...}
{viewerjumpto "Post estimation" "mvgstudy##postestimation"}{...}
{viewerjumpto "Examples" "mvgstudy##examples"}{...}
{viewerjumpto "Stored results" "mvgstudy##results"}{...}
{viewerjumpto "Reference" "mvgstudy##reference"}{...}
{vieweralsosee "mvdstudy" "help mvdstudy"}{...}
{vieweralsosee "[MV] manova" "help manova"}{...}

{p2col:{bf:mvgstudy}} Variance and covariance component estimation for multifaceted designs  {p_end}
{p2colreset}{...}

{marker syntax}{...}
{title:Syntax}

{p 8 18 2}
{cmd:mvgstudy} {cmd:(}{depvarlist} {cmd:=} {it:termlist}{cmd:)} {ifin}
[{cmd:,} {it:options}]

{synoptset 24 tabbed}{...}
{synopthdr}
{synoptline}
{syntab:Missing outcomes}
{synopt:{opt miss:ing(rule)}}{cmd:listwise} (the default) or {cmd:pairwise}; see {help mvgstudy##unbalanced:Unbalanced designs and missing outcomes}{p_end}
{syntab:Bootstrap}
{synopt:{opt b:ootstrap}}activate bootstrap standard errors and BCa confidence intervals{p_end}
{synopt:{opt reps(#)}}number of bootstrap replications; default is {cmd:reps(1000)}{p_end}
{synopt:{opt ci:_level(#)}}confidence level as a percentage; default is {cmd:ci_level(95)}{p_end}
{synopt:{opt seed(#)}}random-number seed for reproducibility{p_end}
{synopt:{opt boot:unit(namelist)}}facet(s) to resample; default is the first facet of the shortest term{p_end}
{synoptline}

{p 8 10 2}
where {it:termlist} is a factor variable list of nested and crossed facets:

{p 8 10 2}
o Variables are assumed to be categorical

{p 8 10 2}
o The {cmd:#} symbol indicates crossing

{p 8 10 2}
o The {cmd:|} symbol indicates nesting: the term to the left is nested within the term to the right

{p 8 10 2}
o For fully-crossed or purely-nested designs, only the residual term need be given; {cmd:mvgstudy} expands it to the full termlist automatically. See {help mvgstudy##expansion:Termlist expansion}.

{p 8 10 2}
o Each effect may appear only once (terms with the same facets, such as {cmd:p#i} and {cmd:i#p}, are the same effect), and the longest term must be the residual, which contains every facet. A facet may not appear twice in a term, and no facet name may be empty ({cmd:i||p}, {cmd:p#}, {cmd:i|}). Violations exit with error code 198.

{p 8 10 2}
o The {cmd:=} may be written with or without surrounding spaces.
{p_end}


{marker description}{...}
{title:Description}

{pstd}{opt mvgstudy} estimates variance and covariance components for multifaceted generalizability designs, following Brennan (2001). It supports any combination of crossed and nested facets, univariate and multivariate outcome variables, balanced and unbalanced designs, and data with missing outcome values. {p_end}

{pstd}Requires Stata 19 or later. No dependencies outside official Stata (the Mata engine ships compiled in {cmd:lmvgstudy.mlib}).{p_end}

{pstd}For {bf:balanced designs}, the command uses the SSCP-based method-of-moments estimator derived from a MANOVA decomposition (Brennan, 2001, Ch. 9). {p_end}

{pstd}For {bf:unbalanced designs} (empty cells), the command uses the analogous TP-terms method (Henderson's Method 1; Brennan, 2001, Sec. 11.1.2). This is a method-of-moments estimator that constructs a linear system from count-weighted sums of squares and cross-products of cell means about the grand mean (TP terms) and a coefficient matrix (K) derived from cell counts. The system is solved exactly — no harmonic-mean approximation is made. The estimates are unbiased and do not change when a constant is added to an outcome, though they carry higher sampling variance than balanced-design estimates; for balanced data the TP solution equals the balanced estimates. Versions before 1.6.0 used CP terms; see {help mvgstudy##unbalanced:Unbalanced designs and missing outcomes}. {p_end}

{pstd}When {depvarlist} contains multiple variables, the command returns covariance component matrices (EMCP matrices) for each effect in {it:termlist}. When {depvarlist} contains one variable, the returned matrices are 1×1 and contain the corresponding variance components. {p_end}

{pstd}{bf:Missing outcome values:} By default ({cmd:missing(listwise)}) rows with any missing value in {depvarlist} are excluded before estimation, for balanced and unbalanced designs alike, and a note reports how many were excluded; with {cmd:missing(pairwise)} only rows on which every outcome is missing are excluded. Facet levels, the balance check, the degrees of freedom and the cell counts are all determined on the remaining rows, so a facet level whose every row has a missing outcome is not counted. {p_end}

{pstd}{bf:Data requirements.} Each facet in {it:termlist} must be a numeric variable (a string facet exits with error code 109; use {helpb encode}) with no missing values in the estimation sample (error code 416). Each combination of the facet variables may occur only once: the residual is the facet-crossing cell, and replicate observations within a cell are not supported (error code 459).{p_end}

{pstd}{bf:Nested facet codes.} Levels of a nested facet may be numbered within each parent (items 1..6 within every rater) or uniquely across parents (items 1..24); the results are identical. Internally the levels of a facet that always appears together with its parents are renumbered within each combination of parent levels, and its number of levels is the largest number of children observed in any parent combination.{p_end}


{marker options}{...}
{title:Options}

{dlgtab:Missing outcomes}

{phang}
{opt missing(rule)} sets how rows with missing outcome values are used.
{cmd:missing(listwise)}, the default, drops every row on which any outcome is
missing, so all outcomes share one estimation sample (as in earlier versions).
{cmd:missing(pairwise)} drops only rows on which every outcome is missing; each
variance is then estimated from the rows where that outcome is observed, and
each covariance from the rows of its two outcomes (see
{help mvgstudy##unbalanced:Unbalanced designs and missing outcomes}).  With
one outcome, or when all outcomes are observed on the same rows, the two rules
give the same result.  {cmd:missing(l)} and {cmd:missing(p)} are accepted.

{dlgtab:Bootstrap}

{phang}
{opt bootstrap} activates bootstrap standard errors and bias-corrected accelerated (BCa) confidence intervals for all EMCP covariance component matrices. When specified, {cmd:mvgstudy} runs {cmd:reps()} bootstrap replications by cluster-level resampling and stores the distribution for use by {helpb mvdstudy}. Bootstrap is strictly opt-in; all existing output is unchanged when this option is omitted.

{phang}
{opt reps(#)} specifies the number of bootstrap replications. The default is {cmd:reps(1000)}. Values of 200–500 are sufficient for SE estimation; 1000+ recommended for stable CI endpoints.

{phang}
{opt ci_level(#)} specifies the confidence level as a percentage, an integer from 1 to 99. The default is {cmd:ci_level(95)}; other values exit with error code 198.

{phang}
{opt seed(#)} sets the random-number seed before drawing bootstrap samples, ensuring reproducibility. If omitted, results will vary across runs.

{phang}
{opt bootunit(namelist)} specifies which facet or facets to use as the resampling unit. Each named facet must appear in {it:termlist}. The default is the first facet of the shortest term, after the terms are sorted by length (ties keep the order typed); when {it:termlist} starts with the object of measurement, as in all examples, that is the object. Specifying multiple facets (e.g., {cmd:bootunit(p i)}) resamples all listed facets simultaneously via Cartesian product (Li et al., 2023). A facet may be named only once.

{p 8 10 2}
{it:Bootstrap unit options (Li et al., 2023 taxonomy):}

{col 12}{hline 55}
{col 12}Specification{col 32}Resamples{col 50}Fixes
{col 12}{hline 55}
{col 12}{cmd:bootunit(p)}{col 32}persons{col 50}items, residual
{col 12}{cmd:bootunit(i)}{col 32}items{col 50}persons, residual
{col 12}{cmd:bootunit(p i)}{col 32}persons and items{col 50}residual
{col 12}{cmd:bootunit(p i h)}{col 32}all three facets{col 50}—
{col 12}{hline 55}


{marker bootstrap}{...}
{title:Bootstrap Details}

{pstd}{bf:BCa intervals.} The bootstrap uses bias-corrected accelerated (BCa) confidence intervals (Efron & Tibshirani, 1993, Ch. 14). The bias-correction term z0 is estimated from the proportion of bootstrap replicates below the point estimate, with replicates equal to it (within a relative tolerance of 1e-12) counted as one half, so that a replicate reproducing the point estimate up to rounding does not shift the interval. When the BCa adjustment is unstable for a quantity (1 - a(z0 + z) <= 0 at either end, where the BCa bounds can come out reversed), the percentile interval is reported for that quantity and a note says so. The acceleration term a is estimated from a leave-one-cluster-out jackknife at the {cmd:bootunit()} level; with several bootunit facets, one level of each facet is left out in turn and the jackknife values are centred within each facet. BCa intervals are preferred over percentile intervals because they correct for bias and skewness, which are common for near-zero variance component estimates.{p_end}

{pstd}{bf:Cluster-level resampling.} For each bootstrap replicate, unique values of each bootunit facet are sampled with replacement. All rows matching the sampled facet-level values are selected and their facet-level labels are re-indexed sequentially. For balanced designs this preserves cell structure, so the fast SSCP path is used for all replicates. For unbalanced designs the TP-terms path is used. Each replicate is estimated with the same {cmd:missing()} rule; a replicate or jackknife replicate is skipped, and reported in a note, when it needs a fallback estimator that the original estimate did not (a rank-deficient system) or cannot be estimated at all (under {cmd:missing(pairwise)}, for example when an outcome is absent from the replicate). An element that is not estimable in the original data is reported as missing in the bootstrap summary. A replicate that happens to be balanced (for example, one that misses the only incomplete person) uses the balanced path and is kept. Summaries use the replicates with non-missing values; a note reports when fewer than all replicates are usable.{p_end}

{pstd}{bf:Nested facets.} A facet {it:f} is nested within the facets to the right of the {cmd:|} of a term whose nested part is exactly {it:f} ({cmd:i|h}, {cmd:i|p#h}); a facet that is only crossed inside a nested term ({cmd:p} in {cmd:p#i|h}) is not nested. When a single bootunit facet is nested within another (e.g., {cmd:bootunit(h)} in a design where items are nested in raters), the command uses within-parent-group resampling: child-facet levels are resampled independently within each combination of parent-facet values. The jackknife for BCa acceleration leaves out one combination of parent-facet values at a time (the groups within which children are resampled); with a single parent this is one parent level.{p_end}

{pstd}{bf:Jackknife size warning.} If the jackknife has fewer than 10 leave-out units (for example, {cmd:bootunit(p)} in a termlist written {cmd:p|l} — persons nested within lessons — so that the jackknife runs over the few lesson indices), the command prints a warning that BCa acceleration estimates are unreliable. This almost always means the nesting direction in the termlist is reversed: {cmd:a|b} means {it:a} nested within {it:b}, so lessons within persons is {cmd:l|p}, not {cmd:p|l}.{p_end}

{pstd}{bf:Output.} One {cmd:r(emcp_table_}{it:eff}{cmd:)} matrix per effect, with rows named {it:v_vp} for all k² outcome pairs and columns {cmd:estimate}, {cmd:se}, {cmd:ci_lo}, {cmd:ci_hi}. Effect names containing {cmd:#} or {cmd:|} are sanitized (replaced with {cmd:_}) to satisfy Stata matrix name rules. When {cmd:emcp_table_}{it:eff} would exceed Stata's 32-character name limit (effect names longer than 21 characters), the matrix is returned as {cmd:r(emcp_table_}{it:i}{cmd:)}, where {it:i} is the effect's position in {cmd:r(effects)}; the output says so.{p_end}

{pstd}{bf:D-study propagation.} The stored bootstrap distribution is automatically available to {helpb mvdstudy} via the {cmd:bootstrap} option on that command. See {helpb mvdstudy} for details.{p_end}


{marker expansion}{...}
{title:Termlist Expansion}

{pstd}For fully-crossed or purely-nested designs, specifying only the residual term is sufficient. When {it:termlist} contains a single token, {cmd:mvgstudy} automatically derives all higher-level effects and constructs the full termlist before estimation. When a full multi-token termlist is already provided, the expansion code is a no-op.{p_end}

{pstd}{bf:Fully crossed designs} (residual contains {cmd:#} only): all 2^n - 1 non-empty subsets of the n facets are generated.{p_end}

{col 12}{hline 46}
{col 12}Shorthand{col 30}Expands to
{col 12}{hline 46}
{col 12}{cmd:p#i}{col 30}{cmd:p i p#i}
{col 12}{cmd:p#i#h}{col 30}{cmd:p i h p#i p#h i#h p#i#h}
{col 12}{hline 46}

{pstd}{bf:Purely nested designs} (single facet before {cmd:|}): the nesting suffix is expanded recursively, then the nested-facet term is appended.{p_end}

{col 12}{hline 46}
{col 12}Shorthand{col 30}Expands to
{col 12}{hline 46}
{col 12}{cmd:p|i}{col 30}{cmd:i p|i}
{col 12}{cmd:p|i|h}{col 30}{cmd:h i|h p|i|h}
{col 12}{cmd:p|i#h}{col 30}{cmd:i h i#h p|i#h}
{col 12}{hline 46}

{pstd}{bf:Ambiguous mixed designs}: when {cmd:#} appears before the first {cmd:|} (e.g., {cmd:p#i|h}), the shorthand is ambiguous — the same residual string could represent at least two distinct designs. {cmd:mvgstudy} exits with error code 198 and instructs the user to write the full termlist explicitly.{p_end}


{marker unbalanced}{...}
{title:Unbalanced Designs and Missing Outcomes}

{pstd}When cell sizes vary across conditions, {cmd:mvgstudy} automatically detects the imbalance and applies the analogous TP-terms estimator (Henderson's Method 1; Brennan, 2001, Sec. 11.1.2) instead of the balanced SSCP method. No user action is required. Balanced data use the SSCP (ANOVA) method, which the TP-terms estimator reproduces exactly. {p_end}

{pstd}{bf:Method.} For each effect β with observed cells b of size n_b and mean vectors ȳ_b, the TP term is T(β) = Σ_b n_b (ȳ_b − ȳ)(ȳ_b − ȳ)', where ȳ is the grand mean. Its expectation is Σ_α K[β,α] Σ(α), with K[β,α] = Σ_(b,a) n_ba²/n_b − Σ_a n_a²/n, where (b,a) runs over the observed cells of the facets of β and α together and n is the number of rows. The m × m system K × EMCP = T is solved for all variance and covariance elements at once (LU decomposition). The estimator is unbiased and invariant to adding a constant to the outcomes. {p_end}

{pstd}{bf:Change in version 1.6.0.} Earlier versions used CP terms (Brennan, 2001, Sec. 11.1.3; centred since 1.5.2) for unbalanced data. Both estimators are unbiased; in simulations the TP terms were never meaningfully less precise and reduced the standard deviation of interaction and residual components by up to 65%. Estimates for unbalanced data therefore differ from those of earlier versions (on the package's test designs typically by 0.01-0.03, at most 0.12 for the lowest-level components); balanced results are unchanged. {p_end}

{pstd}{bf:Pairwise.} With {cmd:missing(pairwise)}, outcomes observed on exactly the same rows are estimated together as above (balanced: SSCP; unbalanced: TP terms; balance is decided for each such group). The covariance of two outcomes observed on different rows uses the CP terms of Brennan (2001, Sec. 11.1.3) for two row sets, centred so that the estimator is invariant: for each effect β, over the cells C observed for both outcomes, CP*(β) = Σ_(b∈C) (m_bv − u_v)(m_bw − u_w), with m_bv the mean of outcome v in cell b and u_v the mean of the m_bv. {cmd:r(pair_method)} records the method of every element: 0 SSCP (balanced), 1 TP terms, 2 cross-pattern CP terms, 3 fallback to the listwise estimator on the rows where both outcomes are observed, 4 harmonic-mean approximation. Component matrices assembled this way need not be positive semidefinite; a note reports how many are not ({cmd:r(npsd)}). Facet levels, {cmd:r(df)} and {cmd:r(P)} describe the estimation sample (rows with at least one outcome observed); {cmd:r(df_outcome)} gives the degrees of freedom on each outcome's rows. {p_end}

{pstd}{bf:Stability.} If K is rank-deficient, the command falls back to the harmonic-mean approximation and issues a warning ({cmd:r(cp_solved)} = 0, {cmd:r(method)} = {cmd:harmonic}). Under {cmd:missing(pairwise)}, a rank-deficient cross-pattern system falls back to the listwise estimator on the jointly observed rows (code 3); if two outcomes are never observed on the same row the command stops with error 2000. In practice, well-posed designs with reasonable cell sizes solve without difficulty. {p_end}

{pstd}{bf:Notes.} An unbalanced design is reported with a note giving the number of empty cells of the fully crossed (or, for nested facets, maximally filled) layout.{p_end}

{pstd}{bf:Validated designs.} The following eight designs have been verified against hand-calculated estimates across five random seeds (balanced) and 12% random-deletion scenarios (unbalanced). The last listed component for each design is the residual, denoted (e).{p_end}

{col 5}{hline 74}
{col 5}Design{col 14}Termlist{col 44}Variance components
{col 5}{hline 74}
{col 5}p×i{col 14}{cmd:p i p#i}{col 44}p, i, p#i (e)
{col 5}i:p{col 14}{cmd:p i|p}{col 44}p, i|p (e)
{col 5}p×i×h{col 14}{cmd:p i h p#i p#h i#h p#i#h}{col 44}p, i, h, p#i, p#h, i#h, p#i#h (e)
{col 5}p×(i:h){col 14}{cmd:p h i|h p#h p#i|h}{col 44}p, h, i|h, p#h, p#i|h (e)
{col 5}(i:p)×h{col 14}{cmd:p h i|p p#h h#i|p}{col 44}p, h, i|p, p#h, h#i|p (e)
{col 5}i:(p×h){col 14}{cmd:p h p#h i|p#h}{col 44}p, h, p#h, i|p#h (e)
{col 5}(i×h):p{col 14}{cmd:p i|p h|p h#i|p}{col 44}p, i|p, h|p, h#i|p (e)
{col 5}i:h:p{col 14}{cmd:p h|p i|h|p}{col 44}p, h|p, i|h|p (e)
{col 5}{hline 74}

{pstd}{bf:Validity under random missingness.} Each design was tested with approximately 12% of observations removed at random. Deletion is at the observation level (one row = one person-condition cell), with each row independently flagged for removal with probability 0.12. A minimum of three observations per level of each facet is enforced: any flagged row that would leave a facet level with fewer than three observations is restored. The resulting datasets have approximately 88% of the balanced observations, with unequal cell sizes across all facets. The unbalanced estimator produced non-missing, finite EMCP matrices in all cases across five random seeds. {p_end}

{pstd}{bf:Sensitivity to minimal imbalance.} A separate test removed exactly one observation from a balanced p×i dataset (50 persons × 6 items = 300 observations), leaving one person with five rather than six item scores. This 0.3% reduction in data triggers the unbalanced (TP-terms) path and verifies that the estimator gives sensible results even for near-balanced data. Maximum relative deviation from the fully balanced EMCP estimates was less than 5% in all cases. {p_end}


{marker limitations}{...}
{title:Known Limitations}

{pstd}{bf:Rank-deficient K matrix.} With extreme imbalance or very sparse cell structures the K coefficient matrix may be rank-deficient. The command falls back to the harmonic-mean approximation automatically and issues a warning; those results may be biased relative to the exact TP-terms solution.{p_end}

{pstd}{bf:Outcomes measured on different facet levels by design.} Designs in which each outcome is measured on its own set of conditions (Brennan's p• × i° designs, for example a different item set per outcome) can be run with {cmd:missing(pairwise)} when the cross-pattern system is of full rank, but the residual covariance is then not identified separately, and the command may stop with error 2000. A dedicated treatment is planned for a later version.{p_end}

{pstd}{bf:Effects with df <= 0.} On the fallback path the degrees of freedom come from observed cell counts and can be zero or negative when facets are confounded (for example, every person rated on a different single item); a facet with one level also gives df = 0. Such an effect has no mean-square matrix and is not estimable: its component, and the component of every effect whose expected-mean-square equation involves it (every effect contained in it), are set to missing, and a note names them.{p_end}


{marker postestimation}{...}
{title:Post Estimation Commands}

{pstd}The variance and covariance components estimated by {cmd:mvgstudy} can be used in many subsequent analyses. The {helpb mvdstudy} command projects reliability coefficients over varying facet sample sizes (decision study). The {helpb mvcrr} command computes the projected construct-relevant reliability (CRR) for LLM-classifier measurement designs, from a G-study of per-lesson intercept, separation, and prevalence estimates. The internal Mata object {cmd:c} persists across calls so multiple post-estimation commands can be run without repeating the G-study. To release it after all post-estimation analyses are complete, run:{p_end}

{p 8 10 2}
{stata mata drop c}

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Commands}{p_end}
{synopt:{helpb mvdstudy}} Decision study for univariate and multivariate multifaceted designs{p_end}
{synopt:{helpb mvcrr}} Projected construct-relevant reliability (CRR) with optional bootstrap BCa CIs{p_end}


{marker results}{...}
{title:Stored Results}

{pstd}
{cmd:mvgstudy} stores the following in {cmd:r()}:

{synoptset 26 tabbed}{...}
{p2col 5 26 30 2: Scalars}{p_end}
{synopt:{cmd:r(N)}}number of rows in the estimation sample{p_end}
{synopt:{cmd:r(cp_solved)}}1 if the data are unbalanced (for some element) and every element was solved exactly (no harmonic-mean fallback); 0 for balanced data and when the harmonic-mean fallback was used. Superseded by {cmd:r(method)} and {cmd:r(pair_method)}{p_end}
{synopt:{cmd:r(npsd)}}number of component matrices that are not positive semidefinite{p_end}

{p2col 5 26 30 2: Macros}{p_end}
{synopt:{cmd:r(missing)}}{cmd:listwise} or {cmd:pairwise}{p_end}
{synopt:{cmd:r(method)}}{cmd:anova} (balanced), {cmd:TP}, {cmd:harmonic} (fallback), or {cmd:pairwise} (see {cmd:r(pair_method)}){p_end}
{synopt:{cmd:r(varlist)}}outcome variables, duplicates removed{p_end}
{synopt:{cmd:r(effects)}}effects in the order of {cmd:r(emcp}{it:i}{cmd:)}: the expanded termlist sorted by length (ties keep the typed order){p_end}

{p2col 5 26 30 2: Matrices}{p_end}
{synopt:{cmd:r(df)}}degrees of freedom for each effect in {it:termlist}{p_end}
{synopt:{cmd:r(P)}}upper triangular matrix of EMCP equation coefficients (SSCP path; returned on every path, but not used for the estimates when {cmd:r(cp_solved)} = 1){p_end}
{synopt:{cmd:r(emcp}{it:i}{cmd:)}}covariance component matrix for the {it:i}th effect of {cmd:r(effects)}{p_end}
{synopt:{cmd:r(n_pair)}}k × k: number of rows on which both outcomes are observed (diagonal: each outcome's rows){p_end}
{synopt:{cmd:r(pair_method)}}k × k: method of each element; 0 SSCP, 1 TP terms, 2 cross-pattern CP terms, 3 listwise fallback on the jointly observed rows, 4 harmonic-mean approximation{p_end}
{synopt:{cmd:r(df_outcome)}}({cmd:missing(pairwise)} only) degrees of freedom of each effect on each outcome's rows{p_end}

{pstd}When {cmd:bootstrap} is specified, {cmd:mvgstudy} additionally stores:{p_end}

{synoptset 26 tabbed}{...}
{p2col 5 26 30 2: Matrices (bootstrap)}{p_end}
{synopt:{cmd:r(emcp_table_}{it:eff}{cmd:)}}bootstrap summary for effect {it:eff}: k²×4 matrix with rows {it:v_vp} for all outcome pairs and columns {cmd:estimate}, {cmd:se}, {cmd:ci_lo}, {cmd:ci_hi}. Effect names with {cmd:#} or {cmd:|} are sanitized to {cmd:_}; {cmd:r(emcp_table_}{it:i}{cmd:)} ({it:i} = position in {cmd:r(effects)}) when the name would exceed 32 characters.{p_end}


{marker examples}{...}
{title:Examples}

{pstd}{cmd:mvgstudyexampledata.dta} is a simulated dataset with 50 persons (p), 6 items (i), and 4 raters (h) measured on two outcomes (x1 and x2) in a fully-crossed p×i×h design (1,200 observations). It was generated from a multivariate random effects model using seed 90210; see {cmd:gen_mvgstudyexampledata.do} in the same directory for the data-generating code and population parameters.{p_end}

{hline}
{pstd}G-study: persons by items by raters, two outcomes{p_end}

{p 8 10 2}{stata use mvgstudyexampledata.dta, clear}{p_end}
{p 8 10 2}{stata mvgstudy (x1 x2 = p i h p#i p#h i#h p#i#h)}{p_end}

{hline}
{pstd}Bootstrap BCa confidence intervals for all components (boot-p, B=200){p_end}

{p 8 10 2}{stata use mvgstudyexampledata.dta, clear}{p_end}
{p 8 10 2}{stata mvgstudy (x1 x2 = p i h p#i p#h i#h p#i#h), bootstrap reps(200) seed(42) ci_level(95)}{p_end}
{p 8 10 2}{stata matrix boot_p = r(emcp_table_p)}{p_end}
{p 8 10 2}{stata matlist boot_p, format(%8.4f)}{p_end}

{hline}
{pstd}Bootstrap with rater resampling (boot-h){p_end}

{p 8 10 2}{stata use mvgstudyexampledata.dta, clear}{p_end}
{p 8 10 2}{stata mvgstudy (x1 x2 = p i h p#i p#h i#h p#i#h), bootstrap reps(200) seed(42) bootunit(h)}{p_end}

{hline}
{pstd}G-study then D-study with bootstrap CIs{p_end}

{p 8 10 2}{stata use mvgstudyexampledata.dta, clear}{p_end}
{p 8 10 2}{stata mvgstudy (x1 x2 = p i h p#i p#h i#h p#i#h), bootstrap reps(200) seed(42)}{p_end}
{p 8 10 2}{stata mvdstudy, object(p) errortype(relative) current bootstrap ci_level(95)}{p_end}

{hline}
{pstd}Univariate G-study (single outcome){p_end}

{p 8 10 2}{stata use mvgstudyexampledata.dta, clear}{p_end}
{p 8 10 2}{stata mvgstudy (x1 = p i h p#i p#h i#h p#i#h)}{p_end}


{marker reference}{...}
{title:References}

{phang}
Brennan, R. L. (2001). {it:Generalizability theory}. Springer. https://doi.org/10.1007/978-1-4757-3456-0
{p_end}

{phang}
Efron, B., & Tibshirani, R. J. (1993). {it:An introduction to the bootstrap}. CRC Press.
{p_end}

{phang}
Li, G., Michaelides, M. P., & Haertel, E. (2023). Bootstrap confidence intervals for generalizability theory variance components. {it:PLOS ONE}, 18(7), e0288069.
{p_end}
