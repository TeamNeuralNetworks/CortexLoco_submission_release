%% CSP_EDFIG6C_POPULATION_EV_ONSET (formerly script20_pls_onset_population_ev_global_by_animal.m) -- PLS-onset population models per animal: GLOBAL (joint) EV, not per-event
%
% Kept split by condition (runway | ladder), matching every other group-level
% PLS-onset comparison in this project: pooling the two tasks into one set of
% points would silently average over the runway/ladder difference that is
% the whole point of this manuscript section.
%
% DATA SOURCE
%   <onset_run>/tables/global_model_summary.tsv, behaviour_set=='onset',
%   model_family=='PLS2', mean_ev_percent column (one row per dataset x
%   lag_model).
%   <onset_run> = 20260928_111107_onset_n2000 -- the current onset batch
%   (psth_mode=legacy_cleanup_v2 per manifest.txt, git_dirty=0), which
%   replaced the 20260925_005720_onset_n2000 run this section previously
%   pointed at (which itself replaced the 20260910 run this session's earlier
%   scripts, e.g. script15, pointed at); neither older run folder exists on
%   disk any more.
%
% Numbered 20 (not 19) to avoid colliding with a script19 requested in a
% parallel window in the same session.
%
% OUTPUTS (figures/)
%   edfig6c_onseta_pls_onset_population_ev_global_by_animal.png/.pdf
%   edfig6c_onset_population_ev_global_summary.tsv   per-dataset table (durable numeric record)
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

p = csp_paths();
onsetRun = fullfile(char(p.runsRoot), '20260928_111107_onset_n2000');
if ~isfolder(onsetRun)
    error('csp_edfig6c_population_ev_onset:noOnsetRun', ...
        'Expected onset run not found: %s', onsetRun);
end

%% ===================================================================
%% load global_model_summary.tsv and pivot to dataset x model_class
%% ===================================================================
gm = readtable(fullfile(onsetRun, 'tables', 'global_model_summary.tsv'), ...
    'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');
gm = gm(gm.behaviour_set == "onset" & gm.model_family == "PLS2", :);

models = ["zero_lag", "optimal_lag", "all_lag"];
modelNames = {'Zero lag', 'Optimal lag', 'All lag'};
conditions = ["runway", "ladder"];

%% one struct per condition: dataset_id list + nDatasets x 3 EV matrix
condData = struct();
for c = 1:numel(conditions)
    cond = conditions(c);
    gc = gm(gm.condition == cond, :);
    datasetIds = unique(gc.dataset_id, 'stable');
    M = nan(numel(datasetIds), numel(models));
    for d = 1:numel(datasetIds)
        for m = 1:numel(models)
            idx = find(gc.dataset_id == datasetIds(d) & gc.lag_model == models(m), 1);
            if ~isempty(idx); M(d, m) = gc.mean_ev_percent(idx); end
        end
    end
    condData.(cond).dataset_ids = datasetIds;
    condData.(cond).ev = M;
end

%% durable per-dataset summary table (persist the full data, not just the figure)
rows = cell(numel(conditions), 1);
for c = 1:numel(conditions)
    cond = conditions(c);
    ds = condData.(cond).dataset_ids;
    M = condData.(cond).ev;
    rows{c} = table(repmat(cond, numel(ds), 1), ds, M(:,1), M(:,2), M(:,3), ...
        'VariableNames', {'condition', 'dataset_id', 'zero_lag_ev_percent', ...
        'optimal_lag_ev_percent', 'all_lag_ev_percent'});
end
summaryT = vertcat(rows{:});
outTsv = fullfile(figDir, 'edfig6c_onset_population_ev_global_summary.tsv');
writetable(summaryT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outTsv);
disp(summaryT);

%% ===================================================================
%% FIGURE 20a: global (joint) EV per animal, 3 models, split runway | ladder
%% ===================================================================
style = csp_figure_style();
fh = csp_new_figure(style, 'PLS-onset population EV, global (joint), by animal', 'double', 0.45);
tiledlayout(fh, 1, numel(conditions), 'Padding', 'compact', 'TileSpacing', 'compact');

%% shared y-limit across both panels
allEv = [condData.(conditions(1)).ev(:); condData.(conditions(2)).ev(:)];
allEv = allEv(isfinite(allEv));
yLim = [min([allEv; 0]), max([allEv; 5])];
pad = max(1, 0.08 * diff(yLim));
yLim = yLim + [-pad, pad];

condColor = [0.30 0.45 0.70; 0.85 0.33 0.10];   % runway, ladder

for c = 1:numel(conditions)
    cond = conditions(c);
    M = condData.(cond).ev;
    nDatasets = size(M, 1);

    ax = nexttile;
    hold(ax, 'on');
    yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);

    for m = 1:numel(models)
        v = M(:, m);
        jitter = (rand(nDatasets, 1) - 0.5) * 0.3;
        plot(ax, m + jitter, v, 'o', 'MarkerSize', style.marker_size, ...
            'MarkerFaceColor', condColor(c, :), 'MarkerEdgeColor', 'none');
        q = prctile(v(isfinite(v)), [25 50 75]);
        if numel(q) == 3
            plot(ax, [m m], q([1 3]), 'k-', 'LineWidth', 1.2);
            plot(ax, m + [-0.22 0.22], [q(2) q(2)], 'k-', 'LineWidth', 1.6);
        end
    end

    set(ax, 'XTick', 1:numel(models), 'XTickLabel', modelNames, ...
        'XTickLabelRotation', 45, 'FontSize', style.font_size, 'TickLabelInterpreter', 'none');
    xlim(ax, [0.4, numel(models) + 0.6]);
    ylim(ax, yLim);
    if c == 1
        ylabel(ax, 'Held-out EV (%), global (joint across events)');
    else
        set(ax, 'YTickLabel', []);
    end
    title(ax, sprintf('%s (n = %d)%s', local_capitalize(cond), nDatasets, local_friedman(M)), ...
        'FontSize', style.title_font_size);
    box(ax, 'off');
end

sgtitle(fh, sprintf('%d + %d datasets, one point per dataset (bars = median and IQR)', ...
    size(condData.(conditions(1)).ev, 1), size(condData.(conditions(2)).ev, 1)), ...
    'FontSize', style.title_font_size);

outPathPng = fullfile(figDir, 'edfig6c_onseta_pls_onset_population_ev_global_by_animal.png');
local_safe_export(fh, outPathPng, 'Resolution', 200);
outPathPdf = fullfile(figDir, 'edfig6c_onseta_pls_onset_population_ev_global_by_animal.pdf');
local_safe_export(fh, outPathPdf, 'ContentType', 'vector');
close(fh);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_CAPITALIZE First letter uppercase, rest unchanged (for panel titles from lowercase condition tags).
function s = local_capitalize(txt)
    s = char(txt);
    if ~isempty(s); s(1) = upper(s(1)); end
end

%% LOCAL_FRIEDMAN Friedman test across the 3 model classes, blocked (paired) by dataset -- same test/caveat as csp_fig_group_ev's own local_friedman, just across models instead of behaviours.
function txt = local_friedman(M)
    txt = '';
    complete = M(all(isfinite(M), 2), :);
    if size(complete, 1) < 3 || size(complete, 2) < 2
        txt = sprintf('\\newline(n = %d, too few for a test)', size(complete, 1));
        return
    end
    try
        pVal = friedman(complete, 1, 'off');
        txt = sprintf('\\newlineFriedman p = %.3f (n = %d)', pVal, size(complete, 1));
    catch
        txt = '';
    end
end

%% LOCAL_SAFE_EXPORT exportgraphics that warns instead of aborting the whole script on a locked file.
function local_safe_export(figHandle, outPath, varargin)
    try
        exportgraphics(figHandle, outPath, varargin{:});
        fprintf('Saved: %s\n', outPath);
    catch err
        warning('local_safe_export:writeFailed', ...
            'Could not write %s (%s) -- likely open in another program; skipped.', outPath, err.message);
    end
end
