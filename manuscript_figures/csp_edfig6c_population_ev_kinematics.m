%% CSP_EDFIG6C_POPULATION_EV_KINEMATICS (formerly script53_pls_kinematics_population_ev_global_runway_vs_ladder.m) -- PLS-kinematics population models: GLOBAL (joint) EV per dataset, Runway and Ladder on ONE panel, with Runway-vs-Ladder statistics
%
% DATA SOURCE
%   edfig6_global_joint_ev_summary.tsv (model == 'kinematics'), which reads the
%   current kinematics run's global_model_summary.tsv (see csp_edfig6_population_ev_table's header for
%   the run). Same file script23/csp_edfig6e_population_ev_vs_n_predictors use for the population EV.
%
% STATISTICS
%   (a) Lag effect within each task: Friedman across the 3 lag classes, blocked
%       by dataset (same test as csp_edfig6c_population_ev_onset / csp_fig_group_ev).
%   (b) Runway vs Ladder, separately for each lag class (the question of this
%       script). Datasets are not independent across tasks: 6 of the 7 mice
%       contributed one Runway AND one Ladder recording. Two tests are reported:
%         - PAIRED (primary): Wilcoxon signed-rank on the 6 mice that have both
%           tasks, difference = Ladder - Runway. Removes between-mouse variance.
%           With n = 6 the smallest possible two-sided p is 0.031.
%         - UNPAIRED (secondary): Wilcoxon rank-sum over all 13 datasets (7 vs 6),
%           which ignores the pairing and uses the mouse that has only a Runway
%           recording. Reported for completeness / for the extra dataset.
%       No multiple-comparison correction is applied (with n = 6 paired, even a
%       Holm correction over the 3 lag classes could never fall below 0.09).
%       Treat the all-lag comparison as the prespecified one and the zero- and
%       optimal-lag comparisons as descriptive.
%
% OUTPUTS (figures/)
%   edfig6c_kina_pls_kinematics_population_ev_global_runway_vs_ladder.pdf/.png
%   edfig6c_kin_runway_vs_ladder_stats.tsv   one row per model x lag class (kinematics AND onset, for comparison)
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
style = csp_figure_style();

%% load the per-dataset global EV (csp_edfig6_population_ev_table's output)
evPath = fullfile(figDir, 'edfig6_global_joint_ev_summary.tsv');
if ~isfile(evPath)
    error('csp_edfig6c_population_ev_kinematics:noEvTable', ...
        'Run csp_edfig6_population_ev_table.m first: %s not found.', evPath);
end
evT = readtable(evPath, 'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');

lagCols = {'zero_lag_ev_percent', 'optimal_lag_ev_percent', 'all_lag_ev_percent'};
lagNames = {'Zero lag', 'Optimal lag', 'All lag'};
conditions = ["runway", "ladder"];
condLabels = {'Runway', 'Ladder'};
condColor = [0.30 0.45 0.70; 0.85 0.33 0.10];    % runway, ladder (same as csp_edfig6c_population_ev_onset)

%% statistics for BOTH models (figure below is kinematics only)
statRows = {};
for model = ["kinematics", "onset"]
    sub = evT(evT.model == model, :);
    sub.mouse = extractBefore(sub.dataset_id, '_');
    for L = 1:numel(lagCols)
        % unpaired: all datasets of each task
        rw = sub.(lagCols{L})(sub.condition == "runway");
        ld = sub.(lagCols{L})(sub.condition == "ladder");
        pRankSum = ranksum(ld, rw);

        % paired: mice that have one Runway and one Ladder dataset
        mice = intersect(sub.mouse(sub.condition == "runway"), sub.mouse(sub.condition == "ladder"));
        pr = nan(numel(mice), 1);
        pl = nan(numel(mice), 1);
        for m = 1:numel(mice)
            pr(m) = sub.(lagCols{L})(sub.condition == "runway" & sub.mouse == mice(m));
            pl(m) = sub.(lagCols{L})(sub.condition == "ladder" & sub.mouse == mice(m));
        end
        pSignRank = signrank(pl, pr);
        statRows(end+1, :) = {char(model), lagNames{L}, numel(rw), numel(ld), numel(mice), ...
            median(rw), median(ld), median(pl - pr), pSignRank, pRankSum}; %#ok<AGROW>
    end
end
statT = cell2table(statRows, 'VariableNames', {'model', 'lag_class', 'n_runway', 'n_ladder', ...
    'n_paired_mice', 'median_runway', 'median_ladder', 'median_paired_diff_ladder_minus_runway', ...
    'p_signrank_paired', 'p_ranksum_unpaired'});
outTsv = fullfile(figDir, 'edfig6c_kin_runway_vs_ladder_stats.tsv');
writetable(statT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outTsv);
disp(statT);

%% gather the kinematics matrices (dataset x lag class) per task
kin = evT(evT.model == "kinematics", :);
M = cell(1, 2);
for c = 1:2
    sel = kin(kin.condition == conditions(c), :);
    M{c} = [sel.(lagCols{1}), sel.(lagCols{2}), sel.(lagCols{3})];
end

%% draw: one panel, Runway left / Ladder right inside each lag class
fig = csp_new_figure(style, 'PLS-kinematics population EV, global (joint), Runway vs Ladder', 'single', 0.9);
ax = axes(fig);
hold(ax, 'on');
yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.5);
offsets = [-0.2, 0.2];
rng(1);    % fixed seed: the jitter is cosmetic but kept reproducible
for L = 1:numel(lagCols)
    for c = 1:2
        v = M{c}(:, L);
        x0 = L + offsets(c);
        jitter = (rand(numel(v), 1) - 0.5) * 0.18;
        plot(ax, x0 + jitter, v, 'o', 'MarkerSize', style.marker_size, ...
            'MarkerFaceColor', condColor(c, :), 'MarkerEdgeColor', 'none');
        q = prctile(v(isfinite(v)), [25 50 75]);
        plot(ax, [x0 x0], q([1 3]), 'k-', 'LineWidth', 1.2);
        plot(ax, x0 + [-0.14 0.14], [q(2) q(2)], 'k-', 'LineWidth', 1.6);
    end
end
set(ax, 'XTick', 1:numel(lagCols), 'XTickLabel', lagNames, 'XTickLabelRotation', 45, ...
    'FontSize', style.font_size, 'TickLabelInterpreter', 'none');
xlim(ax, [0.4, numel(lagCols) + 0.6]);
ylabel(ax, {'Held-out EV (%)', 'global (joint across events)'});
box(ax, 'off');

%% title: per-task Friedman across lag classes, coloured like the points
titleLines = cell(1, 2);
for c = 1:2
    titleLines{c} = sprintf('%s (n = %d)%s', condLabels{c}, size(M{c}, 1), local_friedman(M{c}));
end
title(ax, sprintf('%s\n%s', titleLines{1}, titleLines{2}), 'FontSize', style.title_font_size, ...
    'Interpreter', 'none');

outPdf = fullfile(figDir, 'edfig6c_kina_pls_kinematics_population_ev_global_runway_vs_ladder.pdf');
exportgraphics(fig, outPdf, 'ContentType', 'vector', 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPdf);
outPng = fullfile(figDir, 'edfig6c_kina_pls_kinematics_population_ev_global_runway_vs_ladder.png');
exportgraphics(fig, outPng, 'Resolution', 200);
fprintf('Saved: %s\n', outPng);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_FRIEDMAN Friedman test across the 3 lag classes, blocked (paired) by dataset, as a title suffix.
function txt = local_friedman(M)
    txt = '';
    complete = M(all(isfinite(M), 2), :);
    if size(complete, 1) < 3 || size(complete, 2) < 2
        txt = sprintf(', n = %d (too few for a test)', size(complete, 1));
        return
    end
    try
        pVal = friedman(complete, 1, 'off');
        txt = sprintf(', Friedman p = %.3f', pVal);
    catch
        txt = '';
    end
end
