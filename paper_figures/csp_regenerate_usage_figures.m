function paths = csp_regenerate_usage_figures(varargin)
%CSP_REGENERATE_USAGE_FIGURES Rebuild every visual example in docs/USAGE.md.
%
%   paths = csp_regenerate_usage_figures()
%   paths = csp_regenerate_usage_figures('n_shuffle', 200)
%   paths = csp_regenerate_usage_figures('recompute', false)
%
% Single-recording examples use m0023_s03_ladder. Mouse 0023 session 01 is
% Runway-only; there is no m0023_s01_ladder in the recording registry.

opts = csp_parse_options(struct( ...
    'dataset', 'm0023_s03_ladder', ...
    'n_shuffle', 20, ...
    'recompute', true), ...
    'csp_regenerate_usage_figures', varargin);
datasetId = char(opts.dataset);
style = csp_figure_style('resolution_dpi', 180);

p = csp_paths();
assetRoot = fullfile(p.projectRoot, 'docs', 'assets', 'usage');
previousFiguresRoot = getenv('CSP_FIGURES_ROOT');
setenv('CSP_FIGURES_ROOT', assetRoot);
clear csp_paths
restorePaths = onCleanup(@() local_restore_root(previousFiguresRoot));

paths = {};
beh = csp_behaviour(datasetId, ...
    {'left_foot_x_norm','right_foot_x_norm','R swing','L swing'});
paths{end+1} = local_export(csp_plot_behaviour(beh), ...
    'behaviour_channels', datasetId, style);
paths{end+1} = local_export(csp_plot_stick_diagram(datasetId, ...
    'crossing', 1, 'legs', 'right', 'view', 'xz'), ...
    'stick_diagram', datasetId, style);
paths{end+1} = local_export(csp_plot_raster(datasetId, ...
    'show_rate', true, 'events', true, 'max_neurons', 15, 'xlim', [0 15]), ...
    'spike_raster', datasetId, style);
paths{end+1} = local_export(csp_plot_steps(datasetId, 'xlim', [0 15]), ...
    'step_detection', datasetId, style);
[boundaryFig, ~] = csp_plot_boundary_diagnostic(datasetId, 'segments', 1:3);
paths{end+1} = local_export(boundaryFig, ...
    'segment_boundaries', datasetId, style);

psthParams = csp_params_psth('n_shuffle', opts.n_shuffle);
plsParams = csp_params_pls('n_shuffle', opts.n_shuffle);
kernelParams = csp_params_event_kernel('n_shuffle', 0);
kinematicParams = csp_params_pls('behaviour_spec', local_kinematic_spec(), ...
    'smooth_behaviour', false, 'n_shuffle', opts.n_shuffle);

psth = local_get_or_run('psth', datasetId, psthParams, opts.recompute, ...
    @() csp_run_psth(datasetId, 'params', psthParams, 'save', true));
pls = local_get_or_run('pls', datasetId, plsParams, opts.recompute, ...
    @() csp_run_pls(datasetId, 'params', plsParams, 'save', true));
kernel = local_get_or_run('event_kernel', datasetId, kernelParams, opts.recompute, ...
    @() csp_run_event_kernel(datasetId, 'params', kernelParams, 'save', true));
kinematic = local_get_or_run('pls', datasetId, kinematicParams, opts.recompute, ...
    @() csp_run_pls(datasetId, 'params', kinematicParams, 'save', true));
comparison = csp_compare_psth_pls(pls, psth);

paths{end+1} = local_export(csp_fig_psth_heatmap(psth, style), ...
    'psth_heatmap', datasetId, style);
paths{end+1} = local_export(csp_fig_psth_peak_grid(psth, style), ...
    'psth_peak_grid', datasetId, style);
paths{end+1} = local_export(csp_fig_psth_lag_structure(psth, style), ...
    'psth_lag_structure', datasetId, style);
paths{end+1} = local_export(csp_fig_population_ev(pls, style), ...
    'pls_population_ev', datasetId, style);
paths{end+1} = local_export(csp_fig_lag_heatmap(pls, style), ...
    'pls_lag_heatmap', datasetId, style);
paths{end+1} = local_export(csp_fig_kernel_partition(kernel, style), ...
    'kernel_partition', datasetId, style);
paths{end+1} = local_export(csp_fig_kernel_shapes(kernel, style), ...
    'kernel_shapes', datasetId, style);
paths{end+1} = local_export(csp_fig_kernel_traces(kernel, style), ...
    'kernel_traces', datasetId, style);
paths{end+1} = local_export(csp_fig_psth_pls_compare(comparison, style), ...
    'psth_pls_compare', datasetId, style);
paths{end+1} = local_export(csp_fig_population_ev(kinematic, style), ...
    'kinematic_population_ev', datasetId, style);

pairIds = {'m0041_s02_runway','m0041_s02_ladder'};
A = local_get_or_run('pls', pairIds{1}, plsParams, opts.recompute, ...
    @() csp_run_pls(pairIds{1}, 'params', plsParams, 'save', true));
B = local_get_or_run('pls', pairIds{2}, plsParams, opts.recompute, ...
    @() csp_run_pls(pairIds{2}, 'params', plsParams, 'save', true));
taskComparison = csp_compare_datasets({A, B}, 'correction', 'raw');
paths{end+1} = local_export(csp_fig_dataset_compare(taskComparison, style), ...
    'cross_task_comparison', 'm0041_s02', style);

fprintf('csp_regenerate_usage_figures: wrote %d PNGs under %s\n', ...
    numel(paths), assetRoot);
end

function path = local_export(fig, name, subdir, style)
path = csp_save_figure(fig, name, 'subdir', subdir, ...
    'style', style, 'formats', {'png'});
close(fig);
end

function results = local_load(analysis, datasetId, params)
p = csp_paths();
paramsId = csp_params_id(params, analysis);
path = fullfile(p.resultsRoot, analysis, datasetId, paramsId, 'results.mat');
results = csp_load_artifact(path, csp_results_schema(analysis));
end

function results = local_get_or_run(analysis, datasetId, params, force, runFn)
p = csp_paths();
paramsId = csp_params_id(params, analysis);
path = fullfile(p.resultsRoot, analysis, datasetId, paramsId, 'results.mat');
if force || ~isfile(path)
    results = runFn();
else
    results = local_load(analysis, datasetId, params);
end
end

function spec = local_kinematic_spec()
% Same 6-target bilateral hindlimb joint-angle preset as
% csp_run_analysis_set.m's local_kinematics_behaviour_spec -- kept as its own
% copy here since this script only regenerates one docs example figure and
% doesn't otherwise depend on paper_figures/csp_run_analysis_set.m.
spec = {'right_ankle_*[angle]','right_knee_*[angle]','right_hip_*[angle]', ...
    'left_ankle_*[angle]','left_knee_*[angle]','left_hip_*[angle]'};
end

function local_restore_root(figuresRoot)
setenv('CSP_FIGURES_ROOT', figuresRoot);
clear csp_paths
end
