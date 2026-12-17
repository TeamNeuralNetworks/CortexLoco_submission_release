%% CSP_RUN_PSTH_PLS_COMPARE Compute, persist, and optionally draw the comparison.
%
%   c = csp_run_psth_pls_compare(pls, psth)
%   c = csp_run_psth_pls_compare(pls, psth, 'save', false, 'render', true)
%   c = csp_run_psth_pls_compare(pls, psth, 'pls_correction', 'raw')
%
% The input parameter hashes are part of this artifact's own parameter hash, so
% a comparison can always be traced to the exact PLS and PSTH runs it joined.
%
% 'pls_correction' default is 'auto': legacy_cleanup_v2 PSTH's own significance
% decision (see csp_run_psth_cleanup_v2_compat.m) carries no multiple-comparison
% correction across neurons, so comparing it against a max-stat-FWER-corrected
% PLS side judges PLS by a stricter standard than PSTH is held to; 'auto' picks
% 'raw' for that pathway and 'fwer' for modern PSTH (whose own significance IS
% FWER-corrected), so the two sides are always compared on the same footing
% without the caller having to know or repeat which PSTH mode produced
% psthResults. Pass 'fwer' or 'raw' explicitly to override.
%
% Author: Charlotte Bichara, Antoine Valera

function [comparison, longTable] = csp_run_psth_pls_compare(plsResults, psthResults, varargin)
    opts = csp_parse_options(struct('alpha', 0.05, 'pls_correction', 'auto', ...
        'save', true, 'render', false), 'csp_run_psth_pls_compare', varargin);
    plsCorrection = local_resolve_correction(opts.pls_correction, psthResults);

    [comparison, longTable] = csp_compare_psth_pls( ...
        plsResults, psthResults, 'alpha', opts.alpha, 'pls_correction', plsCorrection);

    params = struct('alpha', opts.alpha, 'pls_correction', plsCorrection, ...
        'pls_params_id', plsResults.provenance.params_id, ...
        'psth_params_id', psthResults.provenance.params_id);
    comparison.provenance = csp_provenance('inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'psth_pls_compare'));
    comparison.provenance.dataset_id = comparison.dataset_id;
    comparison.provenance.dataset_provenance = plsResults.provenance.dataset_provenance;
    comparison.provenance.pls = plsResults.provenance;
    comparison.provenance.psth = psthResults.provenance;

    if opts.save
        csp_write_results('psth_pls_compare', comparison, longTable);
    end
    if opts.render
        csp_show(comparison);
    end
end

%% LOCAL_RESOLVE_CORRECTION 'auto' picks 'raw' for legacy_cleanup_v2 PSTH, 'fwer' otherwise.
function correction = local_resolve_correction(requested, psthResults)
    if ~strcmp(requested, 'auto')
        correction = validatestring(requested, {'fwer', 'raw'});
        return
    end
    if isfield(psthResults, 'psth_mode') && strcmp(psthResults.psth_mode, 'legacy_cleanup_v2')
        correction = 'raw';
    else
        correction = 'fwer';
    end
end
