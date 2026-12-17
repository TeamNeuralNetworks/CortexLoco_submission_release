%% CSP_EDFIG6_POPULATION_EV_TABLE (formerly script21_pls_global_joint_ev_onset_kinematics_summary.m) -- Global (joint) population EV, PLS-onset and PLS-kinematics, both tasks: numbers for the "zero/optimal/all-lag" manuscript paragraph
%
% KINEMATICS IS NOW READ FROM A SAVED RUN, NOT REFIT (changed 2026-09-30)
% This script used to refit the 6-channel joint-angle PLS2 population model
% directly, dataset-by-dataset, because the only kinematics run on disk at
% the time (20260925_012711_kinematics_n2000) had manifest.txt
% psth_mode='modern' -- NOT 'legacy_cleanup_v2' like the onset run -- which
% per CLAUDE.md's "Comparability" section would have silently used the bare
% csp_params_pls defaults (5/25/'core'/0) instead of the legacy-consistent
% set (2/10/'legacy_ref_table'/400) every other manuscript number was
% computed with. The replacement run, 20260928_115738_kinematics_n2000, was
% run under settings_profile=legacy_cleanup_v2 with the correct overrides
% (verified against its manifest.txt), so its own global_model_summary.tsv
% is directly usable. Confirmed by refitting once more and comparing: the
% refit and this run's saved mean_ev_percent match to floating-point
% precision (max abs diff ~4e-14) for all 13 datasets x 3 lag classes (rerun
% comparison of 2026-09-28 against 2026-09-25). The refit code (and
% csp_params_pls dependency) has been removed accordingly.
%
% DATASETS: the same 13 recordings as the onset run (7 mice; m0022 is
% runway-only, the other 6 have both tasks) -- kinematics and onset share the
% same underlying recordings, only the predicted behaviour differs.
%
% DATA SOURCE
%   PLS-onset: <onset_run>/tables/global_model_summary.tsv (behaviour_set=='onset',
%   model_family=='PLS2', mean_ev_percent = population.<model>_joint_ev * 100).
%   <onset_run> = 20260928_111107_onset_n2000 (psth_mode=legacy_cleanup_v2, git_dirty=0).
%   PLS-kinematics: <kinematics_run>/tables/global_model_summary.tsv, same columns,
%   behaviour_set=='kinematics'.
%   <kinematics_run> = 20260928_115738_kinematics_n2000 (settings_profile=legacy_cleanup_v2).
%
% OUTPUTS (figures/)
%   edfig6_global_joint_ev_summary.tsv   one row per (model, dataset, condition), all 3 lag classes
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
    error('csp_edfig6_population_ev_table:noOnsetRun', ...
        'Expected onset run not found: %s', onsetRun);
end
kinRun = fullfile(char(p.runsRoot), '20260928_115738_kinematics_n2000');
if ~isfolder(kinRun)
    error('csp_edfig6_population_ev_table:noKinRun', ...
        'Expected kinematics run not found: %s', kinRun);
end

datasetIds = {'m0022_s01_runway', 'm0023_s01_runway', 'm0023_s03_ladder', ...
    'm0026_s01_runway', 'm0026_s03_ladder', 'm0031_s02_runway', 'm0031_s02_ladder', ...
    'm0040_s02_runway', 'm0040_s02_ladder', 'm0041_s02_runway', 'm0041_s02_ladder', ...
    'm8518_s03_runway', 'm8518_s03_ladder'};
conditionOf = @(id) local_condition_from_id(id);

%% ===================================================================
%% PLS-onset: read the already-computed legacy_cleanup_v2 numbers
%% ===================================================================
gm = readtable(fullfile(onsetRun, 'tables', 'global_model_summary.tsv'), ...
    'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');
gm = gm(gm.behaviour_set == "onset" & gm.model_family == "PLS2", :);

nD = numel(datasetIds);
onsetZero = nan(nD, 1); onsetOpt = nan(nD, 1); onsetAll = nan(nD, 1);
for i = 1:nD
    idz = gm.dataset_id == string(datasetIds{i}) & gm.lag_model == "zero_lag";
    ido = gm.dataset_id == string(datasetIds{i}) & gm.lag_model == "optimal_lag";
    ida = gm.dataset_id == string(datasetIds{i}) & gm.lag_model == "all_lag";
    if any(idz); onsetZero(i) = gm.mean_ev_percent(idz); end
    if any(ido); onsetOpt(i) = gm.mean_ev_percent(ido); end
    if any(ida); onsetAll(i) = gm.mean_ev_percent(ida); end
end

%% ===================================================================
%% PLS-kinematics: read the already-computed legacy_cleanup_v2 numbers
%% ===================================================================
gmk = readtable(fullfile(kinRun, 'tables', 'global_model_summary.tsv'), ...
    'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');
gmk = gmk(gmk.behaviour_set == "kinematics" & gmk.model_family == "PLS2", :);

kinZero = nan(nD, 1); kinOpt = nan(nD, 1); kinAll = nan(nD, 1);
for i = 1:nD
    idz = gmk.dataset_id == string(datasetIds{i}) & gmk.lag_model == "zero_lag";
    ido = gmk.dataset_id == string(datasetIds{i}) & gmk.lag_model == "optimal_lag";
    ida = gmk.dataset_id == string(datasetIds{i}) & gmk.lag_model == "all_lag";
    if any(idz); kinZero(i) = gmk.mean_ev_percent(idz); end
    if any(ido); kinOpt(i) = gmk.mean_ev_percent(ido); end
    if any(ida); kinAll(i) = gmk.mean_ev_percent(ida); end
    fprintf('%s (kinematics): zero=%.2f%%, optimal=%.2f%%, all=%.2f%%\n', ...
        datasetIds{i}, kinZero(i), kinOpt(i), kinAll(i));
end

%% ===================================================================
%% durable per-dataset table (both models)
%% ===================================================================
condition = cellfun(conditionOf, datasetIds, 'UniformOutput', false)';
model = [repmat({'onset'}, nD, 1); repmat({'kinematics'}, nD, 1)];
dsRep = [datasetIds(:); datasetIds(:)];
condRep = [condition; condition];
zeroRep = [onsetZero; kinZero];
optRep = [onsetOpt; kinOpt];
allRep = [onsetAll; kinAll];

summaryT = table(model, dsRep, condRep, zeroRep, optRep, allRep, ...
    'VariableNames', {'model', 'dataset_id', 'condition', 'zero_lag_ev_percent', ...
    'optimal_lag_ev_percent', 'all_lag_ev_percent'});
outTsv = fullfile(figDir, 'edfig6_global_joint_ev_summary.tsv');
writetable(summaryT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('\nSaved: %s\n', outTsv);
disp(summaryT);

%% ===================================================================
%% the 4 (model x condition) cells the manuscript paragraph summarizes
%% ===================================================================
fprintf('\n=== per (model, condition) mean global joint EV, %% ===\n');
models = {'onset', 'kinematics'};
condsList = {'runway', 'ladder'};
cellMeanZero = nan(2, 2); cellMeanOpt = nan(2, 2); cellMeanAll = nan(2, 2);
for mi = 1:2
    for ci = 1:2
        sel = strcmp(summaryT.model, models{mi}) & strcmp(summaryT.condition, condsList{ci});
        cellMeanZero(mi, ci) = mean(summaryT.zero_lag_ev_percent(sel), 'omitnan');
        cellMeanOpt(mi, ci) = mean(summaryT.optimal_lag_ev_percent(sel), 'omitnan');
        cellMeanAll(mi, ci) = mean(summaryT.all_lag_ev_percent(sel), 'omitnan');
        fprintf('%-11s %-8s (n=%d): zero=%.2f%%, optimal=%.2f%%, all=%.2f%%\n', ...
            models{mi}, condsList{ci}, nnz(sel), cellMeanZero(mi, ci), ...
            cellMeanOpt(mi, ci), cellMeanAll(mi, ci));
    end
end
fprintf('\nZero-lag range across the 4 cells: %.2f%%-%.2f%%\n', min(cellMeanZero(:)), max(cellMeanZero(:)));
fprintf('Optimal-lag range across the 4 cells: %.2f%%-%.2f%%\n', min(cellMeanOpt(:)), max(cellMeanOpt(:)));
fprintf('All-lag range across the 4 cells: %.2f%%-%.2f%%\n', min(cellMeanAll(:)), max(cellMeanAll(:)));

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_CONDITION_FROM_ID Trailing '_runway'/'_ladder' token of a dataset_id.
function cond = local_condition_from_id(id)
    if endsWith(id, 'runway')
        cond = 'runway';
    elseif endsWith(id, 'ladder')
        cond = 'ladder';
    else
        error('local_condition_from_id:unrecognized', 'Cannot infer condition from %s', id);
    end
end
