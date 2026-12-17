function paths = csp_regenerate_readme_figures(varargin)
%CSP_REGENERATE_README_FIGURES Recompute and export the README screenshots.
%
%   paths = csp_regenerate_readme_figures()
%   paths = csp_regenerate_readme_figures('n_shuffle', 200)
%
% Mouse 0023 session 01 is Runway-only in the registry. Its corresponding
% single-example Ladder recording is therefore m0023_s03_ladder.

opts = csp_parse_options(struct( ...
    'dataset', 'm0023_s03_ladder', ...
    'n_shuffle', 20, ...
    'recompute', true), ...
    'csp_regenerate_readme_figures', varargin);

datasetId = char(opts.dataset);
if opts.recompute
    % Explicit 'legacy_psth', false: README screenshots must reflect the
    % modern pipeline regardless of what csp_demo_all defaults to.
    csp_demo_all('datasets', datasetId, ...
        'analyses', {'psth','pls','psth_pls_compare'}, ...
        'n_shuffle', opts.n_shuffle, 'legacy_psth', false, 'render', false);
end

plsParams = csp_params_pls('n_shuffle', opts.n_shuffle);
psthParams = csp_params_psth('n_shuffle', opts.n_shuffle);
psthId = csp_params_id(psthParams, 'psth');
plsId = csp_params_id(plsParams, 'pls');
comparisonParams = struct('alpha', 0.05, ...
    'pls_params_id', plsId, 'psth_params_id', psthId);
comparisonId = csp_params_id(comparisonParams, 'psth_pls_compare');
paramsIds = struct('pls', plsId, 'psth', psthId, ...
    'psth_pls_compare', comparisonId);

p = csp_paths();
assetRoot = fullfile(p.projectRoot, 'docs', 'assets', 'readme');
previousFiguresRoot = getenv('CSP_FIGURES_ROOT');
setenv('CSP_FIGURES_ROOT', assetRoot);
clear csp_paths
restorePaths = onCleanup(@() local_restore_root(previousFiguresRoot));

paths = csp_make_all_figures( ...
    'datasets', datasetId, ...
    'only', {'fig05s3a_pls_population_ev','fig03g_psth_lag_heatmap', ...
             'fig05b_psth_pls_comparison'}, ...
    'params_id', paramsIds, ...
    'formats', {'png'}, ...
    'close', true);
end

function local_restore_root(figuresRoot)
setenv('CSP_FIGURES_ROOT', figuresRoot);
clear csp_paths
end
