%% CSP_EDFIG6D_POPULATION_EV_ONSET_VS_KINEMATICS (formerly script56_global_model_kinematic_onset_by_task.m) -- Population EV, kinematics vs onset (fig06s1a layout), points coloured by task (Runway / Ladder)
%
% DATA SOURCE
%   manuscript_figures/figures/edfig6_global_joint_ev_summary.tsv (same file
%   script22 uses to reproduce the all-lag panel: Spearman r = 0.84,
%   p = 0.000652, n = 13). The zero-lag and optimal-lag columns are read from the
%   same table; their titles should match the pipeline figure (0.46 / 0.85).
%
% The three optimal-lag panel is kept so the figure is identical to the pipeline
% one apart from colour; delete that panel by hand if the optimal-lag model is
% dropped from the manuscript.
%
% OUTPUTS (figures/)
%   edfig6da_global_model_kinematic_onset_by_task.pdf/.png
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
style = csp_figure_style();

%% pair onset vs kinematics EV by dataset_id
T = readtable(fullfile(figDir, 'edfig6_global_joint_ev_summary.tsv'), ...
    'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');
onsetRows = T(T.model == "onset", :);
kinRows = T(T.model == "kinematics", :);
[sharedIds, oi, ki] = intersect(onsetRows.dataset_id, kinRows.dataset_id, 'stable');
isLadder = onsetRows.condition(oi) == "ladder";

lagCols = {'zero_lag_ev_percent', 'optimal_lag_ev_percent', 'all_lag_ev_percent'};
panelTitles = {'Zero-lag', 'Optimal-lag', 'All-lag'};
runwayColor = [0.30 0.45 0.70];
ladderColor = [0.85 0.33 0.10];

%% draw: one panel per lag model
fig = csp_new_figure(style, 'Global-model PLS2 EV: kinematics vs onset, by task', 'double', 0.4);
tl = tiledlayout(fig, 1, numel(lagCols), 'Padding', 'compact', 'TileSpacing', 'compact');
for i = 1:numel(lagCols)
    onsetEv = onsetRows.(lagCols{i})(oi);
    kinEv = kinRows.(lagCols{i})(ki);
    n = numel(sharedIds);

    ax = nexttile(tl, i);
    hold(ax, 'on');
    hR = scatter(ax, kinEv(~isLadder), onsetEv(~isLadder), 32, runwayColor, 'filled', 'MarkerFaceAlpha', 0.8);
    hL = scatter(ax, kinEv(isLadder), onsetEv(isLadder), 32, ladderColor, 'filled', 'MarkerFaceAlpha', 0.8);

    % correlation pooled over both tasks, as in the pipeline figure
    [r, pValue] = corr(kinEv, onsetEv, 'Type', 'Spearman', 'rows', 'complete');
    fprintf('%s: Spearman r = %.3f, p = %.3g, n = %d\n', panelTitles{i}, r, pValue, n);

    xlabel(ax, 'Kinematics PLS mean EV (%)');
    if i == 1
        ylabel(ax, 'Onset PLS mean EV (%)');
    end
    title(ax, sprintf('%s\nSpearman r = %.2f, p = %.3g,\nn = %d', panelTitles{i}, r, pValue, n), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
    axis(ax, 'square'); box(ax, 'off');
    if i == numel(lagCols)
        legend(ax, [hR hL], {'Runway', 'Ladder'}, 'Location', 'southeast', 'Box', 'off');
    end
end

outPdf = fullfile(figDir, 'edfig6da_global_model_kinematic_onset_by_task.pdf');
exportgraphics(fig, outPdf, 'ContentType', 'vector', 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPdf);
outPng = fullfile(figDir, 'edfig6da_global_model_kinematic_onset_by_task.png');
exportgraphics(fig, outPng, 'Resolution', 200, 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPng);
close(fig);
