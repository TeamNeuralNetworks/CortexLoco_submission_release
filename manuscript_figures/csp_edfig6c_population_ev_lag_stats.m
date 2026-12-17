%% CSP_EDFIG6C_POPULATION_EV_LAG_STATS (formerly script55_population_ev_zero_vs_all_lag_stats.m) -- Population EV, two lag classes only (zero lag vs all lag): lag effect and Runway-vs-Ladder statistics
%
% DATA SOURCE: edfig6_global_joint_ev_summary.tsv (global joint EV per
% dataset, both models). No refit. The optimal-lag column is not used.
%
% (a) LAG EFFECT: does all lag improve EV over zero lag?
%   Per model x task, paired by dataset (n = 7 Runway, 6 Ladder). With only two
%   conditions the Friedman test reduces to a sign test, so the paired Wilcoxon
%   signed-rank test is used instead. Reported: two-sided p (exact) and the
%   one-sided p for the directional hypothesis (all lag > zero lag), median
%   paired difference, number of datasets that improve. Single contrast per
%   family, so no Holm correction is needed.
%   Power limit: smallest exact two-sided p = 2/2^n (n = 7: 0.0156, n = 6:
%   0.0313); one-sided 1/2^n.
%
% (b) RUNWAY vs LADDER, separately for zero lag and all lag
%   - PAIRED (primary): signed-rank on the mice that have both tasks (6 mice),
%     difference = Ladder - Runway.
%   - UNPAIRED (secondary): rank-sum over all datasets (7 vs 6).
%   Holm correction over the 2 lag classes is given alongside the raw p-values.
%
% OUTPUTS (figures/)
%   edfig6c_stats_lag_effect_zero_vs_all.tsv      one row per model x task
%   edfig6c_stats_runway_vs_ladder_zero_all.tsv   one row per model x lag class
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');

%% load the per-dataset EV table
evT = readtable(fullfile(figDir, 'edfig6_global_joint_ev_summary.tsv'), ...
    'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');
lagCols = {'zero_lag_ev_percent', 'all_lag_ev_percent'};
lagNames = {'Zero lag', 'All lag'};

lagRows = {};
cmpRows = {};
for model = ["kinematics", "onset"]
    %% (a) lag effect within each task: all lag vs zero lag, paired by dataset
    for cond = ["runway", "ladder"]
        sub = evT(evT.model == model & evT.condition == cond, :);
        zeroEv = sub.(lagCols{1});
        allEv = sub.(lagCols{2});
        ok = isfinite(zeroEv) & isfinite(allEv);
        zeroEv = zeroEv(ok);
        allEv = allEv(ok);
        lagRows(end+1, :) = {char(model), char(cond), numel(zeroEv), median(zeroEv), median(allEv), ...
            median(allEv - zeroEv), nnz(allEv > zeroEv), signrank(allEv, zeroEv), ...
            signrank(allEv, zeroEv, 'tail', 'right')}; %#ok<AGROW>
    end

    %% (b) Runway vs Ladder for each lag class
    sub = evT(evT.model == model, :);
    sub.mouse = extractBefore(sub.dataset_id, '_');
    mice = intersect(sub.mouse(sub.condition == "runway"), sub.mouse(sub.condition == "ladder"));
    pPaired = nan(1, numel(lagCols));
    pUnpaired = nan(1, numel(lagCols));
    stats = cell(numel(lagCols), 6);
    for L = 1:numel(lagCols)
        rw = sub.(lagCols{L})(sub.condition == "runway");
        ld = sub.(lagCols{L})(sub.condition == "ladder");
        pr = nan(numel(mice), 1);
        pl = nan(numel(mice), 1);
        for m = 1:numel(mice)
            pr(m) = sub.(lagCols{L})(sub.condition == "runway" & sub.mouse == mice(m));
            pl(m) = sub.(lagCols{L})(sub.condition == "ladder" & sub.mouse == mice(m));
        end
        pPaired(L) = signrank(pl, pr);
        pUnpaired(L) = ranksum(ld, rw);
        stats(L, :) = {numel(rw), numel(ld), numel(mice), median(rw), median(ld), median(pl - pr)};
    end
    holmPaired = local_holm(pPaired);
    holmUnpaired = local_holm(pUnpaired);
    for L = 1:numel(lagCols)
        cmpRows(end+1, :) = {char(model), lagNames{L}, stats{L, 1}, stats{L, 2}, stats{L, 3}, ...
            stats{L, 4}, stats{L, 5}, stats{L, 6}, pPaired(L), holmPaired(L), ...
            pUnpaired(L), holmUnpaired(L)}; %#ok<AGROW>
    end
end

%% save and print
lagT = cell2table(lagRows, 'VariableNames', {'model', 'task', 'n', 'median_zero_lag', 'median_all_lag', ...
    'median_diff_all_minus_zero', 'n_datasets_improved', 'p_signrank_two_sided', 'p_signrank_one_sided_all_gt_zero'});
cmpT = cell2table(cmpRows, 'VariableNames', {'model', 'lag_class', 'n_runway', 'n_ladder', 'n_paired_mice', ...
    'median_runway', 'median_ladder', 'median_paired_diff_ladder_minus_runway', ...
    'p_signrank_paired', 'p_signrank_paired_holm', 'p_ranksum_unpaired', 'p_ranksum_unpaired_holm'});
writetable(lagT, fullfile(figDir, 'edfig6c_stats_lag_effect_zero_vs_all.tsv'), 'FileType', 'text', 'Delimiter', '\t');
writetable(cmpT, fullfile(figDir, 'edfig6c_stats_runway_vs_ladder_zero_all.tsv'), 'FileType', 'text', 'Delimiter', '\t');
disp(lagT);
disp(cmpT);

%% (c) lag effect pooled over tasks: all lag vs zero lag, all mice
% two versions: per mouse (EV averaged over that mouse's Runway/Ladder datasets,
% n = 7 independent units) and per dataset (n = 13, but 6 mice appear twice, so
% the units are not independent -> pseudo-replication, descriptive only)
poolRows = {};
for model = ["kinematics", "onset"]
    sub = evT(evT.model == model, :);
    sub.mouse = extractBefore(sub.dataset_id, '_');
    zeroEv = sub.(lagCols{1});
    allEv = sub.(lagCols{2});

    % per dataset (n = 13)
    poolRows(end+1, :) = {char(model), 'per dataset (not independent)', numel(zeroEv), median(zeroEv), ...
        median(allEv), median(allEv - zeroEv), nnz(allEv > zeroEv), signrank(allEv, zeroEv), ...
        signrank(allEv, zeroEv, 'tail', 'right')}; %#ok<AGROW>

    % per mouse (n = 7): mean over that mouse's datasets
    mice = unique(sub.mouse);
    zm = nan(numel(mice), 1);
    am = nan(numel(mice), 1);
    for m = 1:numel(mice)
        zm(m) = mean(zeroEv(sub.mouse == mice(m)));
        am(m) = mean(allEv(sub.mouse == mice(m)));
    end
    poolRows(end+1, :) = {char(model), 'per mouse (mean of tasks)', numel(mice), median(zm), ...
        median(am), median(am - zm), nnz(am > zm), signrank(am, zm), ...
        signrank(am, zm, 'tail', 'right')}; %#ok<AGROW>
end
poolT = cell2table(poolRows, 'VariableNames', {'model', 'unit', 'n', 'median_zero_lag', 'median_all_lag', ...
    'median_diff_all_minus_zero', 'n_improved', 'p_signrank_two_sided', 'p_signrank_one_sided_all_gt_zero'});
writetable(poolT, fullfile(figDir, 'edfig6c_stats_lag_effect_pooled_tasks.tsv'), 'FileType', 'text', 'Delimiter', '\t');
disp(poolT);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_HOLM Holm step-down adjusted p-values (family = the input vector).
function adj = local_holm(p)
    [sorted, order] = sort(p(:));
    m = numel(sorted);
    adjSorted = min(1, cummax((m - (0:m-1)') .* sorted));
    adj = nan(size(p(:)));
    adj(order) = adjSorted;
end
