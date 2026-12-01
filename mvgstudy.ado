//----------------------------------------------------------------------------//
*! mvgstudy  version 1.6.0  01dec2026
*! v1.6.0: analogous TP terms for unbalanced designs; missing(listwise|pairwise).
*!  Requires Stata 19.  History: CHANGELOG.md.
//----------------------------------------------------------------------------//

program mvgstudy, rclass
	version 19
	// v1.5.2 (S38): results object c exists only after a successful run.  Up to
	// 1.5.1 a run that stopped with an error (e.g. input validation) left an
	// empty c, and mvdstudy/mvcrr then returned rc 0 with no results.
	capture mata mata drop c
	capture noisily _mvgstudy_run `0'
	if _rc {
		local rc = _rc
		capture mata mata drop c
		capture mata mata drop Y
		capture mata mata drop Z
		exit `rc'
	}
	return add
end

program _mvgstudy_run, rclass
	version 19
	syntax anything [if] [in] [, Bootstrap REPs(integer 1000) CI_level(integer 95) SEED(string) BOOTunit(string) MISSing(string)]

	// v1.6.0: missing-data rule (SPEC_16 §1)
	local missing = strlower(strtrim(`"`missing'"'))
	if `"`missing'"' == "" local missing "listwise"
	else if strpos("listwise", `"`missing'"') == 1 local missing "listwise"
	else if strpos("pairwise", `"`missing'"') == 1 local missing "pairwise"
	else {
		di as error "mvgstudy: missing() must be listwise or pairwise"
		exit 198
	}

	marksample touse
	tempname facetlevels df_mat P_mat _cp_slvd _mind _ndup _npair _pmeth _dfo _npsd

	//---//
	// Validate input
	//---//
	if !regexm(`"`anything'"', "\(.*=.*\)") {
		di as error "mvgstudy: invalid syntax -- expected (varlist = termlist)"
		exit 198
	}

	//---//
	// Set up
	// c persists after this program exits so that mvdstudy can access it.
	// Run "mata drop c" manually when all d-studies are complete.
	//---//
	mata c = mvgstudy()
	_mvg_parse_equation `anything'
	local tempvarlist `r(vars)'
	local effects `r(effects)'
	mata _mvg_check_terms(tokens(st_local("effects")))
	mata expand_if_residual()
	mata st_local("effects",invtokens(c.sortbylength(tokens(st_local("effects")),0)))
	mata _mvg_check_design(tokens(st_local("effects")))
	foreach var of varlist `tempvarlist' {
		local varlist : list varlist | var
	}

	mata st_local("facets", invtokens(uniqrows(tokens(subinstr(subinstr(invtokens(st_local("effects")),"|"," "), "#"," "))')'))

	//---//
	// Estimation sample: rows with a missing outcome (listwise) or with every
	// outcome missing (pairwise, v1.6.0) are excluded before facet levels,
	// balance and codes are determined (v1.5.2)
	//---//
	qui count if `touse'
	local _n_ifin = r(N)
	if "`missing'" == "listwise" {
		markout `touse' `varlist'
	}
	else {
		tempvar _nmiss
		qui egen `_nmiss' = rowmiss(`varlist') if `touse'
		local _k : word count `varlist'
		qui replace `touse' = 0 if `_nmiss' == `_k'
	}
	qui count if `touse'
	local _n_est = r(N)
	if `_n_est' == 0 {
		di as error "mvgstudy: no observations"
		exit 2000
	}
	local _n_excl = `_n_ifin' - `_n_est'
	if "`missing'" == "pairwise" {
		foreach v of local varlist {
			qui count if `touse' & !missing(`v')
			if r(N) == 0 {
				di as error "mvgstudy: outcome `v' has no observations in the estimation sample"
				exit 2000
			}
		}
	}

	// Facet variables: numeric and nonmissing in the estimation sample
	foreach facet of local facets {
		capture confirm variable `facet', exact
		if _rc {
			di as error "mvgstudy: facet '`facet'' is not a variable in the dataset"
			exit 111
		}
		capture confirm numeric variable `facet', exact
		if _rc {
			di as error "mvgstudy: facet variable `facet' is a string variable; facets must be numeric (see {help encode})"
			exit 109
		}
		qui count if `touse' & missing(`facet')
		if r(N) > 0 {
			di as error "mvgstudy: facet variable `facet' has `r(N)' missing value(s) in the estimation sample"
			exit 416
		}
	}
	if `_n_excl' > 0 {
		if "`missing'" == "listwise" {
			di as text "(note: `_n_excl' observation(s) excluded because of missing values in the outcome variables)"
		}
		else {
			di as text "(note: `_n_excl' observation(s) excluded because all outcome variables are missing)"
		}
	}

	foreach facet of local facets {
		qui levelsof `facet' if `touse' == 1
		matrix `facetlevels' = (nullmat(`facetlevels') \ `r(r)')
	}
	//---//
	// Direct SSCP computation
	//---//
	mata Y = st_data(., tokens(st_local("varlist")), "`touse'")
	mata Z = st_data(., tokens(st_local("facets")), "`touse'")
	// One observation per cell of the facet variables (v1.5.2)
	mata st_numscalar("`_ndup'", rows(Z) - rows(uniqrows(Z)))
	if scalar(`_ndup') > 0 {
		capture mata mata drop Y Z
		di as error "mvgstudy: `=scalar(`_ndup')' observation(s) repeat a combination of the facet variables (`facets');"
		di as error "  each cell may appear only once (replicates within cells are not supported)"
		exit 459
	}
	mata c.missing_rule = st_local("missing")
	mata c.init_inputs_direct(Y, Z, tokens(st_local("effects")), tokens(st_local("facets")), tokens(st_local("varlist")), st_matrix("`facetlevels'"))
	mata c.est_Z = Z
	mata mata drop Y Z
	// Estimation sample and data signature, read by mvcrr single-replication
	// mode to take per-object counts from exactly these rows (v1.5.2)
	mata c.est_obs = selectindex(st_data(., "`touse'"))
	qui _datasignature `varlist' `facets', fast
	mata c.est_sig = st_global("r(datasignature)")
	mata c.est_sigvars = "`varlist' `facets'"
	mata c.est_facvars = tokens("`facets'")

	//---//
	// Mata mvgstudy main routine
	//---//
	mata c.mvgstudy_main_routine()
	// v1.5.2 (S35): components go to tempnames, so user matrices named emcp# are not overwritten
	local lengtheffectlist : list sizeof local(effects)
	forvalues i = 1/`lengtheffectlist' {
		tempname _em`i'
		mata st_matrix("`_em`i''", asarray(c.covcomps, "emcp`i'"))
	}
	mata st_matrix("`df_mat'",c.df)
	mata st_matrix("`P_mat'",c.P)
	mata st_matrix("`_npair'", c.n_pair)
	mata st_matrix("`_pmeth'", c.pair_method)
	mata st_numscalar("`_npsd'", c.npsd)
	mata st_local("_method", c.method_)
	if "`missing'" == "pairwise" mata st_matrix("`_dfo'", c.df_outcome)

	//---//
	// Results
	//---//
	foreach x of local varlist {
		local name "`x'"
		local names `" `names' "`name'" "'
	}
	local _neg_warn 0
	forvalues i = 1/`lengtheffectlist' {
		matrix rownames `_em`i'' = `names'
		matrix colnames `_em`i'' = `names'
		matlist `_em`i'' , twidth(20) title("`:word `i' of `effects'' Component")
		// Check for negatives before return matrix clears the local copy
		mata: st_numscalar("`_mind'", min(diagonal(st_matrix("`_em`i''"))))
		if scalar(`_mind') < 0 local _neg_warn 1
		return matrix emcp`i' = `_em`i''
	}
	if `_neg_warn' {
		di as text "(note: one or more variance component estimates are negative;" ///
		           " this is expected for near-zero components in unbalanced designs;" ///
		           " see Brennan 2001, Ch. 3)"
	}
	// v1.6.0 (SPEC_16 §6)
	if scalar(`_npsd') > 0 {
		di as text "(note: `=scalar(`_npsd')' component matrix/matrices are not positive semidefinite;" ///
		           " this is expected for near-zero components and under pairwise estimation)"
	}

	return matrix P = `P_mat'
	return matrix df = `df_mat'
	// v1.6.0 (SPEC_16 §5)
	matrix rownames `_npair' = `names'
	matrix colnames `_npair' = `names'
	matrix rownames `_pmeth' = `names'
	matrix colnames `_pmeth' = `names'
	return matrix n_pair = `_npair'
	return matrix pair_method = `_pmeth'
	if "`missing'" == "pairwise" {
		matrix colnames `_dfo' = `names'
		return matrix df_outcome = `_dfo'
	}
	return scalar N = `_n_est'
	return scalar npsd = scalar(`_npsd')
	return local missing `missing'
	return local method `_method'
	return local varlist `varlist'
	return local effects `effects'
	mata: st_numscalar("`_cp_slvd'", c.cp_solved)
	return scalar cp_solved = `_cp_slvd'

	//---//
	// Phase 10a: Bootstrap CIs (opt-in)
	//---//
	if ("`bootstrap'" != "") {
		// Validate scalar options
		if (`reps' < 1) {
			di as error "mvgstudy: reps() must be >= 1"
			exit 198
		}
		if (`ci_level' <= 0 | `ci_level' >= 100) {
			di as error "mvgstudy: ci_level() must be between 1 and 99"
			exit 198
		}
		if ("`seed'" != "") {
			confirm integer number `seed'
			set seed `seed'
		}

		// Resolve bootunit: default to first single-facet effect (object of measurement)
		if ("`bootunit'" == "") {
			mata st_local("bootunit", tokens(subinstr(subinstr(c.effects[1], "|", " "), "#", " "))[1])
		}
		// v1.5.2 (S41): a facet may be named only once
		local bu_dups : list dups bootunit
		if "`bu_dups'" != "" {
			di as error "mvgstudy: bootunit() names a facet more than once: `bootunit'"
			exit 198
		}
		// Validate: every bootunit facet must be a design facet
		foreach bu_fac of local bootunit {
			if !`:list bu_fac in facets' {
				di as error "mvgstudy: bootunit facet '`bu_fac'' is not in the design facets (`facets')"
				exit 198
			}
		}

		local ci_alpha = (100 - `ci_level') / 100
		di as text _newline "Running bootstrap (B=`reps', boot-`bootunit', `ci_level'% BCa CIs)..."
		mata c.run_bootstrap(`reps', `ci_alpha', tokens("`bootunit'"))
		di as text "Bootstrap complete."

		// Display and return bootstrap tables
		forvalues i = 1/`lengtheffectlist' {
			local effname   : word `i' of `effects'
			// Sanitize effect name for use as Stata matrix name (# and | not allowed)
			local effname_c = subinstr(subinstr("`effname'", "#", "_", .), "|", "_", .)
			// Stata names have at most 32 characters: fall back to the effect
			// index when emcp_table_<effect> would be longer (v1.5.2)
			local rname "emcp_table_`effname_c'"
			if strlen("`rname'") > 32 local rname "emcp_table_`i'"
			tempname _btab`i'
			mata c.push_boot_r_matrix("emcp`i'", "`_btab`i''", `ci_alpha')
			di as text _newline "Bootstrap Summary: `effname' Component (`ci_level'% BCa CI)"
			if "`rname'" == "emcp_table_`i'" di as text "(returned as r(`rname'): effect name too long for a Stata name)"
			matlist `_btab`i'', twidth(20) format(%9.4f)
			return matrix `rname' = `_btab`i''
		}
	}

end
