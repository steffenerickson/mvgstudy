//----------------------------------------------------------------------------//
// mvgstudy Mata source  version 1.6.0  01dec2026
// Compiled into lmvgstudy.mlib by build_mlib.do.  Not installed by the .pkg.
//----------------------------------------------------------------------------//
mata

// Standalone functions

// Split "(varlist = termlist)" into the locals vars and effects.  The "=" is
// located in the string, not among the tokens, so it may be written with or
// without surrounding spaces (v1.5.2; "x2=p" used to drop both tokens).
void parse_equation_mata(string scalar equation)
{
	string scalar		s
	string rowvector	vars, effs
	real scalar			eq

	s  = subinstr(subinstr(equation, "(", ""), ")", "")
	eq = strpos(s, "=")
	if (eq == 0) {
		errprintf("mvgstudy: invalid syntax -- expected (varlist = termlist)\n")
		exit(198)
	}
	if (strpos(substr(s, eq + 1, .), "=") > 0) {
		errprintf("mvgstudy: invalid syntax -- more than one '=' in (varlist = termlist)\n")
		exit(198)
	}
	vars = tokens(substr(s, 1, eq - 1))
	effs = tokens(substr(s, eq + 1, .))
	if (length(vars) == 0) {
		errprintf("mvgstudy: invalid syntax -- no outcome variables before '='\n")
		exit(198)
	}
	if (length(effs) == 0) {
		errprintf("mvgstudy: invalid syntax -- no terms after '='\n")
		exit(198)
	}
	st_local("vars",    invtokens(vars))
	st_local("effects", invtokens(effs))
}

// Term syntax (v1.5.2): every term is facet names joined by "#" (crossing)
// and "|" (nesting), with no empty name ("i||p", "p#", "|p") and no facet
// repeated within the term ("p#p").  Called on the termlist as typed.
void _mvg_check_terms(string rowvector effs)
{
	string rowvector	toks
	real scalar			e

	for (e = 1; e <= length(effs); e++) {
		if (regexm(effs[e], "^[#|]") | regexm(effs[e], "[#|]$") |
		    regexm(effs[e], "[#|][#|]")) {
			errprintf("mvgstudy: malformed term '%s' (empty facet name around '#' or '|')\n", effs[e])
			exit(198)
		}
		toks = tokens(subinstr(subinstr(effs[e], "|", " "), "#", " "))
		if (rows(uniqrows(toks')) < length(toks)) {
			errprintf("mvgstudy: malformed term '%s' (a facet appears more than once)\n", effs[e])
			exit(198)
		}
	}
}

// Design checks on the expanded, length-sorted termlist (v1.5.2): no two
// terms may have the same facet set (e.g. "p#i" and "i#p", or "p" twice),
// and the last (longest) term must contain every facet -- it is the residual
// that the EMS and CP-terms solutions are built around.
void _mvg_check_design(string rowvector effs)
{
	string rowvector	allf, lastf, missf
	string scalar		k1, k2
	real scalar			e, e2, f

	for (e = 1; e <= length(effs); e++) {
		k1 = invtokens(sort(tokens(subinstr(subinstr(effs[e], "|", " "), "#", " "))', 1)')
		for (e2 = e + 1; e2 <= length(effs); e2++) {
			k2 = invtokens(sort(tokens(subinstr(subinstr(effs[e2], "|", " "), "#", " "))', 1)')
			if (k1 == k2) {
				errprintf("mvgstudy: terms '%s' and '%s' have the same facets; each effect may appear only once\n",
				          effs[e], effs[e2])
				exit(198)
			}
		}
	}
	allf  = uniqrows(tokens(subinstr(subinstr(invtokens(effs), "|", " "), "#", " "))')'
	lastf = tokens(subinstr(subinstr(effs[length(effs)], "|", " "), "#", " "))
	missf = J(1, 0, "")
	for (f = 1; f <= length(allf); f++) {
		if (sum(lastf :== allf[f]) == 0) missf = (missf, allf[f])
	}
	if (length(missf) > 0) {
		errprintf("mvgstudy: the longest term '%s' lacks facet(s) %s; the termlist must include the\n",
		          effs[length(effs)], invtokens(missf))
		errprintf("  highest-order (residual) term containing every facet\n")
		exit(198)
	}
}

void expand_if_residual()
{
	string scalar		effects_str, residual
	string rowvector	pipe_toks, canon_facets, result

	effects_str = st_local("effects")
	if (length(tokens(effects_str)) != 1) return

	residual = tokens(effects_str)[1]

	if (strpos(residual, "|") > 0) {
		pipe_toks = tokens(residual, "|")
		if (strpos(pipe_toks[1], "#") > 0) {
			errprintf("mvgstudy: ambiguous termlist '%s'\n", residual)
			errprintf("  Multiple facets appear before '|'; this could be a\n")
			errprintf("  fully-nested design or a partially-crossed design.\n")
			errprintf("  Specify the full termlist explicitly.\n")
			exit(198)
		}
	}

	canon_facets = sort(tokens(subinstr(subinstr(residual,"|"," "),"#"," "))', 1)'
	result = _expand_residual(residual, canon_facets)
	st_local("effects", invtokens(result))
}

string rowvector _expand_residual(string scalar residual, string vector canon)
{
	string rowvector	pipe_toks, facs, nesting_parts, result, beta
	string scalar		nesting_suffix
	real scalar			n, b, j, k

	if (strpos(residual, "|") == 0) {
		facs   = tokens(subinstr(residual, "#", " "))
		n      = length(facs)
		result = J(1, 0, "")
		for (b=1; b<2^n; b++) {
			beta = J(1, 0, "")
			for (j=1; j<=n; j++) {
				if (mod(floor(b/(2^(j-1))),2)==1) beta = (beta, facs[j])
			}
			result = (result, _canon_join(beta, canon))
		}
		return(result)
	}
	else {
		pipe_toks     = tokens(residual, "|")
		nesting_parts = J(1, 0, "")
		for (k=3; k<=length(pipe_toks); k=k+2) nesting_parts = (nesting_parts, pipe_toks[k])
		nesting_suffix = invtokens(nesting_parts, "|")
		result = (_expand_residual(nesting_suffix, canon), pipe_toks[1] + "|" + nesting_suffix)
		return(result)
	}
}

string scalar _canon_join(string rowvector subset, string vector canon)
{
	string rowvector	out
	real scalar			fi, j, found

	out = J(1, 0, "")
	for (fi=1; fi<=length(canon); fi++) {
		found = 0
		for (j=1; j<=length(subset); j++) {
			if (canon[fi]==subset[j]) found = 1
		}
		if (found) out = (out, canon[fi])
	}
	return(invtokens(out, "#"))
}

// True iff facet 'fac' appears as a whole token in effect string 'eff'.
// Splits eff on "#" and "|" so it works for crossed/nested effect forms.
// Why: strpos(eff, fac) gives false positives when one facet name is a
// non-delimited substring of another (e.g. facets p and pr; "p" is found
// in "pr#i" by strpos but is not actually a facet of that effect).
real scalar _facet_in_effect(string scalar eff, string scalar fac)
{
	string rowvector toks
	real scalar      t
	toks = tokens(subinstr(subinstr(eff, "|", " "), "#", " "))
	for (t = 1; t <= length(toks); t++) {
		if (toks[t] == fac) return(1)
	}
	return(0)
}

// True iff every facet in eff_A is also a facet in eff_B (subset of facets).
// Splits both on "#" and "|".  Used by get_p() to decide which P[row,col] cells
// to retain.  Replaces the old concatenated-string strpos check, which mis-
// handled cases like p,r subset of p,t,r ("pr" is not a substring of "ptr").
real scalar _effect_subset(string scalar eff_A, string scalar eff_B)
{
	string rowvector toks_A, toks_B
	real scalar      a, b, found
	toks_A = tokens(subinstr(subinstr(eff_A, "|", " "), "#", " "))
	toks_B = tokens(subinstr(subinstr(eff_B, "|", " "), "#", " "))
	for (a = 1; a <= length(toks_A); a++) {
		found = 0
		for (b = 1; b <= length(toks_B); b++) {
			if (toks_A[a] == toks_B[b]) found = 1
		}
		if (!found) return(0)
	}
	return(1)
}

// BCa bias-correction proportion (v1.5.2, S25): share of bootstrap values
// below theta_hat, counting values equal to theta_hat (within 1e-12
// relative) as one half, so a replicate that reproduces the point estimate up
// to rounding does not move z0 by floating-point noise.
// z0 = invnormal(_mvg_bca_prop_less(boot, theta)) after clamping.
real scalar _mvg_bca_prop_less(real colvector boot_vals, real scalar theta_hat)
{
	real scalar    tol
	real colvector tie

	if (rows(boot_vals) == 0) return(.)
	tol = 1e-12 * abs(theta_hat)
	tie = (abs(boot_vals :- theta_hat) :<= tol)
	return((sum((boot_vals :< theta_hat) :& !tie) + 0.5 * sum(tie)) / rows(boot_vals))
}

// ---------------------------------------------------------------------------
// v1.6.0: helpers for missing(pairwise) and the cross-pattern CP terms
// ---------------------------------------------------------------------------

// Column means over the nonmissing values of each column (Mata's mean() drops
// a row when any of its values is missing, which is listwise).
real rowvector _mvg_colmeans(real matrix Y)
{
	real rowvector out
	real colvector sel
	real scalar    j

	out = J(1, cols(Y), .)
	for (j = 1; j <= cols(Y); j++) {
		sel = selectindex(Y[., j] :< .)
		if (rows(sel)) out[j] = mean(Y[sel, j])
	}
	return(out)
}

// Group id 1..G of the rows of a matrix already sorted on all its columns.
real colvector _mvg_cellgroup(real matrix Ks)
{
	if (rows(Ks) == 1) return(1)
	return(runningsum(1 \ (rowsum(Ks[|2,1 \ rows(Ks),cols(Ks)|] :!= Ks[|1,1 \ rows(Ks)-1,cols(Ks)|]) :> 0)))
}

// Cell id 1..G (lexicographic in the columns of Zs) of every row of Zs.
real colvector _mvg_ids(real matrix Zs)
{
	real colvector o, id

	o      = order(Zs, 1..cols(Zs))
	id     = J(rows(Zs), 1, .)
	id[o]  = _mvg_cellgroup(Zs[o, .])
	return(id)
}

// Per-cell sums of x for cell ids 1..G that all occur in id.
real colvector _mvg_csum(real colvector id, real colvector x)
{
	real colvector o

	o = order(id, 1)
	return(panelsum(x[o], panelsetup(id[o], 1)))
}

// Columns of facets that occur in effect (flat facet set, "#" and "|" ignored).
real rowvector _mvg_cols(string scalar effect, string rowvector facets)
{
	string rowvector f
	real rowvector   c
	real scalar      i, j

	f = tokens(subinstr(subinstr(effect, "|", " "), "#", " "))
	c = J(1, 0, .)
	for (j = 1; j <= length(facets); j++) {
		for (i = 1; i <= length(f); i++) {
			if (f[i] == facets[j]) {
				c = (c, j)
				break
			}
		}
	}
	return(c)
}

// Cross-pattern CP terms for one outcome pair (v1.6.0; Brennan 2001, Sec. 11.1.3,
// centred as in 1.5.2).  yv and yw hold missing values where the outcome is not
// observed; Z holds the (normalized) facet codes of all rows.  For effect beta,
// C = beta cells observed for both outcomes, m_bv = mean of v over its rows in b:
//   CP*_vw(beta)  = sum_{b in C} (m_bv - u_v)(m_bw - u_w),  u_v = mean_{b in C} m_bv
//   K*_vw[beta,a] = sum_{b in C} sum_a p_bva p_bwa - (1/|C|) sum_a (sum_b p_bva)(sum_b p_bwa)
//   p_bva = (# rows of v in b and a) / (# rows of v in b)
// With identical row sets this is exactly the 1.5.2 centred CP estimator.
// Returns (K, q), m x (m+1), or J(0,0,.) when some effect has no common cell.
real matrix _mvg_cpx(real matrix Z, real colvector yv, real colvector yw,
                     string rowvector effects, string rowvector facets)
{
	real scalar    m, i, j, nC
	real colvector mv, mw, xv, xw, idb, idbg, ida, nbv, nbw, inC, C, mbv, mbw
	real colvector cv, cw, pv, pw, bmap, amap, Sv, Sw
	real rowvector cb, ca, cu
	real matrix    K, q

	m  = length(effects)
	mv = (yv :< .)
	mw = (yw :< .)
	xv = editmissing(yv :- mean(select(yv, mv)), 0)
	xw = editmissing(yw :- mean(select(yw, mw)), 0)
	K  = J(m, m, .)
	q  = J(m, 1, .)
	for (i = 1; i <= m; i++) {
		cb  = _mvg_cols(effects[i], facets)
		idb = _mvg_ids(Z[., cb])
		nbv = _mvg_csum(idb, mv)
		nbw = _mvg_csum(idb, mw)
		inC = (nbv :> 0) :& (nbw :> 0)
		nC  = sum(inC)
		if (nC == 0) return(J(0, 0, .))
		C    = selectindex(inC)
		mbv  = _mvg_csum(idb, xv)[C] :/ nbv[C]
		mbw  = _mvg_csum(idb, xw)[C] :/ nbw[C]
		q[i] = sum((mbv :- mean(mbv)) :* (mbw :- mean(mbw)))
		for (j = 1; j <= m; j++) {
			ca   = _mvg_cols(effects[j], facets)
			cu   = uniqrows((cb, ca)')'
			idbg = _mvg_ids(Z[., cu])
			ida  = _mvg_ids(Z[., ca])
			bmap = J(max(idbg), 1, .)
			amap = J(max(idbg), 1, .)
			bmap[idbg] = idb
			amap[idbg] = ida
			cv   = _mvg_csum(idbg, mv)
			cw   = _mvg_csum(idbg, mw)
			pv   = editmissing(cv :/ nbv[bmap], 0) :* inC[bmap]
			pw   = editmissing(cw :/ nbw[bmap], 0) :* inC[bmap]
			Sv   = _mvg_csum(amap, pv)
			Sw   = _mvg_csum(amap, pw)
			K[i, j] = sum(pv :* pw) - sum(Sv :* Sw) / nC
		}
	}
	return((K, q))
}

// Class Definition

class mvgstudy
{

	//----------//
	public:
	//---------//

	// Constructor: initializes flags that gate notes (v1.5.2)
	void new()

	// Gstudy routines
	void init_inputs()
	void init_inputs_direct()
	void mvgstudy_main_routine()
	void force_unbal_solve()    // test hook (v1.6.0): re-estimate the current data via the unbalanced (TP-terms) path

	// D Study routines
	void init_dstudyinputs()
	void mvdstudy_main_routine()

	// Push projection matrices to Stata and set colnames/vars locals for display
	void export_projections()

	// Phase 10: Bootstrap CIs (boot-p/i/pi/etc.; Li 2023)
	void run_bootstrap()
	void push_boot_r_matrix()
	string rowvector _nesting_parents()   // returns parent facets if bootunit is nested

	// Phase 10d: D-study bootstrap propagation
	void run_dstudy_bootstrap()
	void push_dstudy_r_matrix()

	// Phase 11: fixed-facet D-study augmentation
	void apply_fixed_facets()
	void restore_fixed_facets()

	// Phase 12/13: projected construct-relevant reliability (CRR), generalized
	void _crr_setup()       // design-level setup; call before the three below
	void compute_crr()
	void run_crr_bootstrap()
	void compute_crr_sr()   // single-replication mode

	// Phase 13: resolved CRR design inputs, read by the mvcrr wrapper for display
	string rowvector crr_facets     // random non-object facets (post-augmentation)
	real rowvector   crr_facetn     // their D-study sizes as resolved
	real scalar      crr_deps       // divisor applied to sigma2_eps

	// v1.5.2 (S27): estimation sample, set by the mvgstudy wrapper
	real colvector   est_obs        // observation numbers of the rows used
	string scalar    est_sig        // _datasignature (fast) of est_sigvars
	string scalar    est_sigvars    // outcome and facet variables signed
	string rowvector est_facvars    // facet variables
	real matrix      est_Z          // their raw values on the est_obs rows

	// Mata functions used in stata wrapper program
	string matrix sortbylength()
	real vector flip_select()

	// BCa interval for one quantity (public for testing, v1.5.2)
	real rowvector bca_ci()

	// Gstudy objects
	string vector   effects
	string vector 	facets
	string vector 	varlist
	real vector		facetlevels
	real vector 	flproducts
	real vector 	df
	real matrix     P
	real matrix     compsstacked
	transmorphic  	sscplist
	transmorphic  	mscplist
	transmorphic  	covcomps

	// v1.6.0: missing-data rule and per-element method record (SPEC_16 §3-§5)
	string scalar   missing_rule    // "listwise" (default) or "pairwise"
	string scalar   method_         // anova | TP | harmonic | pairwise
	real matrix     pair_method     // k x k: 0 ANOVA, 1 TP, 2 cross-pattern CP, 3 joint-row fallback, 4 harmonic
	real matrix     n_pair          // k x k: rows with both outcomes observed
	real matrix     df_outcome      // m x k: df of each effect on each outcome's rows (pairwise)
	real scalar     npsd            // component matrices with a negative eigenvalue
	real scalar     err_rc          // error found during estimation (raised by the caller unless quiet_)
	string scalar   err_msg
	real scalar     pw_done         // 1 = components set by estimate_pairwise()

	// Phase 8: CP terms fields
	real matrix     K_mat
	transmorphic    cpcache
	real scalar     cp_solved

	// Data (stored for direct SSCP computation and Phase 4 residuals)
	real matrix     Y_data
	real matrix     Z_data

	// Phase 10: Bootstrap fields
	real scalar     boot_B
	real scalar     boot_ci_alpha
	real scalar     boot_cluster_col
	transmorphic    boot_store
	transmorphic    jack_store
	real scalar     quiet_          // 1 = suppress per-rep messages (set in bootstrap loop)

	// Phase 12b: per-rep outcome means (B x k and n_jack x k), stored by
	// run_bootstrap so run_crr_bootstrap can propagate Abar/Jbar/mupi
	real matrix     boot_means
	real matrix     jack_means

	// Phase 12c: per-rep person-weighted outcome means (mean of within-object
	// means, grouped by the first facet of effects[1]); differ from
	// boot_means/jack_means only under unbalance
	real matrix     boot_pwmeans
	real matrix     jack_pwmeans

	// Phase 10d: D-study bootstrap summary
	transmorphic    dstudy_boot_summary   // asarray: varname → (n_rows*3)×4 matrix
	real scalar     ds_trunc_             // 1 = truncate negative components at 0 (set only inside run_dstudy_bootstrap)
	real scalar     ds_ntrunc_            // count of replicate components truncated

	// Phase 11: saved state for fixed-facet restoration
	string vector   orig_effects
	transmorphic    orig_covcomps
	string vector   orig_facets
	real vector     orig_facetlevels

	// Dstudy objects
	string scalar objmeasurement
	real scalar errortype
	real vector projectionnum
	real scalar observe_only
	real colvector weights
	string matrix projectionmat
	string rowvector uniqueffects
	transmorphic  	projections

	//----------//
	private:
	//----------//

	// Gstudy internal routines
	void get_facetlevelproducts()
	void get_p()
	void get_mscplist()
	void get_compsstacked()
	void emcpmatrixprocedure()

	// Direct SSCP engine (Phase 1+3+4)
	void             get_df_balanced()
	void             get_df_unbalanced()
	void             get_sscp_all()
	real matrix      get_sscp_for_effect()
	real matrix      get_sscp_nested()
	void             _cache_cellmeans()
	void             get_eff_facetlevels()
	real scalar      is_balanced()
	string scalar    _canonical_key()
	transmorphic     _build_idx_map()
	transmorphic     cmcache
	transmorphic     szcache
	real scalar      is_bal
	real matrix      eff_fl_mat

	// Phase 8: unbalanced engine (TP terms since v1.6.0)
	void             filter_missing_values()
	void             get_tp_all()
	void             get_tp_coefficients()
	real scalar      _kcoef_tp()
	void             estimate_pairwise()
	void             _count_npsd()
	void             solve_cp_system()
	string scalar    _flat_key()
	string rowvector _flat_facets()
	string rowvector _setdiff()
	real rowvector   _find_facet_cols_in_key()
	real matrix      _get_means_only()

	// v1.5.2: nested-facet coding (S3)
	void             _renumber_nested()

	// Phase 10: BCa helpers (bca_ci is public from v1.5.2 so it can be tested)
	real scalar    bca_acceleration()
	real colvector jack_grp_      // v1.5.2 (S34): jackknife row -> bootunit facet (group) id
	real colvector _jgrp()
	void           _boot_notes()
	real scalar    bca_nfb_         // BCa intervals that fell back to percentile (S32)

	// Phase 12/13: CRR internals
	real rowvector   _crr_resolve_idx()
	real rowvector   _crr_core()
	real rowvector   _pw_means()
	real scalar      _crr_obj_col()
	string rowvector _crr_facet_set()
	real scalar      _crr_union_effect()
	real matrix      _crr_psd()
	real matrix      _crr_raw_stack()
	void             _crr_push()

	// v1.5.2 (S10): replicate components for the D-study bootstrap
	void             _ds_rep_covcomps()

	// Phase 11: augmentation weights (original effects x augmented effects);
	// empty when no fixed facets are applied
	real matrix      aug_w

	// Phase 13: design-level CRR state (set by _crr_setup) and the per-effect
	// detail of the last _crr_core call (read by _crr_push)
	real rowvector   crr_idx
	string scalar    crr_obj
	real scalar      crr_objcol
	real scalar      crr_oi
	real scalar      crr_m
	real scalar      crr_sr
	real scalar      crr_srnl
	real rowvector   crr_use
	real rowvector   crr_div
	real matrix      crr_pair
	string rowvector crr_names
	real matrix      crr_lastcomps
	real matrix      crr_lastcov
	real matrix      crr_lasterr
	string colvector crr_lastnames
	string colvector crr_lasterrnm

	// Dstudy internal routines
	void absolute_errors_effects()
	void relative_errors_effects()
	real matrix errorprojections()
	void combine_matrices()
	real matrix rowwise_nonzero_product()
	real matrix compositevariance()
	real vector extract_bracket_numbers()

	real vector errorvariances
	real scalar  objmeasurevariance

}

// Public Routines

// quiet_ gates the notes printed by init_inputs_direct / solve_cp_system /
// emcpmatrixprocedure.  It was never initialized before v1.5.2, and a missing
// value is true in Mata, so the notes never printed on the main object.
// Scratch instances in run_bootstrap set quiet_ = 1 before each init.
void mvgstudy::new()
{
	quiet_       = 0
	bca_nfb_     = 0
	missing_rule = "listwise"
	err_rc       = 0
	err_msg      = ""
	pw_done      = 0
}

void mvgstudy::init_inputs(transmorphic sscplist,
                           string vector effects,
                           string vector facets,
                           string vector varlist,
                           real vector facetlevels,
                           real df)
{
	this.sscplist    = sscplist
	this.effects     = effects
	this.facets      = facets
	this.varlist     = varlist
	this.facetlevels = facetlevels
	this.df          = df
}

void mvgstudy::mvgstudy_main_routine()
{
	if (err_rc) return
	get_facetlevelproducts()
	get_p()
	if (!(cp_solved | pw_done)) {
		get_mscplist()
		get_compsstacked()
		emcpmatrixprocedure()
	}
	_count_npsd()
}

// v1.6.0: number of component matrices with an eigenvalue below
// -1e-12 x the largest absolute variance of that matrix (tolerance as mvcrr S33).
void mvgstudy::_count_npsd()
{
	real matrix  S
	real scalar  i, tol

	npsd = 0
	for (i = 1; i <= length(effects); i++) {
		S = asarray(covcomps, "emcp" + strofreal(i))
		if (missing(S)) continue
		tol = 1e-12 * max(abs(diagonal(S)))
		if (min(symeigenvalues((S + S') / 2)) < -tol) npsd++
	}
}

void mvgstudy::init_dstudyinputs(string scalar objmeasurement,
                                 real scalar errortype,
                                 real vector projectionnum_vec,
                                 real scalar observe_only_flag,
                               | real vector weights_in)
{
	real scalar  fi
	real vector  design_nonobj_n

	this.objmeasurement = objmeasurement
	this.errortype      = errortype
	this.observe_only   = observe_only_flag
	if (args()>4) this.weights = weights_in
	else          this.weights = J(0,0,.)

	// Build observed-n vector for non-object facets (canonical order)
	design_nonobj_n = J(1, 0, .)
	for (fi=1; fi<=length(facets); fi++) {
		if (facets[fi] != objmeasurement) design_nonobj_n = (design_nonobj_n, facetlevels[fi])
	}

	if (observe_only_flag) {
		// Use observed G-study sample sizes directly
		this.projectionnum = design_nonobj_n
	}
	else {
		if (length(projectionnum_vec) == 1) {
			// Replicate single value to all non-object facets
			this.projectionnum = J(1, length(design_nonobj_n), projectionnum_vec[1,1])
		}
		else if (length(projectionnum_vec) == length(design_nonobj_n)) {
			this.projectionnum = projectionnum_vec
		}
		else {
			errprintf("mvdstudy: facetnum() has %g value(s); expected 1 or %g (one per non-object facet: %s)\n",
			          length(projectionnum_vec), length(design_nonobj_n),
			          invtokens(select(facets, facets :!= objmeasurement)))
			exit(198)
		}
	}
}

void mvgstudy::mvdstudy_main_routine()
{
	real scalar		i, j
	string scalar	name
	real vector 	variances
	real matrix 	result

	projections = asarray_create()
	if (weights == J(0,0,.)) {
		for (i=1;i<=length(varlist);i++) {
			variances = J(length(effects),1,.)
			for (j=1;j<=length(effects);j++) {
				name = "emcp" + strofreal(j)
				variances[j] = asarray(covcomps, name)[i,i]
			}
			if (errortype == 0) relative_errors_effects(variances)
			else if (errortype == 1) absolute_errors_effects(variances)
			result = errorprojections()
			asarray(projections,varlist[i],result)
		}
	}
	else {
		variances = compositevariance()
		if (errortype == 0) relative_errors_effects(variances)
		else if (errortype == 1) absolute_errors_effects(variances)
		result = errorprojections()
		asarray(projections,"composite",result)
	}
}

// v1.5.2 (S35): with a prefix, matrix j (in the order of local vars) is pushed to
// prefix + "j" instead of to a Stata matrix named after the outcome.
void mvgstudy::export_projections(| string scalar prefix)
{
	string scalar	stringlist, colnames
	transmorphic	loc
	real scalar     j

	stringlist = ""
	j = 0
	for (loc=asarray_first(projections); loc!=NULL; loc=asarray_next(projections, loc)) {
		j++
		stringlist = stringlist + " " + asarray_key(projections, loc)
		st_matrix((args() ? prefix + strofreal(j) : asarray_key(projections, loc)),
		          asarray_contents(projections, loc))
	}
	colnames = invtokens((uniqueffects , "Error" , "True" , "Rel."))
	st_local("vars",     stringlist)
	st_local("colnames", colnames)
}

string matrix mvgstudy::sortbylength(string vector M, real scalar descending)
{
	real matrix		idx

	idx = sort((strlen(M)', (1::length(M))), descending ? (-1, 2) : (1, 2))
	return(M[idx[,2]'])
}

// mask>0 -> 0; mask<=0 -> mask+1.  (Was mm_cond() from moremata; v1.4.0 inlines it.)
real vector mvgstudy::flip_select(real vector mask) return((mask:<=0) :* (mask:+1))


// Private Routines
// (1) Covariance component calculation

void mvgstudy::get_facetlevelproducts()
{
	real scalar 		flp, x, i, j

	flproducts = J(length(effects),1,.)
	for(i=1;i<=length(effects);i++) {
		flp = 1
		for(j=1;j<=length(facets);j++) {
			if (!_facet_in_effect(effects[i], facets[j])) {
				x = is_bal ? facetlevels[j] : eff_fl_mat[i,j]
			}
			else x = 1
			flp = flp * x
		}
		flproducts[i] = flp
	}
}

void mvgstudy::get_p()
{
	real scalar 		row, col, n_eff

	// Work directly on this.effects (with "#" and "|" preserved); use the
	// token-set helper _effect_subset() to test α ⊆ β.  The earlier
	// concatenated-stripped form ("p#r" → "pr") collided with standalone
	// facet names (e.g. a facet literally called "pr") and also failed the
	// {p,r} ⊆ {p,t,r} test because "pr" is not a consecutive substring of "ptr".
	n_eff = length(effects)
	P     = J(n_eff, n_eff, 0)
	for (col = 1; col <= n_eff; col++) {
		row = col
		while (row >= 1) {
			P[row, col] = flproducts[col]
			--row
		}
	}
	// Residual (last effect) contains every facet, so every row is trivially
	// a subset of it; skipping col = n_eff leaves its column as all-ones,
	// which matches the closed-form EMS coefficient for the residual.
	for (row = 1; row <= n_eff; row++) {
		for (col = 1; col <= n_eff - 1; col++) {
			if (!_effect_subset(effects[row], effects[col])) P[row, col] = 0
		}
	}
}

void mvgstudy::get_mscplist()
{
	real scalar		i
	real matrix 	temp

	mscplist = asarray_create()
	for(i=1;i<=length(effects);i++) {
		temp = asarray(sscplist, strofreal(i)):/df[i]
		asarray(mscplist, strofreal(i), temp)
	}
}

void mvgstudy::get_compsstacked()
{
	real scalar 	i, ncols

	ncols = cols(asarray(mscplist,"1"))
	compsstacked = J(0,ncols,.)
	for(i=1;i<=length(effects);i++) {
		compsstacked = compsstacked \ asarray(mscplist, strofreal(i))
	}
}

// v1.5.2 (S2): an effect with df <= 0 (possible on the rank-deficient
// fallback path, where df comes from observed cell counts, and for a facet
// with one level) has no mean-square matrix.  Its MS enters the solution as
// zero so it cannot contaminate other effects, and every component whose EMS
// equation involves it (P[i,j] != 0: effect i is a subset of effect j) is set
// to missing, with a note naming the effects.
void mvgstudy::emcpmatrixprocedure()
{
	string scalar	name
	real scalar 	skip, i, j, k
	real matrix 	rangemat, starting, ending, inv_p, temp, res
	real rowvector	noest, dropped

	covcomps = asarray_create()
	skip     = cols(compsstacked)
	k        = cols(compsstacked)
	rangemat = range(0, rows(compsstacked), skip)
	starting = rangemat[1..(rows(rangemat)-1)]:+1
	ending   = rangemat[2..rows(rangemat)]
	inv_p    = luinv(P)
	noest    = J(1, cols(P), 0)
	for (j = 1; j <= cols(P); j++) noest[j] = (missing(df[j]) | df[j] <= 0)
	dropped  = J(1, cols(P), 0)
	for(i=1;i<=cols(P);i++){
		res = J(cols(compsstacked),cols(compsstacked),0)
		for(j=1;j<=cols(P);j++) {
			if (noest[j]) {
				if (P[i,j] != 0) dropped[i] = 1
				continue
			}
			temp = compsstacked[starting[j]..ending[j], 1..cols(compsstacked)]
			res  = res + (temp * inv_p[i,j])
		}
		if (dropped[i]) res = J(k, k, .)
		name = "emcp" + strofreal(i)
		asarray(covcomps, name, res)
	}
	if (sum(noest) > 0 & !quiet_) {
		printf("{text}Note: effect(s) %s have df <= 0 and are not estimable;{smcl}\n",
		       invtokens(select(effects, noest)))
		printf("{text}      components set to missing: %s{smcl}\n",
		       invtokens(select(effects, dropped)))
	}
}


// (2) Direct SSCP Engine

void mvgstudy::init_inputs_direct(real matrix Y,
                                   real matrix Z,
                                   string vector effects_in,
                                   string vector facets_in,
                                   string vector varlist_in,
                                   real vector   facetlevels_in)
{
	real matrix     Z_norm
	real scalar     jj_n, kk_n
	real colvector  uniq_n, sel
	real scalar     warn_exp, warn_obs, warn_pct, warn_small_n
	real vector     fl

	Y_data = Y
	Z_data = Z
	this.effects = effects_in
	this.facets  = facets_in
	this.varlist = varlist_in
	// Listwise exclusion of rows with a missing outcome.  The ado excludes
	// them (markout) before facet levels are counted, so this is a guard for
	// direct Mata callers (v1.5.2, S4).
	filter_missing_values()

	// Normalize each facet column to sequential 1-indexed ranks so the
	// packed-integer row formula works even when variable values have gaps.
	// Facet-level counts are taken from the data as passed (v1.5.2, S24):
	// facetlevels_in is superseded, so bootstrap and jackknife replicates
	// (relabelled children, deleted units) are counted from their own rows.
	Z_norm = Z_data
	fl     = J(cols(Z_data), 1, .)
	for (jj_n=1; jj_n<=cols(Z_data); jj_n++) {
		uniq_n = uniqrows(Z_data[.,jj_n])
		for (kk_n=1; kk_n<=rows(uniq_n); kk_n++) {
			sel = selectindex(Z_data[.,jj_n] :== uniq_n[kk_n])
			Z_norm[sel, jj_n] = J(rows(sel), 1, kk_n)
		}
		fl[jj_n] = rows(uniq_n)
	}
	if (rows(facetlevels_in) == 1 & cols(facetlevels_in) > 1) fl = fl'
	// Nested facets: codes restart within each parent combination, and the
	// level count is the maximum per parent (v1.5.2, S3), so results do not
	// depend on whether child IDs are unique within parents or globally.
	_renumber_nested(Z_norm, fl, effects_in, facets_in)
	Z_data            = Z_norm
	this.facetlevels  = fl
	cmcache           = asarray_create()
	szcache           = asarray_create()

	cp_solved = 0
	pw_done   = 0
	err_rc    = 0
	err_msg   = ""
	{
		real matrix _O
		_O     = (Y_data :< .)
		n_pair = _O' * _O
		df_outcome = J(0, 0, .)
		if (missing_rule == "pairwise" & missing(Y_data) > 0) {
			// v1.6.0: outcomes observed on different rows (SPEC_16 §3.2)
			is_bal = is_balanced()
			if (is_bal) get_df_balanced()
			else {
				get_df_unbalanced()
				get_eff_facetlevels()
			}
			estimate_pairwise()
			init_inputs(asarray_create(), effects_in, facets_in, varlist_in, fl, df)
			return
		}
		if (missing_rule == "pairwise" & cols(Y_data) > 1 & !quiet_) {
			printf("{text}Note: all outcomes are observed on the same rows; pairwise equals listwise.{smcl}\n")
		}
	}
	is_bal = is_balanced()

	if (is_bal) {
		get_df_balanced()
		get_sscp_all()
		method_     = "anova"
		pair_method = J(cols(Y_data), cols(Y_data), 0)
	}
	else {
		warn_exp = 1
		for (jj_n=1; jj_n<=length(fl); jj_n++) warn_exp = warn_exp * fl[jj_n]
		warn_obs = rows(asarray(szcache, invtokens(facets_in, "#")))
		warn_pct = round(100 * (warn_exp - warn_obs) / warn_exp)
		if (!quiet_) {
			printf("{text}Note: unbalanced design detected ({res}%g{text} of {res}%g{text} fully-crossed cells empty, %g%%);{smcl}\n",
			       warn_exp - warn_obs, warn_exp, warn_pct)
			printf("{text}      using analogous TP terms (Henderson Method 1; Brennan, 2001, Sec. 11.1.2).{smcl}\n")
		}
		get_df_unbalanced()
		cp_solved = 0
		get_tp_all()
		get_tp_coefficients()
		solve_cp_system()
		get_eff_facetlevels()
		if (!cp_solved) {
			// Rank-deficient fallback: revert to harmonic-mean approximation
			get_sscp_all()
		}
		method_     = (cp_solved ? "TP" : "harmonic")
		pair_method = J(cols(Y_data), cols(Y_data), cp_solved ? 1 : 4)
	}
	if (missing_rule == "pairwise") df_outcome = J(1, cols(Y_data), df)

	init_inputs(sscplist, effects_in, facets_in, varlist_in, fl, df)
}

// v1.5.2 (S3): renumber nested facets within their parents.
// A facet f is nested when it appears left of the first "|" of some term;
// its parents are every facet right of that "|" (union over such terms;
// i|h|p gives parents h and p).  f is renumbered only when every term that
// contains f also contains all of its parents -- then a cell is always
// identified jointly with the parents, and renumbering 1..n within each
// parent combination is a bijection on cells.  Its level count fl[f] becomes
// the maximum number of children per parent combination.  Parent values are
// read from the globally normalized matrix before any column is rewritten,
// so the order in which facets are processed does not matter.
// Zn and fl are modified in place.
void mvgstudy::_renumber_nested(real matrix Zn, real vector fl,
                                string vector effs, string vector facs)
{
	real matrix      Zg
	real scalar      f, e, ok, r, n, rk, maxr, newgrp
	real rowvector   pc
	real colvector   ord, newcol
	string rowvector par

	Zg = Zn
	n  = rows(Zg)
	if (n == 0) return
	for (f = 1; f <= length(facs); f++) {
		par = _nesting_parents(facs[f], effs)
		if (length(par) == 0) continue
		ok = 1
		for (e = 1; e <= length(effs); e++) {
			if (!_facet_in_effect(effs[e], facs[f])) continue
			for (r = 1; r <= length(par); r++) {
				if (!_facet_in_effect(effs[e], par[r])) ok = 0
			}
		}
		if (!ok) continue
		pc = J(1, length(par), 0)
		for (r = 1; r <= length(par); r++) {
			for (e = 1; e <= length(facs); e++) {
				if (facs[e] == par[r]) pc[r] = e
			}
		}
		if (min(pc) == 0) continue
		ord    = order(Zg[., (pc, f)], (1..(length(pc) + 1)))
		newcol = J(n, 1, .)
		rk     = 0
		maxr   = 0
		for (r = 1; r <= n; r++) {
			if (r == 1) {
				newgrp = 1
			}
			else {
				newgrp = (rowsum(Zg[ord[r], pc] :!= Zg[ord[r-1], pc]) > 0)
			}
			if (newgrp) {
				rk = 1
			}
			else if (Zg[ord[r], f] != Zg[ord[r-1], f]) {
				rk++
			}
			newcol[ord[r]] = rk
			if (rk > maxr) maxr = rk
		}
		Zn[., f] = newcol
		fl[f]    = maxr
	}
}

// Populate this.df.
// Crossed effect "f1#f2":         df = product of (n_f - 1)
// Nested effect "f1|f2|f3|...":   df = product(n_nesting) * product(n_nested - 1)
//   where nesting = all levels after the first |
void mvgstudy::get_df_balanced()
{
	string rowvector	active_facets, nested_facs, nesting_facs, toks
	real scalar			i, j, fi, d, k

	df = J(length(effects), 1, .)
	for (i=1; i<=length(effects); i++) {
		if (strpos(effects[i], "|") > 0) {
			toks         = tokens(effects[i], "|")
			nested_facs  = tokens(subinstr(toks[1], "#", " "))
			// Collect every nesting level: toks[3], toks[5], ... (handles R|T|P, S|R|T|P, etc.)
			nesting_facs = J(1, 0, "")
			for (k=3; k<=length(toks); k=k+2) {
				nesting_facs = (nesting_facs, tokens(subinstr(toks[k], "#", " ")))
			}
			d = 1
			for (j=1; j<=length(nesting_facs); j++) {
				for (fi=1; fi<=length(facets); fi++) {
					if (facets[fi] == nesting_facs[j]) {
						d = d * facetlevels[fi]
						break
					}
				}
			}
			for (j=1; j<=length(nested_facs); j++) {
				for (fi=1; fi<=length(facets); fi++) {
					if (facets[fi] == nested_facs[j]) {
						d = d * (facetlevels[fi] - 1)
						break
					}
				}
			}
		}
		else {
			active_facets = tokens(subinstr(effects[i], "#", " "))
			d = 1
			for (j=1; j<=length(active_facets); j++) {
				for (fi=1; fi<=length(facets); fi++) {
					if (facets[fi] == active_facets[j]) {
						d = d * (facetlevels[fi] - 1)
						break
					}
				}
			}
		}
		df[i] = d
	}
}

// Unbalanced df using observed cell counts.
// Crossed effect "A#B...":  Möbius formula on observed cell counts.
// Nested effect "A#B|C...": Möbius over nested facets conditioned on nesting facets.
//   For |nested_facs|=1 reduces to n_all - n_nesting (the prior two-term formula).
void mvgstudy::get_df_unbalanced()
{
	string rowvector	toks, nested_facs, nesting_facs, active_facets, beta_facets, beta_d
	string scalar		beta_str, all_str, nesting_str, key_d
	real scalar			i, b, j, nbeta, nfacets_alpha, sign, df_val, k
	real scalar			b_d, j_d, nbeta_d, sign_d, df_val_d

	df = J(length(effects), 1, .)

	for (i=1; i<=length(effects); i++) {
		if (strpos(effects[i], "|") > 0) {
			// Nested: Möbius over nested_facs conditioned on nesting_facs
			// df = Σ_{S⊆nested_facs} (-1)^{|nested_facs|-|S|} × n_cells(S∪nesting_facs)
			// Reduces to n_all - n_nesting when |nested_facs|=1 (unchanged for D2,D6,D8)
			toks         = tokens(effects[i], "|")
			nested_facs  = tokens(subinstr(toks[1], "#", " "))
			nesting_facs = J(1, 0, "")
			for (k=3; k<=length(toks); k=k+2) {
				nesting_facs = (nesting_facs, tokens(subinstr(toks[k], "#", " ")))
			}
			df_val_d = 0
			for (b_d=0; b_d<2^length(nested_facs); b_d++) {
				beta_d  = J(1, 0, "")
				nbeta_d = 0
				for (j_d=1; j_d<=length(nested_facs); j_d++) {
					if (mod(floor(b_d / (2^(j_d-1))), 2) == 1) {
						beta_d  = (beta_d, nested_facs[j_d])
						nbeta_d++
					}
				}
				sign_d = (-1)^(length(nested_facs) - nbeta_d)
				key_d  = _canonical_key((beta_d, nesting_facs))
				_cache_cellmeans(key_d)
				if (key_d == "") {
					df_val_d = df_val_d + sign_d * 1
				}
				else {
					df_val_d = df_val_d + sign_d * rows(asarray(cmcache, key_d))
				}
			}
			df[i] = df_val_d
		}
		else {
			// Crossed: Möbius on observed cell counts
			active_facets = tokens(subinstr(effects[i], "#", " "))
			nfacets_alpha = length(active_facets)
			df_val = 0
			for (b=0; b<2^nfacets_alpha; b++) {
				beta_facets = J(1, 0, "")
				nbeta = 0
				for (j=1; j<=nfacets_alpha; j++) {
					if (mod(floor(b / (2^(j-1))), 2) == 1) {
						beta_facets = (beta_facets, active_facets[j])
						nbeta++
					}
				}
				sign = (-1)^(nfacets_alpha - nbeta)
				if (nbeta == 0) {
					df_val = df_val + sign * 1
				}
				else {
					beta_str = _canonical_key(beta_facets)
					_cache_cellmeans(beta_str)
					df_val = df_val + sign * rows(asarray(cmcache, beta_str))
				}
			}
			df[i] = df_val
		}
	}
}

// Populate this.sscplist.
// Balanced: compute n-1 effects directly, residual by subtraction (numerically stable).
// Unbalanced: compute all effects directly (subtraction unstable with unequal cells).
void mvgstudy::get_sscp_all()
{
	real scalar		i, k
	real matrix		Yc, sscp_total, sscp_sum

	sscplist = asarray_create()
	k = cols(Y_data)

	if (is_bal) {
		for (i=1; i<=length(effects)-1; i++) {
			asarray(sscplist, strofreal(i), get_sscp_for_effect(effects[i]))
		}
		Yc = Y_data :- mean(Y_data)
		sscp_total = Yc' * Yc
		sscp_sum = J(k, k, 0)
		for (i=1; i<=length(effects)-1; i++) {
			sscp_sum = sscp_sum + asarray(sscplist, strofreal(i))
		}
		asarray(sscplist, strofreal(length(effects)), sscp_total - sscp_sum)
	}
	else {
		// Unbalanced: compute every effect directly including the last
		for (i=1; i<=length(effects); i++) {
			asarray(sscplist, strofreal(i), get_sscp_for_effect(effects[i]))
		}
	}
}

// Dispatch: nested effects use within-group formula; crossed use Möbius.
real matrix mvgstudy::get_sscp_for_effect(string scalar effect)
{
	string rowvector	alpha_active, beta_facets
	real scalar			nfacets_alpha, ncells_alpha, n_outside, k_out
	real scalar			b, nsubs, j, jj, nbeta, sign, fi, beta_row, mult
	real matrix			entry_alpha, entry_beta, cell_idx_alpha
	real matrix			means_beta, adj, grand
	real rowvector		beta_in_alpha_cols, beta_level_counts, beta_vals
	string scalar		beta_str
	transmorphic		idx_map

	if (strpos(effect, "|") > 0) return(get_sscp_nested(effect))

	alpha_active  = tokens(subinstr(effect, "#", " "))
	nfacets_alpha = length(alpha_active)
	k_out         = cols(Y_data)

	_cache_cellmeans(effect)
	entry_alpha    = asarray(cmcache, effect)
	cell_idx_alpha = entry_alpha[., 1..nfacets_alpha]
	ncells_alpha   = rows(entry_alpha)

	adj   = J(ncells_alpha, k_out, 0)
	nsubs = 2^nfacets_alpha

	for (b=0; b<nsubs; b++) {
		// Build beta = subset of alpha_active indicated by bitmask b
		beta_facets = J(1, 0, "")
		nbeta = 0
		for (j=1; j<=nfacets_alpha; j++) {
			if (mod(floor(b / (2^(j-1))), 2) == 1) {
				beta_facets = (beta_facets, alpha_active[j])
				nbeta++
			}
		}
		sign = (-1)^(nfacets_alpha - nbeta)

		if (nbeta == 0) {
			// Grand mean: same correction for every alpha-cell
			_cache_cellmeans("")
			grand = asarray(cmcache, "")  // 1 × k
			for (j=1; j<=ncells_alpha; j++) {
				adj[j,.] = adj[j,.] + sign * grand[1,.]
			}
		}
		else {
			beta_str = invtokens(beta_facets, "#")
			_cache_cellmeans(beta_str)
			entry_beta  = asarray(cmcache, beta_str)
			means_beta  = entry_beta[., nbeta+1..cols(entry_beta)]

			// Column of cell_idx_alpha that corresponds to each beta facet
			beta_in_alpha_cols = J(1, nbeta, .)
			for (jj=1; jj<=nbeta; jj++) {
				for (j=1; j<=nfacets_alpha; j++) {
					if (beta_facets[jj] == alpha_active[j]) {
						beta_in_alpha_cols[jj] = j
						break
					}
				}
			}

			// Level counts for beta facets (for cellrow formula)
			beta_level_counts = J(1, nbeta, .)
			for (jj=1; jj<=nbeta; jj++) {
				for (fi=1; fi<=length(facets); fi++) {
					if (beta_facets[jj] == facets[fi]) {
						beta_level_counts[jj] = facetlevels[fi]
						break
					}
				}
			}

			// For unbalanced designs, build a packed-key → row lookup so that
			// missing cells don't cause out-of-range subscripts.
			if (!is_bal) {
				idx_map = _build_idx_map(entry_beta[., 1..nbeta], beta_level_counts)
			}

			// Accumulate Möbius term for each alpha-cell
			for (j=1; j<=ncells_alpha; j++) {
				beta_vals = cell_idx_alpha[j, beta_in_alpha_cols]
				beta_row = 1
				mult = 1
				for (jj=nbeta; jj>=1; jj--) {
					beta_row = beta_row + (beta_vals[jj]-1) * mult
					mult     = mult * beta_level_counts[jj]
				}
				if (!is_bal) beta_row = asarray(idx_map, beta_row)
				adj[j,.] = adj[j,.] + sign * means_beta[beta_row,.]
			}
		}
	}

	if (is_bal) {
		n_outside = rows(Y_data) / ncells_alpha
		return(n_outside * (adj' * adj))
	}
	else {
		// Unbalanced: weight each cell's outer product by its own cell size
		real matrix		sscp_u
		real colvector	sz_u
		real scalar		ju
		sscp_u = J(k_out, k_out, 0)
		sz_u   = asarray(szcache, effect)
		for (ju=1; ju<=ncells_alpha; ju++) {
			sscp_u = sscp_u + sz_u[ju] * adj[ju,.]' * adj[ju,.]
		}
		return(sscp_u)
	}
}

// Compute and cache cell means (and cell indices) for one effect level.
// Cache entry format: (cell_idx_cols | means_cols).
// For the grand mean (""), cache entry is just means (1 × k).
// szcache[effect] stores the ncells × 1 vector of cell observation counts.
void mvgstudy::_cache_cellmeans(string scalar effect)
{
	string rowvector	active_facets
	real rowvector		facet_cols
	real matrix			Z_sub, sorted_Z, sorted_Y, cell_idx, means
	real colvector		ord, sizes
	real scalar			i, j, g, start_row, r_row, ncells

	if (asarray_contains(cmcache, effect)) return

	if (effect == "") {
		asarray(cmcache, "", mean(Y_data))
		asarray(szcache, "", rows(Y_data))
		return
	}

	active_facets = tokens(subinstr(effect, "#", " "))
	facet_cols    = J(1, length(active_facets), .)
	for (i=1; i<=length(active_facets); i++) {
		for (j=1; j<=length(facets); j++) {
			if (active_facets[i] == facets[j]) {
				facet_cols[i] = j
				break
			}
		}
	}

	Z_sub    = Z_data[., facet_cols]
	ord      = order(Z_sub, (1..cols(Z_sub)))
	sorted_Z = Z_sub[ord, .]
	sorted_Y = Y_data[ord, .]

	// Count unique cells
	ncells = 1
	for (r_row=2; r_row<=rows(sorted_Z); r_row++) {
		if (rowsum(sorted_Z[r_row,.] :!= sorted_Z[r_row-1,.]) > 0) ncells++
	}

	cell_idx  = J(ncells, cols(Z_sub), .)
	means     = J(ncells, cols(Y_data), .)
	sizes     = J(ncells, 1, .)
	g         = 1
	start_row = 1
	for (r_row=2; r_row<=rows(sorted_Z); r_row++) {
		if (rowsum(sorted_Z[r_row,.] :!= sorted_Z[r_row-1,.]) > 0) {
			cell_idx[g,.] = sorted_Z[start_row,.]
			means[g,.]    = mean(sorted_Y[start_row..r_row-1,.])
			sizes[g]      = r_row - start_row
			g++
			start_row = r_row
		}
	}
	cell_idx[g,.] = sorted_Z[start_row,.]
	means[g,.]    = mean(sorted_Y[start_row..rows(sorted_Y),.])
	sizes[g]      = rows(sorted_Y) - start_row + 1

	asarray(cmcache, effect, (cell_idx, means))
	asarray(szcache, effect, sizes)
}

// Build packed-integer → actual-row lookup for a sparse cell-means matrix.
// cell_idx: ncells × nfacs matrix of integer cell indices (already 1-indexed).
// level_counts: 1 × nfacs vector of facet level counts (for the key formula).
// Returns an asarray: packed_key → row_in_cell_idx.
transmorphic mvgstudy::_build_idx_map(real matrix cell_idx,
                                       real rowvector level_counts)
{
	transmorphic	idx_map
	real scalar		r, key, mult, jj

	idx_map = asarray_create("real")
	for (r=1; r<=rows(cell_idx); r++) {
		key  = 1
		mult = 1
		for (jj=cols(cell_idx); jj>=1; jj--) {
			key  = key  + (cell_idx[r,jj] - 1) * mult
			mult = mult * level_counts[jj]
		}
		asarray(idx_map, key, r)
	}
	return(idx_map)
}

// Return canonical (facets-order) "#"-joined key for a set of facet names.
string scalar mvgstudy::_canonical_key(string rowvector fac_names)
{
	string rowvector	ordered
	real scalar			fi, j

	ordered = J(1, 0, "")
	for (fi=1; fi<=length(facets); fi++) {
		for (j=1; j<=length(fac_names); j++) {
			if (facets[fi] == fac_names[j]) {
				ordered = (ordered, facets[fi])
				break
			}
		}
	}
	return(invtokens(ordered, "#"))
}

// Return 1 if all fully-saturated cells have equal size and no cells are missing.
real scalar mvgstudy::is_balanced()
{
	string scalar	all_key
	real colvector	sizes
	real scalar		fi, expected

	all_key = invtokens(facets, "#")
	_cache_cellmeans(all_key)
	sizes = asarray(szcache, all_key)
	expected = 1
	for (fi=1; fi<=length(facetlevels); fi++) expected = expected * facetlevels[fi]
	return(min(sizes) == max(sizes) & rows(sizes) == expected)
}

// Within-group SSCP for a nested effect "A|B", "A|B|C", "A|B|C|D", etc.
// adj[i] = mean_{all facets at cell i} - mean_{all nesting facets at cell i}
// SSCP = n_outside * adj' * adj
real matrix mvgstudy::get_sscp_nested(string scalar effect)
{
	string rowvector	toks, nested_facs, nesting_facs, all_in_eff, all_eff_facs
	string scalar		all_effect, nesting_effect
	real scalar			k_out, i, j, fi, jj, k, nesting_row, mult, n_all_cells, n_outside
	real matrix			entry_all, entry_nesting, cell_idx_all, means_all, means_nesting, adj
	real rowvector		nesting_in_all_pos, nesting_level_counts
	transmorphic		nest_idx_map
	// Möbius loop variables (used when length(nested_facs) > 1)
	real scalar			b_s, j_s, nbeta_s, sign_s, nkey_s, key_row_s, mult_s, cnt_s
	string rowvector	beta_s, combined_s
	string scalar		key_s
	real matrix			entry_s, means_s
	real rowvector		key_in_all_cols_s, key_level_counts_s
	transmorphic		idx_map_s

	toks         = tokens(effect, "|")
	nested_facs  = tokens(subinstr(toks[1], "#", " "))
	// Collect every nesting level: toks[3], toks[5], ... (handles R|T|P, S|R|T|P, etc.)
	nesting_facs = J(1, 0, "")
	for (k=3; k<=length(toks); k=k+2) {
		nesting_facs = (nesting_facs, tokens(subinstr(toks[k], "#", " ")))
	}
	k_out        = cols(Y_data)

	// Build combined effect key in canonical (this.facets) order
	all_in_eff   = (nested_facs, nesting_facs)
	all_eff_facs = J(1, 0, "")
	for (fi=1; fi<=length(facets); fi++) {
		for (j=1; j<=length(all_in_eff); j++) {
			if (facets[fi] == all_in_eff[j]) {
				all_eff_facs = (all_eff_facs, facets[fi])
				break
			}
		}
	}
	all_effect     = invtokens(all_eff_facs, "#")
	nesting_effect = invtokens(nesting_facs, "#")

	_cache_cellmeans(all_effect)
	_cache_cellmeans(nesting_effect)

	entry_all     = asarray(cmcache, all_effect)
	entry_nesting = asarray(cmcache, nesting_effect)
	n_all_cells   = rows(entry_all)
	cell_idx_all  = entry_all[., 1..length(all_eff_facs)]
	means_all     = entry_all[., length(all_eff_facs)+1..cols(entry_all)]
	means_nesting = entry_nesting[., length(nesting_facs)+1..cols(entry_nesting)]

	if (length(nested_facs) == 1) {
		// Simple nesting (|nested_facs|=1): existing single-subtraction path (unchanged)
		// Column positions in cell_idx_all for each nesting facet (for row-lookup)
		nesting_in_all_pos   = J(1, length(nesting_facs), .)
		nesting_level_counts = J(1, length(nesting_facs), .)
		for (jj=1; jj<=length(nesting_facs); jj++) {
			for (i=1; i<=length(all_eff_facs); i++) {
				if (nesting_facs[jj] == all_eff_facs[i]) {
					nesting_in_all_pos[jj] = i
					break
				}
			}
			for (fi=1; fi<=length(facets); fi++) {
				if (facets[fi] == nesting_facs[jj]) {
					nesting_level_counts[jj] = facetlevels[fi]
					break
				}
			}
		}

		// For unbalanced designs build a lookup from packed-key → row in means_nesting
		if (!is_bal) {
			nest_idx_map = _build_idx_map(
				entry_nesting[., 1..length(nesting_facs)], nesting_level_counts)
		}

		// Compute deviations from nesting-group mean
		adj = J(n_all_cells, k_out, 0)
		for (i=1; i<=n_all_cells; i++) {
			nesting_row = 1
			mult = 1
			for (jj=length(nesting_facs); jj>=1; jj--) {
				nesting_row = nesting_row + (cell_idx_all[i, nesting_in_all_pos[jj]] - 1) * mult
				mult        = mult * nesting_level_counts[jj]
			}
			if (!is_bal) nesting_row = asarray(nest_idx_map, nesting_row)
			adj[i,.] = means_all[i,.] - means_nesting[nesting_row,.]
		}
	}
	else {
		// Crossed-nested (|nested_facs|>1): Möbius inclusion-exclusion over nested_facs
		// adj[abc] = Σ_{S⊆nested_facs} (-1)^{|nested_facs|-|S|} × mean_{S∪nesting_facs}[abc]
		// Fixes the inflated single-subtraction that causes sign flips under unbalance (D4,D5,D7)
		adj = J(n_all_cells, k_out, 0)
		for (b_s=0; b_s<2^length(nested_facs); b_s++) {
			// Enumerate subset beta_s of nested_facs via bitmask b_s
			beta_s  = J(1, 0, "")
			nbeta_s = 0
			for (j_s=1; j_s<=length(nested_facs); j_s++) {
				if (mod(floor(b_s / (2^(j_s-1))), 2) == 1) {
					beta_s  = (beta_s, nested_facs[j_s])
					nbeta_s++
				}
			}
			sign_s = (-1)^(length(nested_facs) - nbeta_s)

			// Combined effect: (beta_s ∪ nesting_facs) in canonical order
			combined_s = (beta_s, nesting_facs)
			key_s      = _canonical_key(combined_s)
			_cache_cellmeans(key_s)
			entry_s = asarray(cmcache, key_s)
			nkey_s  = nbeta_s + length(nesting_facs)
			means_s = entry_s[., nkey_s+1..cols(entry_s)]

			// Column positions in cell_idx_all and level counts, in canonical key order
			key_in_all_cols_s  = J(1, nkey_s, .)
			key_level_counts_s = J(1, nkey_s, .)
			cnt_s = 0
			for (fi=1; fi<=length(all_eff_facs); fi++) {
				for (j=1; j<=length(combined_s); j++) {
					if (all_eff_facs[fi] == combined_s[j]) {
						cnt_s++
						key_in_all_cols_s[cnt_s] = fi
						for (jj=1; jj<=length(facets); jj++) {
							if (facets[jj] == all_eff_facs[fi]) {
								key_level_counts_s[cnt_s] = facetlevels[jj]
								break
							}
						}
						break
					}
				}
			}

			// For unbalanced designs build packed-key → row lookup
			if (!is_bal) {
				idx_map_s = _build_idx_map(entry_s[., 1..nkey_s], key_level_counts_s)
			}

			// Accumulate Möbius term for each all-cell
			for (i=1; i<=n_all_cells; i++) {
				key_row_s = 1
				mult_s    = 1
				for (jj=nkey_s; jj>=1; jj--) {
					key_row_s = key_row_s + (cell_idx_all[i, key_in_all_cols_s[jj]] - 1) * mult_s
					mult_s    = mult_s * key_level_counts_s[jj]
				}
				if (!is_bal) key_row_s = asarray(idx_map_s, key_row_s)
				adj[i,.] = adj[i,.] + sign_s * means_s[key_row_s,.]
			}
		}
	}

	if (is_bal) {
		n_outside = rows(Y_data) / n_all_cells
		return(n_outside * (adj' * adj))
	}
	else {
		real matrix	sscp_n
		real colvector	sz_n
		real scalar		in_n
		sscp_n = J(k_out, k_out, 0)
		sz_n   = asarray(szcache, all_effect)
		for (in_n=1; in_n<=n_all_cells; in_n++) {
			sscp_n = sscp_n + sz_n[in_n] * adj[in_n,.]' * adj[in_n,.]
		}
		return(sscp_n)
	}
}


// Compute effective facet-level counts (harmonic mean of distinct absent-facet
// values per alpha-cell) for each (effect, facet) pair.  Stored in eff_fl_mat
// (n_effects × n_facets); entries for facets present in the effect are set to 1.
void mvgstudy::get_eff_facetlevels()
{
	real scalar		i, j, fi, n_obs, na, ncells_alpha, r, n_dist
	real scalar		hm_sum, alpha_changed, fac_changed
	string rowvector	alpha_facs
	string scalar		key
	real matrix		entry, Z_sorted
	real rowvector	sort_cols, curr_alpha, alpha_col_idx
	real colvector	ord

	eff_fl_mat = J(length(effects), length(facets), 1)
	n_obs = rows(Z_data)

	for (i=1; i<=length(effects); i++) {
		alpha_facs = tokens(subinstr(subinstr(effects[i], "|", " "), "#", " "))
		key = _canonical_key(alpha_facs)
		_cache_cellmeans(key)
		entry = asarray(cmcache, key)
		ncells_alpha = rows(entry)
		na = length(alpha_facs)

		// Column indices in Z_data for each alpha facet (in canonical order)
		alpha_col_idx = J(1, na, .)
		for (fi=1; fi<=na; fi++) {
			for (j=1; j<=length(facets); j++) {
				if (alpha_facs[fi] == facets[j]) {
					alpha_col_idx[fi] = j
					break
				}
			}
		}

		for (j=1; j<=length(facets); j++) {
			if (_facet_in_effect(effects[i], facets[j])) continue  // facet present in effect

			// Sort Z_data by (alpha_cols, absent_fac_col j)
			sort_cols = (alpha_col_idx, j)
			ord      = order(Z_data[., sort_cols], (1..length(sort_cols)))
			Z_sorted = Z_data[ord, sort_cols]

			// Scan: count distinct absent-facet values per alpha-cell
			hm_sum    = 0
			n_dist    = 1
			curr_alpha = Z_sorted[1, 1..na]

			for (r=2; r<=n_obs; r++) {
				alpha_changed = (rowsum(Z_sorted[r, 1..na] :!= curr_alpha) > 0)
				if (alpha_changed) {
					hm_sum     = hm_sum + 1/n_dist
					n_dist     = 1
					curr_alpha = Z_sorted[r, 1..na]
				}
				else {
					fac_changed = (Z_sorted[r, na+1] != Z_sorted[r-1, na+1])
					if (fac_changed) n_dist++
				}
			}
			hm_sum = hm_sum + 1/n_dist  // last alpha-cell

			eff_fl_mat[i, j] = ncells_alpha / hm_sum
		}
	}
}

// (3) Reliability Projections

real matrix mvgstudy::compositevariance()
{
	real matrix 	M
	real scalar 	i
	string scalar 	name
	real vector 	compositevariances

	compositevariances = J(length(effects),1,.)
	for (i=1;i<=length(effects);i++) {
		name = "emcp" + strofreal(i)
		M = asarray(covcomps, name)
		compositevariances[i] = weights'*M*weights
	}
	return(compositevariances)
}

void mvgstudy::absolute_errors_effects(real vector variances)
{
	real matrix 	s1, s2
	string matrix 	erroreffects
	real scalar     fi, ri, found_in_proj
	string rowvector canonical_facets, efftoks

	s1 = effects':== objmeasurement
	s2 = flip_select(s1)
	objmeasurevariance = select(variances,s1)
	erroreffects       = select(effects',s2)
	errorvariances     = select(variances,s2)
	// All non-object effects absorbed (e.g., every non-object facet was fixed
	// via mvdstudy fix() option).  No error sources remain.
	if (rows(erroreffects) == 0) {
		projectionmat = J(0, 1, "")
		uniqueffects  = J(1, 0, "")
		return
	}
	// v1.5.2 (S12): drop the object facet as a whole token (a substring
	// replacement corrupted facet names containing it, e.g. "pr" for object p).
	projectionmat = J(rows(erroreffects), 1, "")
	for (ri = 1; ri <= rows(erroreffects); ri++) {
		efftoks = tokens(subinstr(subinstr(erroreffects[ri], "|", " "), "#", " "))
		projectionmat[ri] = invtokens(select(efftoks, efftoks :!= objmeasurement))
	}

	// Build canonical uniqueffects: non-object facets that appear in projectionmat,
	// in the canonical order established by c.facets (alphabetical from uniqrows).
	canonical_facets = J(1, 0, "")
	for (fi=1; fi<=length(facets); fi++) {
		if (facets[fi] == objmeasurement) continue
		found_in_proj = 0
		for (ri=1; ri<=rows(projectionmat); ri++) {
			// projectionmat[ri] is space-delimited facet names; compare tokens
			// (avoids strpos false-positives when one facet name is a substring of another)
			if (sum(tokens(projectionmat[ri]) :== facets[fi]) > 0) {
				found_in_proj = 1
				break
			}
		}
		if (found_in_proj) canonical_facets = (canonical_facets, facets[fi])
	}
	uniqueffects = canonical_facets
}

void mvgstudy::relative_errors_effects(real vector variances)
{
	real matrix 	s1, s2
	real colvector  s3
	string matrix 	erroreffects
	real scalar     fi, ri, found_in_proj, ei
	string rowvector canonical_facets, efftoks

	s1 = effects':==objmeasurement
	s2 = flip_select(s1)
	objmeasurevariance = select(variances,s1)
	erroreffects       = select(effects',s2)
	errorvariances     = select(variances,s2)
	// Token-based membership: keep only error effects that actually contain
	// the object of measurement as a facet.  Avoids substring-prefix false
	// positives (e.g. objmeasurement "p" wrongly matching effect "pr#i").
	s3 = J(rows(erroreffects), 1, 0)
	for (ei = 1; ei <= rows(erroreffects); ei++) {
		s3[ei] = _facet_in_effect(erroreffects[ei], objmeasurement)
	}
	erroreffects       = select(erroreffects,s3)
	errorvariances     = select(errorvariances,s3)
	// All non-object effects absorbed (e.g., every non-object facet was fixed
	// via mvdstudy fix() option, or no error effect contained the object).
	if (rows(erroreffects) == 0) {
		projectionmat = J(0, 1, "")
		uniqueffects  = J(1, 0, "")
		return
	}
	// v1.5.2 (S12): drop the object facet as a whole token (a substring
	// replacement corrupted facet names containing it, e.g. "pr" for object p).
	projectionmat = J(rows(erroreffects), 1, "")
	for (ri = 1; ri <= rows(erroreffects); ri++) {
		efftoks = tokens(subinstr(subinstr(erroreffects[ri], "|", " "), "#", " "))
		projectionmat[ri] = invtokens(select(efftoks, efftoks :!= objmeasurement))
	}

	// Build canonical uniqueffects: non-object facets that appear in projectionmat,
	// in the canonical order established by c.facets (alphabetical from uniqrows).
	canonical_facets = J(1, 0, "")
	for (fi=1; fi<=length(facets); fi++) {
		if (facets[fi] == objmeasurement) continue
		found_in_proj = 0
		for (ri=1; ri<=rows(projectionmat); ri++) {
			// projectionmat[ri] is space-delimited facet names; compare tokens
			// (avoids strpos false-positives when one facet name is a substring of another)
			if (sum(tokens(projectionmat[ri]) :== facets[fi]) > 0) {
				found_in_proj = 1
				break
			}
		}
		if (found_in_proj) canonical_facets = (canonical_facets, facets[fi])
	}
	uniqueffects = canonical_facets
}

real matrix mvgstudy::errorprojections()
{
	string matrix 	res, temp
	real matrix 	first, zero, result, M, numres
	real scalar 	colspan, difference, i, j, fi, fj
	transmorphic 	inner, mats, outerarray, loc
	real vector 	nums, div, temp2
	real rowvector	projnum_u
	string rowvector	nonobj
	real scalar		trtol, errsum

	// uniqueffects is set canonically by relative/absolute_errors_effects
	colspan = length(uniqueffects)

	// Phase 10e: inside D-study bootstrap replicates, truncate negative
	// variance components at zero so that ratios such as
	// true / (true + error) stay within [0, 1].  Off (ds_trunc_ == 0) for point
	// estimates so non-bootstrap output is unchanged.
	// v1.5.2 (S31): only components below -tol (tol = 1e-12 x the largest
	// absolute component of the replicate) are counted and truncated, so
	// rounding noise of either sign around zero does not change the count.
	if (ds_trunc_ == 1) {
		trtol = 1e-12 * max(abs((vec(errorvariances) \ objmeasurevariance)))
		ds_ntrunc_ = ds_ntrunc_ + sum(errorvariances :< -trtol) + (objmeasurevariance < -trtol)
		errorvariances     = errorvariances :* (errorvariances :>= -trtol)
		if (objmeasurevariance < -trtol) objmeasurevariance = 0
	}

	// --- All non-object facets absorbed (e.g., every non-object facet fixed) ---
	// No error sources remain; reliability is 1 by construction.
	if (colspan == 0) {
		// Single row: (error_var=0, true_var, reliability=1).  Column count is
		// 3 (uniqueffects contributes 0) — matches "Error True Rel." stripe.
		return((0, objmeasurevariance, 1))
	}

	// --- Single-point mode (observe_only=1) ---
	if (observe_only) {
		// Build nums by looking up observed facetlevels for each facet in uniqueffects.
		// This avoids any indexing mismatch between projectionnum and uniqueffects.
		nums = J(1, length(uniqueffects), .)
		for (fi=1; fi<=length(uniqueffects); fi++) {
			for (fj=1; fj<=length(facets); fj++) {
				if (facets[fj] == uniqueffects[fi]) {
					nums[fi] = facetlevels[fj]
					break
				}
			}
		}
		div  = J(rows(projectionmat), 1, 1)
		for (i=1; i<=rows(projectionmat); i++) {
			for (fi=1; fi<=length(uniqueffects); fi++) {
				// Token compare on the space-delimited projectionmat string
				if (sum(tokens(projectionmat[i]) :== uniqueffects[fi]) > 0) {
					div[i] = div[i] * nums[fi]
				}
			}
		}
		// v1.5.2 (S37): a missing (non-estimable) component makes the error variance
		// missing; colsum() would count it as 0
		errsum = (hasmissing(errorvariances) ? . : colsum(errorvariances:/div))
		result = nums, errsum, objmeasurevariance, ///
		         (objmeasurevariance / (objmeasurevariance + errsum))
		return(result)
	}

	// --- Sweep mode (observe_only=0) ---
	// v1.5.2 (S11): projectionnum is given per non-object facet in this.facets
	// order; pick each uniqueffects facet's size by name (uniqueffects can be a
	// strict subset, e.g. after fix() removes nested effects).
	projnum_u = J(1, colspan, .)
	nonobj    = select(facets, facets :!= objmeasurement)
	for (fi = 1; fi <= colspan; fi++) {
		for (fj = 1; fj <= length(nonobj); fj++) {
			if (nonobj[fj] == uniqueffects[fi]) projnum_u[fi] = projectionnum[fj]
		}
	}
	res = J(0,colspan,"")
	for (i=1;i<=rows(projectionmat);i++) {
		difference = colspan - cols(tokens(projectionmat[i]))
		if (difference !=0) temp = tokens(projectionmat[i]), J(1,difference,"")
		else temp = tokens(projectionmat[i])
		res = res \ temp
	}
	outerarray = asarray_create()
	for (i=1;i<=colspan;i++) {
		inner = asarray_create()
		asarray(outerarray,uniqueffects[i],inner)
	}
	for (i=1;i<=colspan;i++) {
		numres = (res:==uniqueffects[i])
		for (j=1;j<=projnum_u[i];j++) {
			M = numres * j
			asarray(asarray(outerarray,uniqueffects[i]),strofreal(j),M)
		}
	}
	// Use uniqueffects directly as group_keys to guarantee canonical column ordering
	mats  = asarray_create()
	first = asarray(asarray(outerarray, uniqueffects[1]), "1")
	zero  = first * 0
	combine_matrices(outerarray,"", zero, 1, uniqueffects, projnum_u, mats)
	result = J(0,cols(first)+3,.)

	for (loc=asarray_first(mats); loc!=NULL; loc=asarray_next(mats, loc)) {
		nums   = extract_bracket_numbers(asarray_key(mats, loc))
		div    = rowwise_nonzero_product(asarray_contents(mats, loc))
		errsum = (hasmissing(errorvariances) ? . : colsum(errorvariances:/div))   // S37
		temp2  = nums, errsum, objmeasurevariance, (objmeasurevariance / (objmeasurevariance + errsum))
		result = result \ temp2
	}

	return(sort(result,(1..(cols(result)-3))))
}

void mvgstudy::combine_matrices(transmorphic outerarray,
                                string scalar path,
                                real matrix acc,
                                real scalar depth,
                                string vector group_keys,
                                real vector projectionnum,
                                transmorphic mats)
{
	real scalar 	num_groups, i
	string scalar	group, new_path
	real matrix		M

	num_groups = length(group_keys)
	if (depth > num_groups) {
		// Base case: all groups processed
		asarray(mats,path,acc)
		return
	}
	group = group_keys[depth]
	for (i = 1; i <= projectionnum[depth]; i++) {
		M        = asarray(asarray(outerarray, group), strofreal(i))
		new_path = path + group + "[" + strofreal(i) + "] "
		combine_matrices(outerarray, new_path, acc + M, depth + 1, group_keys, projectionnum, mats)
	}
}

real matrix mvgstudy::rowwise_nonzero_product(real matrix X)
{
	real matrix 	result
	real scalar 	i, j

	result = J(rows(X), 1, 1)
	for (i = 1; i <= rows(X); i++) {
		for (j = 1; j <= cols(X); j++) {
			if (X[i, j] != 0) {
				result[i] = result[i] * X[i, j]
			}
		}
	}
	return(result)
}

real vector mvgstudy::extract_bracket_numbers(string scalar s)
{
	string scalar 	pattern
	real vector 	results
	real scalar 	pos, match

	pattern = "\[([0-9]+)\]"
	results = J(1, 0, .)
	pos = 1

	while (regexm(substr(s, pos, .), pattern)) {
		match   = strtoreal(regexs(1))
		results = results , match
		pos     = pos + strpos(substr(s, pos, .), "]")
	}

	return(results)
}

// (3) Profile Variances

// (4) Phase 8: CP Terms Engine

// Remove rows where any outcome variable is missing (listwise deletion).
void mvgstudy::filter_missing_values()
{
	real colvector  keep
	real scalar     r, n_dropped

	keep = J(rows(Y_data), 1, 1)
	for (r = 1; r <= rows(Y_data); r++) {
		// listwise: any missing outcome; pairwise (v1.6.0): every outcome missing
		if (missing_rule == "pairwise") {
			if (missing(Y_data[r, .]) == cols(Y_data)) keep[r] = 0
		}
		else if (missing(Y_data[r, .]) > 0) keep[r] = 0
	}
	n_dropped = rows(Y_data) - sum(keep)
	if (n_dropped == 0) return
	Y_data = select(Y_data, keep)
	Z_data = select(Z_data, keep)
	if (!quiet_) printf("{text}Note: %g observations excluded due to missing values in outcome variables.{smcl}\n", n_dropped)
	// Clear caches so they are recomputed on clean data
	cmcache = asarray_create()
	szcache = asarray_create()
}

// v1.6.0: analogous TP terms (Henderson Method 1; Brennan 2001, Sec. 11.1.2) for
// listwise data, replacing the centred CP terms of 1.5.2 (SPEC_16 §3.1).
//   T(beta)    = sum_b n_b (ybar_b - ybar)(ybar_b - ybar)'     (centred: T(mu) = 0)
//   E T(beta)  = sum_alpha K_T[beta,alpha] Sigma(alpha)
//   K_T        = sum_(b,a) n_ba^2 / n_b  -  sum_a n_a^2 / n
// Unbiased and exactly invariant to y -> y + c; equals the SSCP/ANOVA path on balanced
// data.  The terms are stored in cpcache and K_mat, so solve_cp_system() is unchanged.
void mvgstudy::get_tp_all()
{
	string scalar    eff, fkey
	real matrix      M
	real colvector   sz
	real rowvector   ybar
	real scalar      i

	cpcache = asarray_create()
	ybar    = mean(Y_data)
	for (i = 1; i <= length(effects); i++) {
		eff  = effects[i]
		fkey = _flat_key(eff)
		_cache_cellmeans(fkey)
		M  = _get_means_only(fkey) :- ybar
		sz = asarray(szcache, fkey)
		asarray(cpcache, eff, (M :* sz)' * M)
	}
}

// m x m coefficient matrix:  E T(beta_i) = sum_j K_mat[i,j] Sigma(alpha_j)
void mvgstudy::get_tp_coefficients()
{
	real scalar   m, i, j

	m     = length(effects)
	K_mat = J(m, m, 0)
	for (i = 1; i <= m; i++) {
		for (j = 1; j <= m; j++) {
			K_mat[i, j] = _kcoef_tp(effects[i], effects[j])
		}
	}
}

// K_T[beta,alpha] = sum_(b,a) n_ba^2 / n_b - sum_a n_a^2 / n, (b,a) over the observed
// cells of flat(beta) U flat(alpha).  Columns are looked up by name (S20).
real scalar mvgstudy::_kcoef_tp(string scalar beta, string scalar alpha)
{
	string rowvector  flat_a, flat_b, gamma
	string scalar     bg_key, a_key
	real matrix       E, kb, info
	real colvector    sz, ob, nbs, g
	real rowvector    bcol

	flat_a = _flat_facets(alpha)
	flat_b = _flat_facets(beta)
	gamma  = _setdiff(flat_a, flat_b)
	bg_key = _canonical_key((flat_b, gamma))      // = beta's key when gamma is empty
	_cache_cellmeans(bg_key)
	E    = asarray(cmcache, bg_key)
	sz   = asarray(szcache, bg_key)
	bcol = _find_facet_cols_in_key(flat_b, bg_key)

	// n_b for each (b,a) cell: group the (b,a) cells by their beta codes
	kb   = E[., bcol]
	ob   = order(kb, 1..cols(kb))
	g    = _mvg_cellgroup(kb[ob, .])
	info = panelsetup(g, 1)
	nbs  = panelsum(sz[ob], info)

	a_key = _canonical_key(flat_a)
	_cache_cellmeans(a_key)

	return(sum(sz[ob] :^ 2 :/ nbs[g, 1]) - sum(asarray(szcache, a_key) :^ 2) / rows(Y_data))
}

// v1.6.0: missing(pairwise), rule (iii) of the 1.6 simulation study (SPEC_16 §3.2, §4).
// Outcomes with identical row sets form a block, estimated jointly by a listwise
// scratch instance (balanced -> ANOVA, else TP, else harmonic fallback; balance is
// decided per block).  A pair of outcomes in different blocks uses the cross-pattern
// CP terms (_mvg_cpx); if that system is rank-deficient, the listwise estimator on the
// rows where both are observed; if there are none, error 2000.
void mvgstudy::estimate_pairwise()
{
	real matrix      O, Kq, Yp
	real colvector   R, jr, x
	real rowvector   blk, B
	string rowvector ne
	real scalar      k, m, v, w, b, nb, i, code, any4
	class mvgstudy   scalar sub

	k  = cols(Y_data)
	m  = length(effects)
	O  = (Y_data :< .)
	pair_method = J(k, k, .)
	for (v = 1; v <= k; v++) {
		if (!any(O[., v])) {
			err_rc  = 2000
			err_msg = "mvgstudy: outcome " + varlist[v] + " has no observations in the estimation sample"
			if (!quiet_) {
				errprintf("%s\n", err_msg)
				exit(err_rc)
			}
			return
		}
	}

	// blocks of outcomes with identical row sets
	blk = J(1, k, 0)
	nb  = 0
	for (v = 1; v <= k; v++) {
		if (blk[v]) continue
		nb++
		blk[v] = nb
		for (w = v + 1; w <= k; w++) {
			if (!blk[w] & O[., v] == O[., w]) blk[w] = nb
		}
	}

	covcomps    = asarray_create()
	for (i = 1; i <= m; i++) asarray(covcomps, "emcp" + strofreal(i), J(k, k, .))
	pair_method = J(k, k, .)
	df_outcome  = J(m, k, .)

	for (b = 1; b <= nb; b++) {
		B   = selectindex(blk :== b)
		R   = selectindex(O[., B[1]])
		sub = mvgstudy()
		sub.quiet_       = 1
		sub.missing_rule = "listwise"
		sub.init_inputs_direct(Y_data[R, B], Z_data[R, .], effects, facets, varlist[B], facetlevels)
		sub.mvgstudy_main_routine()
		code = (sub.is_bal ? 0 : (sub.cp_solved ? 1 : 4))
		for (i = 1; i <= m; i++) {
			Kq = asarray(covcomps, "emcp" + strofreal(i))
			Kq[B, B] = asarray(sub.covcomps, "emcp" + strofreal(i))
			asarray(covcomps, "emcp" + strofreal(i), Kq)
		}
		pair_method[B, B] = J(length(B), length(B), code)
		df_outcome[., B]  = J(1, length(B), sub.df)
	}

	for (v = 1; v <= k; v++) {
		for (w = v + 1; w <= k; w++) {
			if (blk[v] == blk[w]) continue
			Kq   = _mvg_cpx(Z_data, Y_data[., v], Y_data[., w], effects, facets)
			code = 2
			if (rows(Kq)) {
				if (rank(Kq[., 1..m]) < m) Kq = J(0, 0, .)
			}
			if (rows(Kq)) x = luinv(Kq[., 1..m]) * Kq[., m + 1]
			else {
				// fallback: listwise estimator on the jointly observed rows (code 3/4)
				jr = selectindex(O[., v] :& O[., w])
				if (rows(jr) == 0) {
					err_rc  = 2000
					err_msg = "mvgstudy: outcomes " + varlist[v] + " and " + varlist[w] +
					          " are never observed on the same row and their cross-pattern system is" +
					          " rank-deficient; pairwise covariances cannot be estimated (use" +
					          " missing(listwise) or drop one outcome)"
					if (!quiet_) {
						errprintf("%s\n", err_msg)
						exit(err_rc)
					}
					return
				}
				Yp  = Y_data[jr, (v, w)]
				sub = mvgstudy()
				sub.quiet_       = 1
				sub.missing_rule = "listwise"
				sub.init_inputs_direct(Yp, Z_data[jr, .], effects, facets, varlist[(v, w)], facetlevels)
				sub.mvgstudy_main_routine()
				code = ((sub.is_bal | sub.cp_solved) ? 3 : 4)
				x = J(m, 1, .)
				for (i = 1; i <= m; i++) {
					Yp   = asarray(sub.covcomps, "emcp" + strofreal(i))
					x[i] = Yp[1, 2]
				}
			}
			for (i = 1; i <= m; i++) {
				Kq = asarray(covcomps, "emcp" + strofreal(i))
				Kq[v, w] = x[i]
				Kq[w, v] = x[i]
				asarray(covcomps, "emcp" + strofreal(i), Kq)
			}
			pair_method[v, w] = code
			pair_method[w, v] = code
		}
	}

	any4      = any(pair_method :== 4)
	cp_solved = (max(pair_method) >= 1 & !any4)
	method_   = "pairwise"
	pw_done   = 1

	if (!quiet_) {
		printf("{text}Note: missing(pairwise): outcomes are observed on different rows.{smcl}\n")
		for (v = 1; v <= k; v++) {
			printf("{text}      %s: n = {res}%g{text}, %s{smcl}\n", varlist[v], n_pair[v, v],
			       (pair_method[v, v] == 0 ? "balanced (ANOVA)" :
			        (pair_method[v, v] == 1 ? "unbalanced (analogous TP terms)" : "harmonic-mean approximation (fallback)")))
		}
		for (v = 1; v <= k; v++) {
			for (w = v + 1; w <= k; w++) {
				if (pair_method[v, w] < 2) continue
				printf("{text}      %s,%s: %s; n jointly observed = {res}%g{smcl}\n", varlist[v], varlist[w],
				       (pair_method[v, w] == 2 ? "cross-pattern CP terms (Brennan, 2001, Sec. 11.1.3)" :
				        (pair_method[v, w] == 3 ? "fallback: listwise estimator on the jointly observed rows" :
				                                  "fallback: harmonic-mean approximation on the jointly observed rows")),
				       n_pair[v, w])
			}
		}
		if (any4) printf("{err}Warning: some elements use the harmonic-mean approximation (rank-deficient systems).{smcl}\n")
		// elements that are not estimable on their rows (df <= 0 there, S2): the scratch
		// instances are quiet, so the note is given here (v1.6.0)
		for (v = 1; v <= k; v++) {
			for (w = v; w <= k; w++) {
				ne = J(1, 0, "")
				for (i = 1; i <= m; i++) {
					Kq = asarray(covcomps, "emcp" + strofreal(i))
					if (missing(Kq[v, w])) ne = (ne, effects[i])
				}
				if (cols(ne)) {
					printf("{text}Note: %s: not estimable on its rows (df <= 0 there); set to missing for: %s{smcl}\n",
					       (v == w ? varlist[v] : varlist[v] + "," + varlist[w]), invtokens(ne))
				}
			}
		}
	}
}

// Test hook (v1.6.0; force_cp_solve in 1.5.2): estimate the components of the (listwise)
// data in Y_data/Z_data through the unbalanced TP-terms path, whatever the balance of the
// design (used to check that balanced data give the same components on both paths).
// Overwrites covcomps and cp_solved.
void mvgstudy::force_unbal_solve()
{
	cmcache = asarray_create()
	szcache = asarray_create()
	get_tp_all()
	get_tp_coefficients()
	solve_cp_system()
}

// Solve K * X = CP_stack; populate covcomps; set cp_solved flag.
void mvgstudy::solve_cp_system()
{
	real scalar    m, k, v, vp, idx, i
	real matrix    CP_stack, X_all, comp_mat

	m = length(effects)
	k = cols(Y_data)

	CP_stack = J(m, k*k, .)
	for (v = 1; v <= k; v++) {
		for (vp = 1; vp <= k; vp++) {
			idx = (v-1)*k + vp
			for (i = 1; i <= m; i++) {
				CP_stack[i, idx] = asarray(cpcache, effects[i])[v, vp]
			}
		}
	}

	if (rank(K_mat) < rows(K_mat)) {
		if (!quiet_) {
			printf("{err}Warning: TP-terms coefficient matrix is rank-deficient; ")
			printf("falling back to harmonic-mean approximation.{smcl}\n")
		}
		cp_solved = 0
		return
	}

	X_all = luinv(K_mat) * CP_stack

	covcomps = asarray_create()
	for (i = 1; i <= m; i++) {
		comp_mat = J(k, k, .)
		for (v = 1; v <= k; v++) {
			for (vp = 1; vp <= k; vp++) {
				idx = (v-1)*k + vp
				comp_mat[v, vp] = X_all[i, idx]
			}
		}
		asarray(covcomps, "emcp" + strofreal(i), comp_mat)
	}

	cp_solved = 1
}

// Return canonical (#-joined, this.facets order) key for all flat facets of effect.
string scalar mvgstudy::_flat_key(string scalar effect)
{
	string rowvector facs
	facs = tokens(subinstr(subinstr(effect, "|", " "), "#", " "))
	return(_canonical_key(facs))
}

// Return sorted unique facet names from an effect string (alphabetical rowvector).
string rowvector mvgstudy::_flat_facets(string scalar effect)
{
	return(sort(uniqrows(tokens(subinstr(subinstr(effect, "|", " "), "#", " "))'), 1)')
}

// Return elements of A not in B (string rowvectors).
string rowvector mvgstudy::_setdiff(string rowvector A, string rowvector B)
{
	string rowvector result
	real scalar      i, j, inB

	result = J(1, 0, "")
	for (i = 1; i <= length(A); i++) {
		inB = 0
		for (j = 1; j <= length(B); j++) {
			if (A[i] == B[j]) inB = 1
		}
		if (!inB) result = (result, A[i])
	}
	return(result)
}

// For each facet in flat_b, return its column index in the facet-index portion
// of the cmcache entry keyed by bg_key (which is in this.facets canonical order).
real rowvector mvgstudy::_find_facet_cols_in_key(string rowvector flat_b,
                                                  string scalar   bg_key)
{
	string rowvector bg_facets
	real rowvector   cidx
	real scalar      i, j

	bg_facets = tokens(subinstr(bg_key, "#", " "))
	cidx = J(1, length(flat_b), .)
	for (i = 1; i <= length(flat_b); i++) {
		for (j = 1; j <= length(bg_facets); j++) {
			if (flat_b[i] == bg_facets[j]) cidx[i] = j
		}
	}
	return(cidx)
}

// Return only the means columns from a cmcache entry (strips facet index columns).
real matrix mvgstudy::_get_means_only(string scalar key)
{
	real matrix  entry
	real scalar  n_fac_cols

	if (key == "") return(asarray(cmcache, key))
	entry      = asarray(cmcache, key)
	n_fac_cols = length(tokens(subinstr(key, "#", " ")))
	return(entry[., n_fac_cols+1..cols(entry)])
}

// (5) Phase 10: Bootstrap CIs

// General multi-facet bootstrap (Li 2023: boot-p, boot-i, boot-pi, etc.).
// Returns the parent facets of fac: the facets right of the "|" of every term
// whose nested part is exactly fac ("fac|..."), excluding any facet that fac
// is crossed with in a "#"-only term.  v1.5.2 (S30): a facet that is merely
// crossed inside a nested term ("p" in "p#i|h") is not nested; up to 1.5.1 it
// was, so the default bootstrap of D4 (p h i|h p#h p#i|h) resampled persons
// within h.
// E.g., effects={"p","h|p","i|h|p"}: _nesting_parents("h",...) = {"p"}, "i"->{"h","p"}, "p"->{}.
string rowvector mvgstudy::_nesting_parents(string scalar    fac,
                                             string rowvector effects_in)
{
	real scalar      ei, pipe_pos, k
	string scalar    eff, lhs_str, rhs_str
	string rowvector lhs_facs, rhs_facs, parent_facs, crossed, keep

	parent_facs = J(1, 0, "")
	crossed     = J(1, 0, "")

	for (ei = 1; ei <= length(effects_in); ei++) {
		eff      = effects_in[ei]
		pipe_pos = strpos(eff, "|")
		if (pipe_pos == 0) {
			lhs_facs = tokens(subinstr(eff, "#", " "))
			if (sum(lhs_facs :== fac) > 0) crossed = (crossed, lhs_facs)
			continue
		}

		lhs_str  = substr(eff, 1, pipe_pos - 1)
		rhs_str  = substr(eff, pipe_pos + 1, .)
		lhs_facs = tokens(subinstr(lhs_str, "#", " "))
		rhs_facs = tokens(subinstr(subinstr(rhs_str, "|", " "), "#", " "))

		if (length(lhs_facs) == 1 & lhs_facs[1] == fac) parent_facs = (parent_facs, rhs_facs)
	}
	if (length(parent_facs) > 0 & length(crossed) > 0) {
		keep = J(1, 0, "")
		for (k = 1; k <= length(parent_facs); k++) {
			if (sum(crossed :== parent_facs[k]) == 0) keep = (keep, parent_facs[k])
		}
		parent_facs = keep
	}

	if (length(parent_facs) > 0) parent_facs = uniqrows(parent_facs')'

	return(parent_facs)
}

// bootunit_facs: string rowvector of facet names to resample simultaneously.
// For top-level (non-nested) bootunit: global Cartesian-product resampling (Phase 10a/b).
// For nested bootunit (single facet): within-parent-group resampling (Phase 10c).
// BCa jackknife: at bootunit level (non-nested) or parent combinations (nested).
void mvgstudy::run_bootstrap(real scalar       B,
                              real scalar       ci_alpha,
                              string rowvector  bootunit_facs)
{
	real scalar     nbu, k_out, m, ei, b, fc, fi, pair_idx, j_p, v_i, vp_i
	real scalar     combo, total_combos, remainder
	real scalar     n_boot_failed, n_jack_failed
	real colvector  sel, match_vec
	real matrix     Y_boot, Z_boot, Z_rows, emcp_b, boot_mat, jack_mat, orig_e
	real vector     bu_cols, bu_n, bu_strides, b_idx
	class mvgstudy  scalar tmp
	string scalar   eff_name
	transmorphic    uniq_store, sv_store
	// Phase 10c: nested-aware resampling
	string rowvector   bu_parents
	real scalar        is_nested_bu, n_jack_reps, jack_col_idx, pc, xi, pi_n, n_X_group
	real colvector     parent_cols_nested, jack_uniq_c, sel_pc, X_vals_in_group, sampled_X_group
	real matrix        parent_combos
	// Phase 12c: column of Z_data for person-weighted mean grouping
	real scalar        pw_col_

	k_out         = cols(Y_data)
	m             = length(effects)
	// v1.6.0 (SPEC_16 §7): replicates use the same missing-data rule; a replicate is
	// skipped when it needs a fallback (codes 3, 4) that the original estimate did not
	tmp.missing_rule = missing_rule
	n_boot_failed = 0
	n_jack_failed = 0

	// If bootunit_facs is empty, default to first single-facet effect
	if (length(bootunit_facs) == 0) {
		bootunit_facs = tokens(subinstr(subinstr(effects[1], "|", " "), "#", " "))[1..1]
	}
	nbu = length(bootunit_facs)

	// Resolve column indices in Z_data and unique value counts per bootunit facet
	bu_cols = J(1, nbu, 0)
	bu_n    = J(1, nbu, 0)
	for (fi = 1; fi <= nbu; fi++) {
		for (fc = 1; fc <= length(facets); fc++) {
			if (facets[fc] == bootunit_facs[fi]) {
				bu_cols[fi] = fc
				bu_n[fi]    = rows(uniqrows(Z_data[., fc]))
				break
			}
		}
	}
	boot_cluster_col = bu_cols[1]  // default; may differ from jackknife col for nested bootunit

	// Pre-store unique values for each bootunit facet (string keys: "1", "2", ...)
	uniq_store = asarray_create()
	for (fi = 1; fi <= nbu; fi++) {
		asarray(uniq_store, strofreal(fi), uniqrows(Z_data[., bu_cols[fi]]))
	}

	// Phase 10c: detect if bootunit is a nested facet (single bootunit only)
	bu_parents   = J(1, 0, "")
	is_nested_bu = 0
	if (nbu == 1) bu_parents = _nesting_parents(bootunit_facs[1], effects)
	if (length(bu_parents) > 0) {
		is_nested_bu = 1
		printf("{text}Note: %s is nested within %s; using within-group cluster bootstrap.\n",
		       bootunit_facs[1], invtokens(bu_parents, " "))
		parent_cols_nested = J(length(bu_parents), 1, 0)
		for (pi_n = 1; pi_n <= length(bu_parents); pi_n++) {
			for (fc = 1; fc <= length(facets); fc++) {
				if (facets[fc] == bu_parents[pi_n]) {
					parent_cols_nested[pi_n] = fc
					break
				}
			}
		}
		{
			real rowvector _pc_rv
			_pc_rv        = parent_cols_nested'
			parent_combos = uniqrows(Z_data[., _pc_rv])
		}
		// v1.5.2 (S23): jackknife over parent combinations (all nesting
		// parents jointly), the groups within which children are resampled.
		// Up to 1.5.1 it deleted levels of the alphabetically first parent.
		jack_col_idx = parent_cols_nested[1]
		n_jack_reps  = rows(parent_combos)
	}
	else {
		// Non-nested: jackknife at bootunit level.
		// v1.5.2 (S34): with several bootunit facets (each resampled
		// independently) delete one level of each facet in turn; rows of the
		// jackknife store are grouped by facet (jack_grp_) and the acceleration
		// centres the jackknife values within each group.  Up to 1.5.1 only
		// the first bootunit facet was jackknifed.
		jack_col_idx = bu_cols[1]
		jack_uniq_c  = asarray(uniq_store, "1")
		n_jack_reps  = sum(bu_n)
	}
	if (is_nested_bu) jack_grp_ = J(n_jack_reps, 1, 1)
	else {
		jack_grp_ = J(0, 1, .)
		for (fi = 1; fi <= nbu; fi++) jack_grp_ = jack_grp_ \ J(bu_n[fi], 1, fi)
	}

	// Strides for Cartesian-product enumeration (used by non-nested path only)
	bu_strides    = J(1, nbu, 1)
	for (fi = nbu-1; fi >= 1; fi--) bu_strides[fi] = bu_strides[fi+1] * bu_n[fi+1]
	total_combos  = bu_strides[1] * bu_n[1]

	// Initialize stores (B bootstrap reps, N_jack jackknife reps at first-facet level)
	boot_store = asarray_create()
	jack_store = asarray_create()
	for (ei = 1; ei <= m; ei++) {
		eff_name = "emcp" + strofreal(ei)
		asarray(boot_store, eff_name, J(B,            k_out * k_out, .))
		asarray(jack_store, eff_name, J(n_jack_reps,  k_out * k_out, .))
	}
	// Phase 12b: per-rep outcome means (for CRR bootstrap propagation)
	boot_means = J(B,           k_out, .)
	jack_means = J(n_jack_reps, k_out, .)
	// Phase 12c: person-weighted per-rep means, grouped by the first facet of
	// effects[1] (the canonical object of measurement)
	pw_col_      = _crr_obj_col()
	boot_pwmeans = J(B,           k_out, .)
	jack_pwmeans = J(n_jack_reps, k_out, .)

	b_idx = J(1, nbu, 0)

	//----//
	// Bootstrap replications
	//----//
	for (b = 1; b <= B; b++) {
		if (is_nested_bu) {
			// Phase 10c: within-parent-group resampling for nested bootunit facet.
			// For each parent combination, independently resample the child facet within that group.
			Y_boot = J(0, k_out, .)
			Z_boot = J(0, cols(Z_data), .)
			for (pc = 1; pc <= rows(parent_combos); pc++) {
				match_vec = J(rows(Z_data), 1, 1)
				for (pi_n = 1; pi_n <= length(bu_parents); pi_n++) {
					match_vec = match_vec :& (Z_data[., parent_cols_nested[pi_n]] :== parent_combos[pc, pi_n])
				}
				sel_pc = selectindex(match_vec)
				if (rows(sel_pc) == 0) continue
				X_vals_in_group = uniqrows(Z_data[sel_pc, bu_cols[1]])
				n_X_group       = rows(X_vals_in_group)
				sampled_X_group = X_vals_in_group[ceil(uniform(n_X_group, 1) * n_X_group), .]
				for (xi = 1; xi <= n_X_group; xi++) {
					sel    = selectindex(Z_data[sel_pc, bu_cols[1]] :== sampled_X_group[xi])
					Z_rows = Z_data[sel_pc[sel], .]
					Z_rows[., bu_cols[1]] = J(rows(Z_rows), 1, xi)
					Y_boot = Y_boot \ Y_data[sel_pc[sel], .]
					Z_boot = Z_boot \ Z_rows
				}
			}
		}
		else {
			// Global Cartesian-product resampling (existing path for top-level bootunit facets)
			sv_store = asarray_create()
			for (fi = 1; fi <= nbu; fi++) {
				asarray(sv_store, strofreal(fi),
					asarray(uniq_store, strofreal(fi))[ceil(uniform(bu_n[fi], 1) * bu_n[fi]), .])
			}

			Y_boot = J(0, k_out, .)
			Z_boot = J(0, cols(Z_data), .)

			for (combo = 1; combo <= total_combos; combo++) {
				remainder = combo - 1
				for (fi = 1; fi <= nbu; fi++) {
					b_idx[fi] = floor(remainder / bu_strides[fi]) + 1
					remainder  = mod(remainder, bu_strides[fi])
				}

				match_vec = J(rows(Z_data), 1, 1)
				for (fi = 1; fi <= nbu; fi++) {
					match_vec = match_vec :& (Z_data[., bu_cols[fi]] :== asarray(sv_store, strofreal(fi))[b_idx[fi]])
				}
				sel = selectindex(match_vec)
				if (rows(sel) == 0) continue

				Z_rows = Z_data[sel, .]
				for (fi = 1; fi <= nbu; fi++) {
					Z_rows[., bu_cols[fi]] = J(rows(Z_rows), 1, b_idx[fi])
				}

				Y_boot = Y_boot \ Y_data[sel, .]
				Z_boot = Z_boot \ Z_rows
			}
		}

		tmp.quiet_ = 1
		tmp.init_inputs_direct(Y_boot, Z_boot, effects, facets, varlist, facetlevels)
		tmp.mvgstudy_main_routine()

		// Skip a rep that needs a fallback the original did not (avoids mixing
		// estimators), or that cannot be estimated (v1.6.0).  A replicate that happens
		// to be balanced uses the balanced path (code 0) and is kept (S29).
		// (Mata's | evaluates both sides, so err_rc is tested on its own: an errored
		// replicate has no usable pair_method.)
		if (tmp.err_rc) {
			n_boot_failed++
			continue
		}
		if (any((tmp.pair_method :>= 3) :& (tmp.pair_method :> pair_method))) {
			n_boot_failed++
			continue
		}

		// Phase 12b/12c: store rep means (post-filter data, aligned with components)
		boot_means[b, .]   = _mvg_colmeans(tmp.Y_data)
		boot_pwmeans[b, .] = _pw_means(tmp.Y_data, tmp.Z_data[., pw_col_])

		for (ei = 1; ei <= m; ei++) {
			eff_name = "emcp" + strofreal(ei)
			emcp_b   = asarray(tmp.covcomps, eff_name)
			orig_e   = asarray(covcomps, eff_name)
			boot_mat = asarray(boot_store, eff_name)
			pair_idx = 0
			for (v_i = 1; v_i <= k_out; v_i++) {
				for (vp_i = 1; vp_i <= k_out; vp_i++) {
					pair_idx++
					// v1.6.0: an element not estimable in the original stays missing
					boot_mat[b, pair_idx] = (missing(orig_e[v_i, vp_i]) ? . : emcp_b[v_i, vp_i])
				}
			}
			asarray(boot_store, eff_name, boot_mat)
		}
	}

	//----//
	// Jackknife for BCa acceleration: leave-one-unit-out.
	// Non-nested bootunit: one level of the (first) bootunit facet.
	// Nested bootunit: one parent combination (v1.5.2, S23).
	// Facet-level counts of each replicate are taken from its own rows by
	// init_inputs_direct (v1.5.2, S24); facetlevels is passed for the API only.
	//----//
	if (n_jack_reps < 10) {
		printf("{err}Warning: BCa jackknife has only %g leave-out units (%s); acceleration estimates are unreliable; check that the nesting direction in the termlist is what you intend (a|b means a nested within b).{smcl}\n",
		       n_jack_reps, (is_nested_bu ? "combinations of " + invtokens(bu_parents) : invtokens(bootunit_facs)))
	}

	for (j_p = 1; j_p <= n_jack_reps; j_p++) {
		if (is_nested_bu) {
			match_vec = J(rows(Z_data), 1, 1)
			for (pi_n = 1; pi_n <= length(bu_parents); pi_n++) {
				match_vec = match_vec :& (Z_data[., parent_cols_nested[pi_n]] :== parent_combos[j_p, pi_n])
			}
			sel = selectindex(!match_vec)
		}
		else {
			// row j_p deletes level (j_p - offset) of bootunit facet jack_grp_[j_p]
			fi = jack_grp_[j_p]
			jack_uniq_c = asarray(uniq_store, strofreal(fi))
			sel = selectindex(Z_data[., bu_cols[fi]] :!= jack_uniq_c[j_p - (fi > 1 ? sum(bu_n[1..fi-1]) : 0)])
		}
		Y_boot = Y_data[sel, .]
		Z_boot = Z_data[sel, .]

		tmp.quiet_ = 1
		tmp.init_inputs_direct(Y_boot, Z_boot, effects, facets, varlist, facetlevels)
		tmp.mvgstudy_main_routine()

		// Skip jackknife rep if CP failed — jack_mat[j_p,.] stays missing; bca_acceleration handles it
		if (tmp.err_rc) {
			n_jack_failed++
		}
		else if (any((tmp.pair_method :>= 3) :& (tmp.pair_method :> pair_method))) {
			n_jack_failed++
		}
		else {
			// Phase 12b/12c: store jackknife rep means
			jack_means[j_p, .]   = _mvg_colmeans(tmp.Y_data)
			jack_pwmeans[j_p, .] = _pw_means(tmp.Y_data, tmp.Z_data[., pw_col_])
			for (ei = 1; ei <= m; ei++) {
				eff_name = "emcp" + strofreal(ei)
				emcp_b   = asarray(tmp.covcomps, eff_name)
				orig_e   = asarray(covcomps, eff_name)
				jack_mat = asarray(jack_store, eff_name)
				pair_idx = 0
				for (v_i = 1; v_i <= k_out; v_i++) {
					for (vp_i = 1; vp_i <= k_out; vp_i++) {
						pair_idx++
						jack_mat[j_p, pair_idx] = (missing(orig_e[v_i, vp_i]) ? . : emcp_b[v_i, vp_i])
					}
				}
				asarray(jack_store, eff_name, jack_mat)
			}
		}
	}

	// v1.5.2 (S40): report skipped jackknife reps too
	if (n_jack_failed > 0) {
		printf("{text}Note: %g of %g jackknife reps needed a fallback estimator (rank-deficient system) or could not be estimated and were skipped.\n", n_jack_failed, n_jack_reps)
		if (n_jack_reps - n_jack_failed < 2) {
			printf("{err}Warning: fewer than 2 usable jackknife reps — the BCa acceleration is set to 0.{smcl}\n")
		}
	}

	// Warn if any reps had rank-deficient K (unbalanced designs only)
	if (n_boot_failed > 0) {
		printf("{text}Note: %g of %g bootstrap reps needed a fallback estimator (rank-deficient system) or could not be estimated and were skipped.\n", n_boot_failed, B)
		if (n_boot_failed > B / 2) {
			printf("{err}Warning: more than half of bootstrap reps failed — SEs may be unreliable.{smcl}\n")
		}
	}

	boot_B        = B
	boot_ci_alpha = ci_alpha
}

// Notes after a bootstrap summary (v1.5.2): replicates with missing values
// (S28) and quantities whose BCa interval fell back to the percentile
// interval (S32; counted in bca_nfb_ by bca_ci).
void mvgstudy::_boot_notes(string scalar what, real scalar minb, real scalar nb,
                           real scalar minj, real scalar nj)
{
	if (minb < nb | minj < nj) {
		printf("{text}Note: %s bootstrap summaries use as few as %g of %g bootstrap and %g of %g jackknife\n", what, minb, nb, minj, nj)
		printf("{text}      replicates (replicates with missing values are left out).{smcl}\n")
	}
	if (bca_nfb_ > 0) {
		printf("{text}Note: %s: the BCa adjustment is unstable (1 - a(z0 + z) <= 0) for %g quantit%s;\n", what, bca_nfb_, (bca_nfb_ == 1 ? "y" : "ies"))
		printf("{text}      the percentile interval is reported for %s.{smcl}\n", (bca_nfb_ == 1 ? "it" : "them"))
	}
}

// BCa acceleration from jackknife leave-one-cluster-out estimates.
// v1.5.2 (S34): optional grp = group id per jackknife value (one group per
// independently resampled bootunit facet); values are centred within groups.
real scalar mvgstudy::bca_acceleration(real colvector jack_vals, | real colvector grp)
{
	real colvector diffs, ug, sel
	real scalar    sum2, sum3, gi

	if (rows(jack_vals) < 2) return(0)
	if (args() < 2 | rows(grp) != rows(jack_vals)) grp = J(rows(jack_vals), 1, 1)
	diffs = J(rows(jack_vals), 1, .)
	ug = uniqrows(grp)
	for (gi = 1; gi <= rows(ug); gi++) {
		sel = selectindex(grp :== ug[gi])
		diffs[sel] = mean(jack_vals[sel]) :- jack_vals[sel]
	}
	sum2  = sum(diffs :^ 2)
	sum3  = sum(diffs :^ 3)
	if (sum2 == 0) return(0)
	return(sum3 / (6 * sum2^1.5))
}

// Group ids (jack_grp_) of the non-missing rows of a jackknife column (S34).
real colvector mvgstudy::_jgrp(real colvector jcol)
{
	if (rows(jack_grp_) != rows(jcol)) return(J(sum(jcol :< .), 1, 1))
	return(select(jack_grp_, jcol :< .))
}

// BCa confidence interval for one parameter element.
real rowvector mvgstudy::bca_ci(real colvector boot_vals,
                                 real scalar    theta_hat,
                                 real scalar    a,
                                 real scalar    ci_alpha)
{
	real scalar    B, prop_less, z0, zalpha_lo, zalpha_hi, alpha1, alpha2, k_lo, k_hi
	real colvector sorted_boot

	B = rows(boot_vals)
	if (B == 0) return((., .))

	sorted_boot = sort(boot_vals, 1)

	prop_less = _mvg_bca_prop_less(boot_vals, theta_hat)
	if (prop_less <= 0) prop_less = 1 / (2 * B)
	if (prop_less >= 1) prop_less = 1 - 1 / (2 * B)
	z0 = invnormal(prop_less)

	zalpha_lo = invnormal(ci_alpha / 2)
	zalpha_hi = invnormal(1 - ci_alpha / 2)
	// v1.5.2 (S32): when 1 - a(z0 + z) <= 0 at either end the BCa map is
	// not monotone (the bounds can come out reversed); report the
	// percentile interval for this quantity and count it for a note.
	if (1 - a * (z0 + zalpha_lo) <= 0 | 1 - a * (z0 + zalpha_hi) <= 0) {
		bca_nfb_ = (missing(bca_nfb_) ? 1 : bca_nfb_ + 1)
		alpha1   = ci_alpha / 2
		alpha2   = 1 - ci_alpha / 2
	}
	else {
		alpha1 = normal(z0 + (z0 + zalpha_lo) / (1 - a * (z0 + zalpha_lo)))
		alpha2 = normal(z0 + (z0 + zalpha_hi) / (1 - a * (z0 + zalpha_hi)))
	}

	if (missing(alpha1) | alpha1 <= 0) alpha1 = 0.001
	if (alpha1 >= 1)                   alpha1 = 0.999
	if (missing(alpha2) | alpha2 <= 0) alpha2 = 0.001
	if (alpha2 >= 1)                   alpha2 = 0.999

	k_lo = max((1, floor(alpha1 * B)))
	k_hi = min((B, ceil(alpha2 * B)))

	return((sorted_boot[k_lo], sorted_boot[k_hi]))
}

// v1.5.2 (S10): load replicate rep of a G-study bootstrap/jackknife store
// (original-design numbering emcp1..emcpM) into covcomps for the current
// design.  Under fix() (aug_w non-empty) each current effect u receives
// sum_e aug_w[e,u] * component_e, the same augmentation that
// apply_fixed_facets applied to the point estimate (and that _crr_core
// applies to mvcrr replicates); without fix() the copy is unchanged.
void mvgstudy::_ds_rep_covcomps(transmorphic store, real scalar rep,
                                real scalar k_out)
{
	real scalar m, m_orig, u, ei
	real matrix comps

	m = length(effects)
	if (rows(aug_w) == 0) {
		for (ei = 1; ei <= m; ei++) {
			asarray(covcomps, "emcp" + strofreal(ei),
			        rowshape(asarray(store, "emcp" + strofreal(ei))[rep, .], k_out))
		}
		return
	}
	m_orig = rows(aug_w)
	for (u = 1; u <= m; u++) {
		comps = J(k_out, k_out, 0)
		for (ei = 1; ei <= m_orig; ei++) {
			if (aug_w[ei, u] != 0) {
				comps = comps + aug_w[ei, u] *
				        rowshape(asarray(store, "emcp" + strofreal(ei))[rep, .], k_out)
			}
		}
		asarray(covcomps, "emcp" + strofreal(u), comps)
	}
}

// Phase 10d: Propagate G-study bootstrap reps through D-study; store BCa summaries
// per projection variable in dstudy_boot_summary (asarray: varname → (n_rows*3)×4).
// Must be called after init_dstudyinputs(), mvdstudy_main_routine(), and
// run_bootstrap() have completed.  Uses existing projections asarray for n_rows
// (avoids re-calling mvdstudy_main_routine with original covcomps unnecessarily).
void mvgstudy::run_dstudy_bootstrap(real scalar ci_alpha_ds)
{
	real scalar      m, ei, b, k_out, j_p, q_n, n_jack_total, n_rows, n_quant
	real scalar      rr_q, qq_q, rep_valid, src_c1, src_c2, dst_c1, dst_c2
	real scalar      theta_hat, a_bca, se_bca, n_proj_cols, minb, minj
	real matrix      proj_result, bs_mat_v, jk_mat_v, summ
	real matrix      boot_check, jack_check
	real rowvector   flat_row, ci_bca
	real colvector   boot_vals, jack_vals, jack_g
	string scalar    eff_name, varname
	transmorphic     orig_covcomps, dstudy_bs_raw, dstudy_jk_raw, loc

	k_out        = cols(Y_data)
	m            = length(effects)
	n_quant      = 3
	n_jack_total = rows(asarray(jack_store, "emcp1"))

	// Save original covcomps
	orig_covcomps = asarray_create()
	for (ei = 1; ei <= m; ei++) {
		eff_name = "emcp" + strofreal(ei)
		asarray(orig_covcomps, eff_name, asarray(covcomps, eff_name))
	}

	// Determine projection structure from the existing projections asarray
	// (already computed by mvdstudy_main_routine() in the Stata wrapper).
	loc         = asarray_first(projections)
	proj_result = asarray_contents(projections, loc)
	n_rows      = rows(proj_result)
	n_proj_cols = cols(proj_result)
	flat_row    = J(1, n_rows * n_quant, .)

	// Initialize raw bootstrap and jackknife stores
	dstudy_bs_raw = asarray_create()
	dstudy_jk_raw = asarray_create()
	for (loc = asarray_first(projections); loc != NULL; loc = asarray_next(projections, loc)) {
		varname = asarray_key(projections, loc)
		asarray(dstudy_bs_raw, varname, J(boot_B,        n_rows * n_quant, .))
		asarray(dstudy_jk_raw, varname, J(n_jack_total,  n_rows * n_quant, .))
	}

	// Bootstrap loop: reconstruct covcomps from boot_store each rep
	ds_trunc_  = 1
	ds_ntrunc_ = 0
	// v1.6.0: a replicate is valid when it was stored (its means row is set); since 1.6
	// an element can be missing in every replicate (not estimable in the original under
	// pairwise), so emcp1[1,1] can no longer serve as the flag
	boot_check = boot_means
	for (b = 1; b <= boot_B; b++) {
		rep_valid = !missing(boot_check[b, 1])
		if (!rep_valid) continue

		_ds_rep_covcomps(boot_store, b, k_out)

		mvdstudy_main_routine()

		for (loc = asarray_first(projections); loc != NULL; loc = asarray_next(projections, loc)) {
			varname     = asarray_key(projections, loc)
			proj_result = asarray_contents(projections, loc)
			src_c1      = cols(proj_result) - n_quant + 1
			src_c2      = cols(proj_result)
			for (rr_q = 1; rr_q <= n_rows; rr_q++) {
				dst_c1 = (rr_q - 1) * n_quant + 1
				dst_c2 = rr_q * n_quant
				flat_row[1, dst_c1..dst_c2] = proj_result[rr_q, src_c1..src_c2]
			}
			bs_mat_v = asarray(dstudy_bs_raw, varname)
			bs_mat_v[b, .] = flat_row
			asarray(dstudy_bs_raw, varname, bs_mat_v)
		}
	}

	// Jackknife loop: reconstruct covcomps from jack_store each rep
	jack_check = jack_means
	for (j_p = 1; j_p <= n_jack_total; j_p++) {
		rep_valid = !missing(jack_check[j_p, 1])
		if (!rep_valid) continue

		_ds_rep_covcomps(jack_store, j_p, k_out)

		mvdstudy_main_routine()

		for (loc = asarray_first(projections); loc != NULL; loc = asarray_next(projections, loc)) {
			varname     = asarray_key(projections, loc)
			proj_result = asarray_contents(projections, loc)
			src_c1      = cols(proj_result) - n_quant + 1
			src_c2      = cols(proj_result)
			for (rr_q = 1; rr_q <= n_rows; rr_q++) {
				dst_c1 = (rr_q - 1) * n_quant + 1
				dst_c2 = rr_q * n_quant
				flat_row[1, dst_c1..dst_c2] = proj_result[rr_q, src_c1..src_c2]
			}
			jk_mat_v = asarray(dstudy_jk_raw, varname)
			jk_mat_v[j_p, .] = flat_row
			asarray(dstudy_jk_raw, varname, jk_mat_v)
		}
	}

	// Restore original covcomps and re-run D-study to restore projections
	ds_trunc_ = 0
	if (ds_ntrunc_ > 0) {
		printf("{text}Note: %g negative variance component(s) across bootstrap/jackknife replicates truncated at zero before forming D-study ratios.{smcl}\n", ds_ntrunc_)
	}
	for (ei = 1; ei <= m; ei++) {
		eff_name = "emcp" + strofreal(ei)
		asarray(covcomps, eff_name, asarray(orig_covcomps, eff_name))
	}
	mvdstudy_main_routine()

	// Compute BCa summary for each projection variable
	dstudy_boot_summary = asarray_create()
	minb     = boot_B
	minj     = n_jack_total
	bca_nfb_ = 0
	for (loc = asarray_first(projections); loc != NULL; loc = asarray_next(projections, loc)) {
		varname     = asarray_key(projections, loc)
		proj_result = asarray_contents(projections, loc)
		bs_mat_v    = asarray(dstudy_bs_raw, varname)
		jk_mat_v    = asarray(dstudy_jk_raw, varname)
		summ        = J(n_rows * n_quant, 4, .)

		for (q_n = 1; q_n <= n_rows * n_quant; q_n++) {
			rr_q      = ceil(q_n / n_quant)
			qq_q      = mod(q_n - 1, n_quant) + 1
			theta_hat = proj_result[rr_q, n_proj_cols - n_quant + qq_q]

			boot_vals = select(bs_mat_v[., q_n], bs_mat_v[., q_n] :< .)
			jack_vals = select(jk_mat_v[., q_n], jk_mat_v[., q_n] :< .)
			jack_g    = _jgrp(jk_mat_v[., q_n])
			minb      = min((minb, rows(boot_vals)))
			minj      = min((minj, rows(jack_vals)))

			se_bca = (rows(boot_vals) > 1 ? sqrt(variance(boot_vals)) : .)
			a_bca  = (rows(jack_vals) >= 2 ? bca_acceleration(jack_vals, jack_g) : 0)
			if (rows(boot_vals) > 0) {
				ci_bca = bca_ci(boot_vals, theta_hat, a_bca, ci_alpha_ds)
			}
			else {
				ci_bca = J(1, 2, .)
			}
			summ[q_n, .] = (theta_hat, se_bca, ci_bca)
		}
		asarray(dstudy_boot_summary, varname, summ)
	}
	_boot_notes("D-study", minb, boot_B, minj, n_jack_total)
}

// Push D-study bootstrap summary to Stata as stata_matname with row/col stripes.
// coeff_name: "erho2" (relative) or "phi" (absolute).
void mvgstudy::push_dstudy_r_matrix(string scalar varname,
                                     string scalar stata_matname,
                                     string scalar coeff_name)
{
	real scalar      n_rows, n_quant, q_n, rr_q, qq_q
	real matrix      summ
	string matrix    row_stripe, col_stripe
	string rowvector quant_names
	string scalar    err_name

	summ    = asarray(dstudy_boot_summary, varname)
	n_quant = 3
	n_rows  = rows(summ) / n_quant

	if (coeff_name == "erho2") err_name = "var_delta"
	else                       err_name = "var_Delta"

	quant_names = (err_name, "var_tau", coeff_name)

	row_stripe = J(rows(summ), 2, "")
	for (rr_q = 1; rr_q <= n_rows; rr_q++) {
		for (qq_q = 1; qq_q <= n_quant; qq_q++) {
			q_n = (rr_q - 1) * n_quant + qq_q
			if (n_rows == 1) {
				row_stripe[q_n, 2] = quant_names[qq_q]
			}
			else {
				row_stripe[q_n, 2] = "r" + strofreal(rr_q) + "_" + quant_names[qq_q]
			}
		}
	}

	st_matrix(stata_matname, summ)

	col_stripe       = J(4, 2, "")
	col_stripe[., 2] = ("estimate" \ "se" \ "ci_lo" \ "ci_hi")
	st_matrixcolstripe(stata_matname, col_stripe)
	st_matrixrowstripe(stata_matname, row_stripe)
}

// Compute bootstrap summary (k^2 x 4) matrix: estimate, SE, BCa CI lo/hi.
// Pushed to Stata as stata_matname with named row/col stripes.
void mvgstudy::push_boot_r_matrix(string scalar eff_name,
                                   string scalar stata_matname,
                                   real scalar   ci_alpha)
{
	real scalar     k_out, v_i, vp_i, pair_idx
	real matrix     emcp_orig, boot_mat, jack_mat, summary
	real colvector  boot_col, jack_col, jack_g
	real scalar     theta_hat, a, se, nb_ok, nj_ok, minb, minj
	real rowvector  ci
	string matrix   row_stripe, col_stripe

	k_out     = cols(Y_data)
	summary   = J(k_out * k_out, 4, .)
	emcp_orig = asarray(covcomps, eff_name)
	boot_mat  = asarray(boot_store, eff_name)
	jack_mat  = asarray(jack_store, eff_name)
	// bootstrap replicates not skipped by run_bootstrap (already reported there);
	// v1.5.2 (S40): the jackknife denominator is every jackknife rep, as in the
	// D-study and CRR notes, so skipped reps are counted
	nb_ok     = sum(boot_means[., 1] :< .)      // stored replicates (v1.6.0)
	nj_ok     = rows(asarray(jack_store, "emcp1"))
	minb      = nb_ok
	minj      = nj_ok
	bca_nfb_  = 0

	pair_idx = 0
	for (v_i = 1; v_i <= k_out; v_i++) {
		for (vp_i = 1; vp_i <= k_out; vp_i++) {
			pair_idx++
			theta_hat = emcp_orig[v_i, vp_i]
			boot_col  = select(boot_mat[., pair_idx], boot_mat[., pair_idx] :< .)
			jack_col  = select(jack_mat[., pair_idx], jack_mat[., pair_idx] :< .)
			jack_g    = _jgrp(jack_mat[., pair_idx])
			minb      = min((minb, rows(boot_col)))
			minj      = min((minj, rows(jack_col)))

			se = (rows(boot_col) > 1 ? sqrt(variance(boot_col)) : .)
			a  = bca_acceleration(jack_col, jack_g)
			ci = (rows(boot_col) > 0 ? bca_ci(boot_col, theta_hat, a, ci_alpha) : (., .))

			summary[pair_idx, .] = (theta_hat, se, ci)
		}
	}

	st_matrix(stata_matname, summary)

	col_stripe       = J(4, 2, "")
	col_stripe[., 2] = ("estimate" \ "se" \ "ci_lo" \ "ci_hi")
	st_matrixcolstripe(stata_matname, col_stripe)

	row_stripe = J(k_out * k_out, 2, "")
	pair_idx   = 0
	for (v_i = 1; v_i <= k_out; v_i++) {
		for (vp_i = 1; vp_i <= k_out; vp_i++) {
			pair_idx++
			row_stripe[pair_idx, 2] = varlist[v_i] + "_" + varlist[vp_i]
		}
	}
	st_matrixrowstripe(stata_matname, row_stripe)
	_boot_notes("component " + eff_name, minb, nb_ok, minj, nj_ok)
}

// Phase 11: Fixed-facet D-study augmentation.
// For each effect in the design that contains one or more fixed facets:
//   - add covcomps[effect] / divisor  to covcomps[target_effect], where
//     target_effect is the same effect with fixed-facet tokens removed and
//     divisor is the product of the fixed n values for all fixed facets present.
//   - remove the absorbed effect from the active design.
// Also removes fixed facets from this.facets / this.facetlevels so that
// init_dstudyinputs() validates facetnum() against the correct (reduced) count.
// Originals are saved for restoration by restore_fixed_facets().
void mvgstudy::apply_fixed_facets(string scalar      obj_name,
                                   string rowvector   fixed_names,
                                   real rowvector     fixed_ns)
{
	real scalar      m, nf, nfac, ei, fi, fk, ej, divisor, has_fixed, target_ei, new_idx, found
	real scalar      ntok, nfac_new, tk
	string scalar    eff, target_name, eff_key, target_key, new_key, tok
	string rowvector eff_tokens, remaining_tokens, new_effects_row, new_facets_row
	real rowvector   is_fixed_tok, keep, keep_fac
	real colvector   new_facetlevels_col
	real matrix      aug_full
	transmorphic     new_covcomps

	m    = length(effects)
	nf   = length(fixed_names)
	nfac = length(facets)

	// --- Validate ---
	for (fi = 1; fi <= nf; fi++) {
		if (fixed_names[fi] == obj_name) {
			errprintf("mvdstudy: fix() facet '%s' is the object of measurement; cannot fix the object\n",
			          fixed_names[fi])
			exit(198)
		}
		found = 0
		for (ei = 1; ei <= m; ei++) {
			if (effects[ei] == fixed_names[fi]) {
				found = 1
				break
			}
		}
		if (!found) {
			errprintf("mvdstudy: fix() facet '%s' not found as a single-facet effect in the design\n",
			          fixed_names[fi])
			exit(198)
		}
	}

	// --- Save originals ---
	orig_effects     = effects
	orig_facets      = facets
	orig_facetlevels = facetlevels
	orig_covcomps    = asarray_create()
	for (ei = 1; ei <= m; ei++) {
		eff_key = "emcp" + strofreal(ei)
		asarray(orig_covcomps, eff_key, asarray(covcomps, eff_key))
	}

	keep     = J(1, m, 1)   // 1 = keep, 0 = absorbed into target
	aug_full = I(m)         // column j: weights of original effects in effect j

	// --- Pass 1: augment targets ---
	for (ei = 1; ei <= m; ei++) {
		eff        = effects[ei]
		tok        = subinstr(subinstr(eff, "#", " ", .), "|", " ", .)
		eff_tokens = tokens(tok)
		ntok       = length(eff_tokens)

		// Determine which fixed facets appear in this effect
		has_fixed    = 0
		divisor      = 1
		is_fixed_tok = J(1, ntok, 0)
		for (fi = 1; fi <= nf; fi++) {
			for (tk = 1; tk <= ntok; tk++) {
				if (eff_tokens[tk] == fixed_names[fi]) {
					has_fixed        = 1
					divisor          = divisor * fixed_ns[fi]
					is_fixed_tok[tk] = 1
				}
			}
		}

		if (!has_fixed) continue

		// Fixed-facet augmentation only supports fully crossed (#) effects.
		// Nested effects (| present) are removed but not augmented.
		if (strpos(eff, "|") > 0) {
			printf("{txt}Note: effect '%s' contains a fixed facet but uses nesting (|); removed from design without augmentation.\n", eff)
			keep[ei] = 0
			continue
		}

		// Build remaining_tokens by loop (avoids select() orientation issues)
		remaining_tokens = J(1, 0, "")
		for (tk = 1; tk <= ntok; tk++) {
			if (!is_fixed_tok[tk]) remaining_tokens = (remaining_tokens, eff_tokens[tk])
		}

		if (length(remaining_tokens) == 0) {
			// Effect consists entirely of fixed facets — discard (fixed offset, not error)
			keep[ei] = 0
			continue
		}

		// v1.5.2 (S13): match the target by facet set, not by string, so
		// that token order ("p#i" vs "i#p") does not matter.
		target_name = invtokens(sort(remaining_tokens', 1)')

		target_ei = 0
		for (ej = 1; ej <= m; ej++) {
			if (invtokens(_crr_facet_set(effects[ej])) == target_name) {
				target_ei = ej
				break
			}
		}

		if (target_ei == 0) {
			// Target effect not found (non-full-factorial design) — discard without augmenting
			keep[ei] = 0
			continue
		}

		// Augment: covcomps[target] += covcomps[source] / divisor
		eff_key    = "emcp" + strofreal(ei)
		target_key = "emcp" + strofreal(target_ei)
		asarray(covcomps, target_key,
		        asarray(covcomps, target_key) + asarray(covcomps, eff_key) / divisor)
		aug_full[., target_ei] = aug_full[., target_ei] + aug_full[., ei] / divisor
		keep[ei] = 0
	}

	// --- Pass 2: rebuild effects and covcomps with only kept effects ---
	new_covcomps    = asarray_create()
	new_effects_row = J(1, 0, "")
	aug_w           = J(m, 0, .)
	new_idx = 0
	for (ei = 1; ei <= m; ei++) {
		if (!keep[ei]) continue
		new_idx++
		eff_key = "emcp" + strofreal(ei)
		new_key = "emcp" + strofreal(new_idx)
		asarray(new_covcomps, new_key, asarray(covcomps, eff_key))
		new_effects_row = (new_effects_row, effects[ei])
		aug_w           = (aug_w, aug_full[., ei])
	}
	effects  = new_effects_row
	covcomps = new_covcomps

	// --- Remove fixed facets from facets (rowvec) and facetlevels (colvec) ---
	// facets is 1×nfac rowvec; facetlevels is nfac×1 colvec (from st_matrix stacking)
	keep_fac = J(1, nfac, 1)
	for (fi = 1; fi <= nf; fi++) {
		for (fk = 1; fk <= nfac; fk++) {
			if (facets[fk] == fixed_names[fi]) {
				keep_fac[fk] = 0
				break
			}
		}
	}
	nfac_new           = sum(keep_fac)
	new_facets_row     = J(1, nfac_new, "")
	new_facetlevels_col = J(nfac_new, 1, .)
	new_idx = 0
	for (fk = 1; fk <= nfac; fk++) {
		if (!keep_fac[fk]) continue
		new_idx++
		new_facets_row[new_idx]      = facets[fk]
		new_facetlevels_col[new_idx] = facetlevels[fk]
	}
	facets      = new_facets_row
	facetlevels = new_facetlevels_col
}

// Restore effects, covcomps, facets, facetlevels to their pre-augmentation state.
void mvgstudy::restore_fixed_facets()
{
	effects      = orig_effects
	covcomps     = orig_covcomps
	facets       = orig_facets
	facetlevels  = orig_facetlevels
	aug_w        = J(0, 0, .)
}

// Phase 12/13: Projected construct-relevant reliability (CRR), generalized
// to arbitrary crossed/nested designs and to the full covariance-component
// matrices (spec_generalized_mvcrr.md rev. 3.1; derivation
// generalized_crr_covariance_derivation.md Parts I-II).
//
// The command always reports the five-member panel:
//   CRR_zc   zero-covariance coefficient (v1.4.0 formulas) - ranking statistic
//   dbeta    alignment diagnostic beta - Jbar (assumption check)
//   CRR      covariance-inclusive coefficient (orthogonal decomposition;
//            the estimand's point estimate; "CRR_orth" in v1.5.0)
//   Jbar, Abar   separation and intercept companions
// (The Wishart bias-corrected CRR_bc, deprecated in v1.5.1, was removed in v1.6.0.)
//
// Design-level structures are built once per mvcrr call by _crr_setup():
// which effects enter (object effect + relative-error effects), the D-study
// divisor per effect and the union effect of every ordered pair of effects
// (derivation II.2).  The shared core _crr_core() then evaluates the
// whole panel for one set of raw component matrices and one row of means,
// and is used identically for the point estimate and for every bootstrap and
// jackknife replicate so the two can never diverge.

// Sorted facet set of an effect string ("h#i|p" -> ("h","i","p")).
string rowvector mvgstudy::_crr_facet_set(string scalar eff)
{
	string colvector toks

	toks = tokens(subinstr(subinstr(eff, "|", " ", .), "#", " ", .))'
	if (rows(toks) == 0) return(J(1, 0, ""))
	return(sort(toks, 1)')
}

// Index of the effect whose facet set equals the union of the facet sets of
// effects e1 and e2; 0 if the design has no such effect.
real scalar mvgstudy::_crr_union_effect(real scalar e1, real scalar e2)
{
	string rowvector u
	string scalar    key
	real scalar      ei

	u   = uniqrows((_crr_facet_set(effects[e1]), _crr_facet_set(effects[e2]))')'
	key = invtokens(sort(u', 1)')
	for (ei = 1; ei <= length(effects); ei++) {
		if (invtokens(_crr_facet_set(effects[ei])) == key) return(ei)
	}
	return(0)
}

// Nearest-PSD repair of a symmetric matrix by eigenvalue clipping (derivation
// I.6).  Sets fl = 1 when a negative eigenvalue was clipped.
real matrix mvgstudy::_crr_psd(real matrix S, real scalar fl)
{
	real matrix    X, out
	real rowvector L

	X  = .
	L  = .
	symeigensystem(S, X, L)
	fl = 0
	if (min(L) < -1e-12) {
		fl  = 1
		L   = L :* (L :> 0)
		out = X * diag(L) * X'
		return((out + out') / 2)
	}
	return(S)
}

// Design-level setup for mvcrr; must precede _crr_core / compute_crr /
// run_crr_bootstrap.  Operates on the (possibly fix()-augmented) design.
//   obj        object-of-measurement facet; must also be an effect string
//   avn/jvn/pvn  names of the A, J, prevalence outcome variables
//   nf_names/nf_ns  nfacet() facet names and D-study sizes (ignored when
//              use_current = 1, which takes the observed facet levels)
//   sr_mode    1 = single-replication mode (one-effect design; the lesson
//              side is synthesized inside the core with divisor sr_nl)
// Effects that enter: the object effect plus every effect containing the
// object facet (relative-error convention, as in mvdstudy errortype(relative)).
// Divisor d(e) = product of the D-study sizes of the random non-object facets
// of e; d(eps) = product over all random non-object facets.
void mvgstudy::_crr_setup(string scalar obj,
                          string scalar avn, string scalar jvn, string scalar pvn,
                          string rowvector nf_names, real rowvector nf_ns,
                          real scalar use_current,
                          real scalar sr_mode, real scalar sr_nl)
{
	real scalar      m, ei, e2, fi, fk, found, nran, u
	string rowvector ranfac, fs, zfacs
	real rowvector   ran_n
	string scalar    missing_list

	crr_idx   = _crr_resolve_idx(avn, jvn, pvn)
	crr_obj   = obj
	crr_sr    = sr_mode

	// Object facet column in Z_data (for pwmeans).  Z_data keeps the original
	// facet columns, so under fix() (aug_w non-empty, facets reduced) the
	// column is looked up in orig_facets (v1.5.2, S26).
	crr_objcol = 0
	zfacs      = (rows(aug_w) == 0 ? facets : orig_facets)
	for (fk = 1; fk <= length(zfacs); fk++) {
		if (zfacs[fk] == obj) crr_objcol = fk
	}
	if (crr_objcol == 0) {
		errprintf("mvcrr: object(%s) is not a facet of the design\n", obj)
		exit(198)
	}

	m      = length(effects)
	crr_oi = 0
	for (ei = 1; ei <= m; ei++) {
		if (effects[ei] == obj) crr_oi = ei
	}
	if (crr_oi == 0) {
		errprintf("mvcrr: object(%s) is not a main effect of the design (after fix() augmentation)\n", obj)
		exit(198)
	}

	if (sr_mode) {
		if (m != 1) {
			errprintf("mvcrr: single-replication mode requires a one-effect design\n")
			exit(198)
		}
		crr_m     = 2
		crr_use   = (1, 1)
		crr_div   = (1, sr_nl)
		crr_pair  = (1, 2 \ 2, 2)
		crr_deps  = sr_nl
		crr_names  = (obj, "L_" + obj)
		crr_srnl   = sr_nl
		crr_facets = J(1, 0, "")
		crr_facetn = J(1, 0, .)
	}
	else {
		// Random non-object facets and their D-study sizes
		ranfac = J(1, 0, "")
		ran_n  = J(1, 0, .)
		for (fk = 1; fk <= length(facets); fk++) {
			if (facets[fk] == obj) continue
			ranfac = (ranfac, facets[fk])
			ran_n  = (ran_n, (use_current ? facetlevels[fk] : .))
		}
		nran = length(ranfac)
		if (!use_current) {
			for (fi = 1; fi <= length(nf_names); fi++) {
				found = 0
				for (fk = 1; fk <= nran; fk++) {
					if (ranfac[fk] == nf_names[fi]) {
						ran_n[fk] = nf_ns[fi]
						found     = 1
					}
				}
				if (!found) {
					errprintf("mvcrr: nfacet() facet '%s' is not a random non-object facet of the design\n",
					          nf_names[fi])
					exit(198)
				}
			}
			missing_list = ""
			for (fk = 1; fk <= nran; fk++) {
				if (missing(ran_n[fk])) missing_list = missing_list + " " + ranfac[fk]
			}
			if (missing_list != "") {
				errprintf("mvcrr: nfacet() must give a D-study size for every random non-object facet; missing:%s\n",
				          missing_list)
				exit(198)
			}
		}
		crr_m     = m
		crr_use   = J(1, m, 0)
		crr_div   = J(1, m, .)
		crr_names = J(1, m, "")
		for (ei = 1; ei <= m; ei++) {
			crr_names[ei] = subinstr(subinstr(effects[ei], "#", "_", .), "|", "_", .)
			if (ei == crr_oi | _facet_in_effect(effects[ei], obj)) crr_use[ei] = 1
			if (!crr_use[ei]) continue
			crr_div[ei] = 1
			fs = _crr_facet_set(effects[ei])
			for (fi = 1; fi <= length(fs); fi++) {
				for (fk = 1; fk <= nran; fk++) {
					if (ranfac[fk] == fs[fi]) crr_div[ei] = crr_div[ei] * ran_n[fk]
				}
			}
		}
		// v1.5.2 (S16): plain product (exp(sum(ln())) is not an exact integer)
		crr_deps = 1
		for (fk = 1; fk <= nran; fk++) crr_deps = crr_deps * ran_n[fk]
		crr_srnl = .
		// Union effect of every ordered pair (derivation II.2)
		crr_pair = J(m, m, 0)
		for (ei = 1; ei <= m; ei++) {
			for (e2 = 1; e2 <= m; e2++) {
				u = _crr_union_effect(ei, e2)
				if (u == 0) {
					errprintf("mvcrr: no effect of the design has the facets of '%s' and '%s' combined; the termlist must be a complete decomposition\n",
					          effects[ei], effects[e2])
					exit(198)
				}
				crr_pair[ei, e2] = u
			}
		}
		crr_facetn = ran_n
		crr_facets = ranfac
	}
}

// Stack the raw (original-design) component matrices from an asarray with
// keys emcp1..emcpM into an (M*k) x k matrix.
real matrix mvgstudy::_crr_raw_stack(transmorphic store, real scalar m_orig)
{
	real matrix out
	real scalar ei

	out = J(0, cols(Y_data), .)
	for (ei = 1; ei <= m_orig; ei++) {
		out = out \ asarray(store, "emcp" + strofreal(ei))
	}
	return(out)
}

// Shared CRR core (derivation Parts I-II; spec rev. 3.1 panel).
// Inputs
//   raw    (M*k) x k stack of the ORIGINAL design's component matrices
//          (pre-augmentation, pre-disattenuation, pre-truncation)
//   means  1 x k outcome means (Abar, Jbar, mupi at crr_idx positions)
//   sm     k x k sampling-covariance matrix subtracted from the object
//          component (single-replication disattenuation; zeros otherwise)
//   sig_mode/s1/s2/s3  sigma2_eps resolution: 0 = 0; 1 = s1;
//          2 = closed form (mupi*s2 + (1-mupi)*s1 + mupi*(1-mupi)*Jbar^2)/s3
//   sr_rho single-replication rho_lp (ignored unless crr_sr = 1)
// Two parallel paths are evaluated from the same inputs:
//   zc    off-diagonals ignored; negative diagonals truncated at 0 (exactly
//         the v1.4.0 computation for the p, l|p design)
//   orth  negative diagonals truncated by zeroing their row and column, then
//         PSD repair; quadratic forms + second-order terms with covariances;
//         beta = Jbar + (s_api + mupi*s_jpi)/s_pi at the object effect,
//         signal beta^2 s_pi, penalty V(O) - signal (>= 0 by Cauchy-Schwarz)
// The second-order term at effect u is the ordered-pair sum
//   S(u) = sum over (e1,e2) with e1 v e2 = u of [ j(e1)pi(e2) + s_jpi(e1)s_jpi(e2) ]
// and V(u) = w'S_u w + S(u), w = (1, mupi, Jbar)' over (A, J, pi).
// Errors: err = sum over relative-error effects V(u)/d(u) + sigma2_eps/d(eps).
// Slots 11, 12, 22, 25 (CRR_bc, lam_bc, varC, num_bc) are reserved and missing
// since v1.6.0 (the deprecated biascorrect path was removed).
// Returns the fixed-layout rowvector
//    1 crr_zc     2 Abar      3 lam_zc     4 erho2_zc   5 sigmae
//    6 ntrunc     7 ub        8 dbeta      9 crr_orth  10 lam_orth
//   11 crr_bc    12 lam_bc   13 erho2_orth 14 psdfix   15 beta
//   16 Jbar      17 mupi     18 VO_zc     19 VO_orth   20 err_zc
//   21 err_orth  22 varC     23 num_zc    24 num_orth  25 num_bc
// and leaves per-effect detail in crr_lastcomps (used effects x 3, zc
// diagonals), crr_lastcov (used effects x 6, orth matrices as used) and
// crr_lasterr (error effects x 3: divisor, err_zc, err_orth).
real rowvector mvgstudy::_crr_core(real matrix raw, real rowvector means,
                                   real matrix sm,
                                   real scalar sig_mode, real scalar s1,
                                   real scalar s2, real scalar s3,
                                   real scalar sr_rho)
{
	real scalar    k, m_orig, m, ei, e2, u, ai, ji, pvi, i, fl
	real scalar    Abar, Jbar, mupi, sigmae, ntrunc, tr_person, ub, psdfix, crtol
	real scalar    num_zc, VO_zc, pen_zc, err_zc, den_zc, lam_zc, erho2_zc, crr_zc
	real scalar    beta, num_o, VO_o, err_o, den_o, lam_o, crr_o, erho2_o, dbeta
	real scalar    varC, num_bc, lam_bc, crr_bc, nuse, nerr, r
	real rowvector idx3, ivec, jvec
	real colvector w
	real matrix    aw, comps, D, A, Dst, Ast
	real rowvector Vz, Vo, Sz, So

	k      = cols(raw)
	m_orig = rows(raw) / k
	m      = crr_m
	ai     = crr_idx[1]
	ji     = crr_idx[2]
	pvi    = crr_idx[3]
	idx3   = (ai, ji, pvi)
	Abar   = means[ai]
	Jbar   = means[ji]
	mupi   = means[pvi]
	w      = (1 \ mupi \ Jbar)

	// --- Augmented (fix) components; SR mode subtracts the sampling matrix ---
	// Dst/Ast hold the 3x3 (A, J, pi) block of every effect, stacked:
	// rows 3u-2..3u are effect u.  Dst = zc path, Ast = orth path.
	aw  = (rows(aug_w) == 0 ? I(m_orig) : aug_w)
	Dst = J(3 * m, 3, 0)
	Ast = J(3 * m, 3, 0)
	for (u = 1; u <= (crr_sr ? 1 : m); u++) {
		comps = J(k, k, 0)
		for (ei = 1; ei <= m_orig; ei++) {
			if (aw[ei, u] != 0) comps = comps + aw[ei, u] * raw[((ei-1)*k+1)..(ei*k), .]
		}
		if (u == crr_oi) comps = comps - sm
		Ast[(3*u-2)..(3*u), .] = comps[idx3, idx3]
	}

	// --- Truncation: zc (diagonals only) and orth (row/col zeroing + PSD) ---
	// v1.5.2 (S33): a variance counts as negative only below -crtol
	// (crtol = 1e-12 x the largest absolute variance in use), so rounding noise
	// of either sign around zero neither truncates nor changes r(trunc).
	ntrunc    = 0
	tr_person = 0
	psdfix    = 0
	crtol     = 0
	for (u = 1; u <= (crr_sr ? 1 : m); u++) {
		crtol = max((crtol, max(abs(diagonal(Ast[(3*u-2)..(3*u), .])))))
	}
	crtol = 1e-12 * crtol
	for (u = 1; u <= (crr_sr ? 1 : m); u++) {
		A = Ast[(3*u-2)..(3*u), .]
		D = diag((A[1,1], A[2,2], A[3,3]))
		for (i = 1; i <= 3; i++) {
			if (A[i, i] < -crtol) {
				if (crr_use[u]) {
					ntrunc++
					if (u == crr_oi & i < 3) tr_person++
				}
				D[i, i] = 0
				A[i, .] = J(1, 3, 0)
				A[., i] = J(3, 1, 0)
			}
		}
		fl = 0
		A  = _crr_psd(A, fl)
		if (crr_use[u]) psdfix = psdfix + fl
		Dst[(3*u-2)..(3*u), .] = D
		Ast[(3*u-2)..(3*u), .] = A
	}
	if (crr_sr) {
		// Lesson side as a D-study parameter: (0, 0, rho_lp * s_pi) per path
		Dst[4..6, .] = diag((0, 0, sr_rho * Dst[3, 3]))
		Ast[4..6, .] = diag((0, 0, sr_rho * Ast[3, 3]))
	}
	D  = Dst[(3*crr_oi-2)..(3*crr_oi), .]
	ub = (tr_person > 0 & D[1,1] == 0 & D[2,2] == 0)

	// --- Second-order terms by the ordered-pair union rule ---
	Sz = J(1, m, 0)
	So = J(1, m, 0)
	for (ei = 1; ei <= m; ei++) {
		for (e2 = 1; e2 <= m; e2++) {
			u     = crr_pair[ei, e2]
			Sz[u] = Sz[u] + Dst[3*ei-1, 2] * Dst[3*e2, 3]
			So[u] = So[u] + Ast[3*ei-1, 2] * Ast[3*e2, 3] + Ast[3*ei-1, 3] * Ast[3*e2-1, 3]
		}
	}
	Vz = J(1, m, .)
	Vo = J(1, m, .)
	for (u = 1; u <= m; u++) {
		if (!crr_use[u]) continue
		D     = Dst[(3*u-2)..(3*u), .]
		A     = Ast[(3*u-2)..(3*u), .]
		Vz[u] = w' * D * w + Sz[u]
		Vo[u] = w' * A * w + So[u]
	}

	// --- sigma2_eps ---
	if      (sig_mode == 1) sigmae = s1
	else if (sig_mode == 2) sigmae = (mupi*s2 + (1-mupi)*s1
	                                  + mupi*(1-mupi)*Jbar^2) / s3
	else                    sigmae = 0

	// --- Errors ---
	err_zc = sigmae / crr_deps
	err_o  = sigmae / crr_deps
	for (u = 1; u <= m; u++) {
		if (!crr_use[u] | u == crr_oi) continue
		err_zc = err_zc + Vz[u] / crr_div[u]
		err_o  = err_o  + Vo[u] / crr_div[u]
	}

	// --- Zero-covariance path (v1.4.0 formulas) ---
	D      = Dst[(3*crr_oi-2)..(3*crr_oi), .]
	num_zc = Jbar^2 * D[3, 3]
	VO_zc  = Vz[crr_oi]
	pen_zc = VO_zc - num_zc
	den_zc = VO_zc + err_zc
	lam_zc   = (VO_zc > 0 ? num_zc / VO_zc : .)
	erho2_zc = (den_zc > 0 ? VO_zc / den_zc : .)
	crr_zc   = (den_zc > 0 ? num_zc / den_zc : .)

	// --- Orthogonal decomposition (derivation I.2 / II.3) ---
	A     = Ast[(3*crr_oi-2)..(3*crr_oi), .]
	VO_o  = Vo[crr_oi]
	beta  = (A[3,3] > 0 ? Jbar + (A[1,3] + mupi*A[2,3]) / A[3,3] : Jbar)
	dbeta = beta - Jbar
	num_o = beta^2 * A[3,3]
	if (num_o > VO_o) num_o = VO_o           // Cauchy-Schwarz; numeric noise only
	den_o   = VO_o + err_o
	lam_o   = (VO_o > 0 ? num_o / VO_o : .)
	erho2_o = (den_o > 0 ? VO_o / den_o : .)
	crr_o   = (den_o > 0 ? num_o / den_o : .)

	// Slots 11, 12, 22, 25 (CRR_bc, lambda_bc, varC, num_bc) are reserved since
	// v1.6.0, when the deprecated biascorrect path was removed; they are missing.
	crr_bc = .
	lam_bc = .
	varC   = .
	num_bc = .

	// --- Per-effect detail for the wrapper's tables ---
	nuse = sum(crr_use)
	nerr = nuse - 1
	crr_lastcomps = J(nuse, 3, .)
	crr_lastcov   = J(nuse, 6, .)
	crr_lasterr   = J(nerr, 3, .)
	crr_lastnames = J(nuse, 1, "")
	crr_lasterrnm = J(nerr, 1, "")
	i = 0
	r = 0
	for (u = 1; u <= m; u++) {
		if (!crr_use[u]) continue
		i++
		D = Dst[(3*u-2)..(3*u), .]
		A = Ast[(3*u-2)..(3*u), .]
		crr_lastcomps[i, .] = (D[1,1], D[2,2], D[3,3])
		crr_lastcov[i, .]   = (A[1,1], A[2,2], A[3,3], A[1,2], A[1,3], A[2,3])
		crr_lastnames[i]    = crr_names[u]
		if (u == crr_oi) continue
		r++
		crr_lasterr[r, .] = (crr_div[u], Vz[u] / crr_div[u], Vo[u] / crr_div[u])
		crr_lasterrnm[r]  = crr_names[u]
	}

	return((crr_zc, Abar, lam_zc, erho2_zc, sigmae, ntrunc, ub, dbeta, crr_o,
	        lam_o, crr_bc, lam_bc, erho2_o, psdfix, beta, Jbar, mupi, VO_zc,
	        VO_o, err_zc, err_o, varC, num_zc, num_o, num_bc))
}

// Point estimate of the panel (standard mode).  pw = 1 uses person-weighted
// means (mean of within-object means).  Pushes the 25 core results to the
// Stata scalars named in scnames_str (same order as the core's layout), the
// zc component table to comps_name, the orth covariance table to cov_name,
// and the per-effect error table to err_name.
void mvgstudy::compute_crr(real scalar pw, real scalar sig_mode,
                           real scalar s1, real scalar s2, real scalar s3,
                           string scalar comps_name, string scalar cov_name,
                           string scalar err_name, string scalar scnames_str)
{
	real rowvector means
	real matrix    raw
	transmorphic   src

	if (pw) means = _pw_means(Y_data, Z_data[., crr_objcol])
	else    means = _mvg_colmeans(Y_data)
	src = (rows(aug_w) == 0 ? covcomps : orig_covcomps)
	raw = _crr_raw_stack(src, rows(P))
	_crr_push(raw, means, J(cols(Y_data), cols(Y_data), 0), sig_mode, s1, s2, s3, .,
	          comps_name, cov_name, err_name, scnames_str)
}

// Run the core once and push every result to Stata (shared by compute_crr
// and compute_crr_sr).
void mvgstudy::_crr_push(real matrix raw, real rowvector means, real matrix sm,
                         real scalar sig_mode, real scalar s1, real scalar s2,
                         real scalar s3, real scalar sr_rho,
                         string scalar comps_name, string scalar cov_name,
                         string scalar err_name, string scalar scnames_str)
{
	real rowvector   res
	string rowvector scn
	string matrix    rstripe, cstripe
	real scalar      q

	scn = tokens(scnames_str)
	res = _crr_core(raw, means, sm, sig_mode, s1, s2, s3, sr_rho)

	st_matrix(comps_name, crr_lastcomps)
	rstripe        = J(rows(crr_lastnames), 2, "")
	rstripe[., 2]  = crr_lastnames
	cstripe        = J(3, 2, "")
	cstripe[., 2]  = (varlist[crr_idx[1]] \ varlist[crr_idx[2]] \ varlist[crr_idx[3]])
	st_matrixrowstripe(comps_name, rstripe)
	st_matrixcolstripe(comps_name, cstripe)

	st_matrix(cov_name, crr_lastcov)
	cstripe        = J(6, 2, "")
	cstripe[., 2]  = ("var_A" \ "var_J" \ "var_pi" \ "cov_AJ" \ "cov_Api" \ "cov_Jpi")
	st_matrixrowstripe(cov_name, rstripe)
	st_matrixcolstripe(cov_name, cstripe)

	// A design with no error effect (every non-object facet fixed) has no
	// rows; push a 1x3 missing placeholder so the Stata matrix exists.
	st_matrix(err_name, (rows(crr_lasterr) > 0 ? crr_lasterr : J(1, 3, .)))
	if (rows(crr_lasterr) > 0) {
		rstripe        = J(rows(crr_lasterrnm), 2, "")
		rstripe[., 2]  = crr_lasterrnm
		cstripe        = J(3, 2, "")
		cstripe[., 2]  = ("divisor" \ "err_zc" \ "err_orth")
		st_matrixrowstripe(err_name, rstripe)
		st_matrixcolstripe(err_name, cstripe)
	}

	for (q = 1; q <= 25; q++) st_numscalar(scn[q], res[q])
}

// Person-weighted outcome means: mean over groups of within-group means,
// where groups are the levels of zcol (the object-of-measurement column of
// Z_data).  Equals mean(Y) exactly when every group has the same number of
// rows (balanced designs); differs under unbalance, where the grand mean
// overweights objects contributing more rows.
real rowvector mvgstudy::_pw_means(real matrix Y, real colvector zcol)
{
	real colvector uniq, sel
	real matrix    acc
	real scalar    u

	// v1.6.0: per outcome over its observed rows; objects without the outcome are
	// left out of that outcome's average (identical to 1.5.2 on complete data)
	uniq = uniqrows(zcol)
	acc  = J(rows(uniq), cols(Y), .)
	for (u = 1; u <= rows(uniq); u++) {
		sel = selectindex(zcol :== uniq[u])
		acc[u, .] = _mvg_colmeans(Y[sel, .])
	}
	return(_mvg_colmeans(acc))
}

// Column of Z_data holding the first facet of effects[1]; used by
// run_bootstrap to store per-replicate person-weighted means (mvcrr requires
// object() to be this facet when pwmeans is combined with bootstrap).
real scalar mvgstudy::_crr_obj_col()
{
	string scalar fac
	real scalar   fc

	fac = tokens(subinstr(subinstr(effects[1], "|", " "), "#", " "))[1]
	for (fc = 1; fc <= length(facets); fc++) {
		if (facets[fc] == fac) return(fc)
	}
	errprintf("mvcrr: object facet '%s' not found among design facets\n", fac)
	exit(198)
}

// Resolve the (A, J, prevalence) variable positions in this.varlist.
// Returns (ai, ji, pvi); errors out if any name is not found.
real rowvector mvgstudy::_crr_resolve_idx(string scalar avn,
                                           string scalar jvn,
                                           string scalar pvn)
{
	real scalar i, ai, ji, pvi

	ai  = 0
	ji  = 0
	pvi = 0
	for (i = 1; i <= length(varlist); i++) {
		if (varlist[i] == avn) ai  = i
		if (varlist[i] == jvn) ji  = i
		if (varlist[i] == pvn) pvi = i
	}
	if (ai == 0 | ji == 0 | pvi == 0) {
		errprintf("mvcrr: could not locate A/J/prevalence variables in the G-study varlist\n")
		exit(198)
	}
	return((ai, ji, pvi))
}

// Bootstrap BCa confidence intervals for the panel.  Propagates the stored
// G-study bootstrap/jackknife replicates (original-design component matrices
// in boot_store/jack_store plus per-replicate means) through _crr_core; the
// fix() augmentation is applied per replicate through aug_w.  Requires a
// prior mvgstudy run with the bootstrap option.  Pushes a 9 x 4 summary to
// table_name: rows crr_zc, dbeta, crr, Jbar, Abar, lambda_zc, lambda,
// erho2_zc, erho2_cov (v1.5.1 panel order); cols estimate, se, ci_lo, ci_hi.
void mvgstudy::run_crr_bootstrap(real scalar pw, real scalar sig_mode,
                                  real scalar s1, real scalar s2,
                                  real scalar s3, real scalar ci_alpha,
                                  string scalar table_name)
{
	real scalar      k, m_orig, b, j_p, q, n_jack, se, a, ei, nq, minb, minj
	real rowvector   th_full, res, ci, means_full, mrow, qidx
	real matrix      raw, bs, jk, summ, bmeans, jmeans, sm
	real colvector   bvals, jvals, jgrp
	string matrix    rstripe, cstripe
	string colvector rnames
	transmorphic     src

	if (missing(boot_B) | boot_B <= 0) {
		errprintf("mvcrr: bootstrap requires mvgstudy to have been run with the bootstrap option first\n")
		exit(198)
	}
	if (rows(boot_means) != boot_B | (pw & rows(boot_pwmeans) != boot_B)) {
		errprintf("mvcrr: per-rep means not found; rerun mvgstudy with the bootstrap option (this version)\n")
		exit(198)
	}

	k      = cols(Y_data)
	m_orig = rows(P)
	sm     = J(k, k, 0)
	qidx   = (1, 8, 9, 16, 2, 3, 10, 4, 13)
	nq     = length(qidx)

	if (pw) {
		bmeans     = boot_pwmeans
		jmeans     = jack_pwmeans
		means_full = _pw_means(Y_data, Z_data[., crr_objcol])
	}
	else {
		bmeans     = boot_means
		jmeans     = jack_means
		means_full = _mvg_colmeans(Y_data)
	}

	// Full-sample point estimates (theta-hat for BCa)
	src     = (rows(aug_w) == 0 ? covcomps : orig_covcomps)
	raw     = _crr_raw_stack(src, m_orig)
	res     = _crr_core(raw, means_full, sm, sig_mode, s1, s2, s3, .)
	th_full = res[qidx]

	n_jack = rows(asarray(jack_store, "emcp1"))

	// Bootstrap replicates (skipped reps stay missing)
	bs = J(boot_B, nq, .)
	for (b = 1; b <= boot_B; b++) {
		mrow = bmeans[b, .]
		if (missing(boot_means[b, 1]) | missing(mrow[1])) continue   // stored replicates (v1.6.0)
		raw = J(0, k, .)
		for (ei = 1; ei <= m_orig; ei++) {
			raw = raw \ rowshape(asarray(boot_store, "emcp" + strofreal(ei))[b, .], k)
		}
		res      = _crr_core(raw, mrow, sm, sig_mode, s1, s2, s3, .)
		bs[b, .] = res[qidx]
	}

	// Jackknife replicates (for BCa acceleration)
	jk = J(n_jack, nq, .)
	for (j_p = 1; j_p <= n_jack; j_p++) {
		mrow = jmeans[j_p, .]
		if (missing(jack_means[j_p, 1]) | missing(mrow[1])) continue
		raw = J(0, k, .)
		for (ei = 1; ei <= m_orig; ei++) {
			raw = raw \ rowshape(asarray(jack_store, "emcp" + strofreal(ei))[j_p, .], k)
		}
		res        = _crr_core(raw, mrow, sm, sig_mode, s1, s2, s3, .)
		jk[j_p, .] = res[qidx]
	}

	// BCa summary per quantity
	summ     = J(nq, 4, .)
	minb     = boot_B
	minj     = n_jack
	bca_nfb_ = 0
	for (q = 1; q <= nq; q++) {
		bvals = select(bs[., q], bs[., q] :< .)
		jvals = select(jk[., q], jk[., q] :< .)
		jgrp  = _jgrp(jk[., q])
		minb  = min((minb, rows(bvals)))
		minj  = min((minj, rows(jvals)))
		se = (rows(bvals) > 1 ? sqrt(variance(bvals)) : .)
		a  = (rows(jvals) >= 2 ? bca_acceleration(jvals, jgrp) : 0)
		if (rows(bvals) > 0 & !missing(th_full[q])) {
			ci = bca_ci(bvals, th_full[q], a, ci_alpha)
		}
		else {
			ci = (., .)
		}
		summ[q, .] = (th_full[q], se, ci)
	}

	st_matrix(table_name, summ)
	rstripe       = J(nq, 2, "")
	rnames        = ("crr_zc" \ "dbeta" \ "crr" \ "Jbar" \ "Abar" \ "lambda_zc" \
	                 "lambda" \ "erho2_zc" \ "erho2_cov")
	rstripe[., 2] = rnames
	cstripe       = J(4, 2, "")
	cstripe[., 2] = ("estimate" \ "se" \ "ci_lo" \ "ci_hi")
	st_matrixrowstripe(table_name, rstripe)
	st_matrixcolstripe(table_name, cstripe)
	_boot_notes("CRR", minb, boot_B, minj, n_jack)
}

// Single-replication mode (one-effect G study: one row per object, no lesson
// replication).  Reproduces the paper's person-only CRR with the panel:
//   - emcp1 is the across-object sample covariance matrix; it is
//     DISATTENUATED by subtracting the mean per-object sampling covariance
//     matrix (derivation I.6; structure validated by Simulation 4):
//       Var(A_p)  = nu0^2 * mean(1/n0_p)
//       Var(J_p)  = nu1^2 * mean(1/n1_p) + nu0^2 * mean(1/n0_p)
//       Cov(A,J)  = -nu0^2 * mean(1/n0_p)
//       Var(pi_p) = mean(pi_p*(1-pi_p)/(n0_p+n1_p))     (binomial)
//       Cov(A,pi) = Cov(J,pi) = 0
//     with n0/n1 = per-object gold-negative/-positive utterance counts read
//     from the dataset in memory (must match the estimation sample rows).
//   - the lesson side enters as D-study parameters inside the core:
//     sigma2_pi_LP = rho_lp * sigma2_pi (per path), lesson-level DCF = 0,
//     and sigma2_eps from the nu closed form.
// Pushes the same results as compute_crr plus the 1x3 mean sampling
// variances (sv_name) subtracted in the disattenuation.
void mvgstudy::compute_crr_sr(real scalar nu0, real scalar nu1,
                               real scalar nutt, real scalar rho_lp,
                               string scalar n0name, string scalar n1name,
                               string scalar comps_name, string scalar cov_name,
                               string scalar err_name, string scalar sv_name,
                               string scalar scnames_str)
{
	real rowvector   means
	real colvector   n0, n1, piv, oA, oJ, oP, oAJ
	real matrix      raw, sm
	real scalar      k, msvA, msvJ, msvP, ai, ji, pvi
	string matrix    svrstripe, cstripe

	means = _mvg_colmeans(Y_data)
	k     = cols(Y_data)
	ai    = crr_idx[1]
	ji    = crr_idx[2]
	pvi   = crr_idx[3]

	// Per-object counts, read from exactly the observations of the mvgstudy
	// estimation sample (v1.5.2, S27; the wrapper has checked that the data
	// in memory are unchanged since mvgstudy)
	if (rows(est_obs) != rows(Y_data) | max(est_obs) > st_nobs()) {
		errprintf("mvcrr: the mvgstudy estimation sample is not available in the data in memory; re-run mvgstudy\n")
		exit(459)
	}
	n0 = st_data(est_obs, n0name)
	n1 = st_data(est_obs, n1name)
	if (missing(n0) > 0 | missing(n1) > 0 | min(n0) <= 0 | min(n1) <= 0) {
		errprintf("mvcrr: n0var()/n1var() must be positive and nonmissing for every object\n")
		exit(198)
	}

	// Mean per-object sampling (co)variances (disattenuation corrections).
	// v1.6.0 (SPEC_16 §9): each term is averaged over the objects that enter that
	// element: one outcome's objects for a variance, objects with both outcomes for
	// the A,J covariance.  On complete data these are the 1.5.2 formulas.
	oA   = selectindex(Y_data[., ai]  :< .)
	oJ   = selectindex(Y_data[., ji]  :< .)
	oP   = selectindex(Y_data[., pvi] :< .)
	oAJ  = selectindex((Y_data[., ai] :< .) :& (Y_data[., ji] :< .))
	piv  = Y_data[oP, pvi]
	msvA = nu0 * mean(1 :/ n0[oA])
	msvJ = nu1 * mean(1 :/ n1[oJ]) + nu0 * mean(1 :/ n0[oJ])
	msvP = mean(piv :* (1 :- piv) :/ (n0[oP] + n1[oP]))
	sm   = J(k, k, 0)
	sm[ai,  ai]  = msvA
	sm[ji,  ji]  = msvJ
	sm[pvi, pvi] = msvP
	sm[ai,  ji]  = (rows(oAJ) ? -nu0 * mean(1 :/ n0[oAJ]) : 0)
	sm[ji,  ai]  = sm[ai, ji]

	raw = _crr_raw_stack(covcomps, 1)
	_crr_push(raw, means, sm, 2, nu0, nu1, nutt, rho_lp,
	          comps_name, cov_name, err_name, scnames_str)

	st_matrix(sv_name, (msvA, msvJ, msvP))
	svrstripe        = J(1, 2, "")
	svrstripe[1, 2]  = "sampvar"
	cstripe          = J(3, 2, "")
	cstripe[., 2]    = (varlist[ai] \ varlist[ji] \ varlist[pvi])
	st_matrixrowstripe(sv_name, svrstripe)
	st_matrixcolstripe(sv_name, cstripe)
}

end
