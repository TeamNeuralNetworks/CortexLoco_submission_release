%% CSP_EDFIG6E_POPULATION_EV_VS_N_PREDICTORS (formerly script52_population_ev_vs_predictor_neurons_spearman.m) -- Population EV vs number of individually PREDICTIVE neurons (Spearman only), per model x task
%
% DEFINITIONS (identical to script23 so the numbers stay comparable)
%   Population EV: all-lag global (joint) EV per dataset, in percent, read from
%     edfig6_global_joint_ev_summary.tsv (which itself reads the current
%     onset and kinematics runs' global_model_summary.tsv).
%   Individually predictive neuron: <prefix>_updated & <prefix>_best_sig in
%     the newest Ref_table_*.mat, with prefix PLS2_onset / PLS2_kin.
%   n = number of recordings (datasets) per task: 7 Runway, 6 Ladder.
%
% STATISTICS
%   Spearman rank correlation. The p-value is MATLAB's corr() output for
%   Type 'Spearman' (exact for small n). With n = 6-7, p-values are coarse
%   and the eight tests are not corrected for multiple comparisons.
%
% OUTPUTS (figures/)
%   csp_edfig6e_population_ev_vs_n_predictors.tsv
%       model, task, predictor, n, spearman_r, spearman_p
%   csp_edfig6e_population_ev_vs_n_predictors_table.pdf
%       the same table, as a vector PDF.
%   edfig6e_population_ev_vs_predictor_neurons_points.tsv
%       one row per dataset: n predictive neurons and all-lag EV, both models
%       (durable per-dataset record behind the table).
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
p = csp_paths();

%% load the population EV (csp_edfig6_population_ev_table's output) and the newest reference table
evPath = fullfile(figDir, 'edfig6_global_joint_ev_summary.tsv');
if ~isfile(evPath)
    error('csp_edfig6e_population_ev_vs_n_predictors:noEvTable', ...
        'Run csp_edfig6_population_ev_table.m first: %s not found.', evPath);
end
evT = readtable(evPath, 'FileType', 'text', 'Delimiter', '\t', 'TextType', 'string');
refT = local_load_latest_ref_table(p.runsRoot);

%% the 13 analysed datasets (same list as script23)
datasetIds = {'m0022_s01_runway', 'm0023_s01_runway', 'm0023_s03_ladder', ...
    'm0026_s01_runway', 'm0026_s03_ladder', 'm0031_s02_runway', 'm0031_s02_ladder', ...
    'm0040_s02_runway', 'm0040_s02_ladder', 'm0041_s02_runway', 'm0041_s02_ladder', ...
    'm8518_s03_runway', 'm8518_s03_ladder'};
nD = numel(datasetIds);

%% per dataset: number of predictive neurons (onset, kinematics) and all-lag EV (both models)
condition = cell(nD, 1);
nPredOnset = nan(nD, 1);
nPredKin = nan(nD, 1);
evOnset = nan(nD, 1);
evKin = nan(nD, 1);
for i = 1:nD
    % condition tag and the Mouse / Recording keys used by the reference table
    if endsWith(datasetIds{i}, 'runway'); condition{i} = 'runway'; else; condition{i} = 'ladder'; end
    tok = regexp(datasetIds{i}, '^m(\d+)_(s\d+)_', 'tokens', 'once');
    mouseId = tok{1};
    recId = ['m' tok{1} '_' tok{2}];

    % this recording's rows of the reference table
    legacyRec = csp_legacy_recording_number(recId);
    behLabel = csp_legacy_condition_label(condition{i});
    match = strcmp(string(refT.Mouse), string(mouseId)) & refT.Recording == legacyRec & ...
        strcmpi(string(refT.Behavior), behLabel);

    % individually predictive = analysed by that model AND significant
    nPredOnset(i) = nnz(match & refT.PLS2_onset_updated & refT.PLS2_onset_best_sig);
    nPredKin(i) = nnz(match & refT.PLS2_kin_updated & refT.PLS2_kin_best_sig);

    % all-lag population EV (percent) of each model for this dataset
    evOnset(i) = evT.all_lag_ev_percent(evT.model == "onset" & evT.dataset_id == string(datasetIds{i}));
    evKin(i) = evT.all_lag_ev_percent(evT.model == "kinematics" & evT.dataset_id == string(datasetIds{i}));
end

%% per-dataset record
pointsT = table(datasetIds(:), condition, nPredOnset, nPredKin, evOnset, evKin, ...
    'VariableNames', {'dataset_id', 'condition', 'n_predictive_onset', 'n_predictive_kinematics', ...
    'onset_all_lag_ev_percent', 'kin_all_lag_ev_percent'});
pointsPath = fullfile(figDir, 'edfig6e_population_ev_vs_predictor_neurons_points.tsv');
writetable(pointsT, pointsPath, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', pointsPath);

%% Spearman per model x task
modelNames = {'Onset', 'Onset', 'Kinematics', 'Kinematics'};
taskNames = {'Runway', 'Ladder', 'Runway', 'Ladder'};
taskTags = {'runway', 'ladder', 'runway', 'ladder'};
predictorNames = {'Nb onset-predictor neurons', 'Nb onset-predictor neurons', ...
    'Nb kinematics-predictor neurons', 'Nb kinematics-predictor neurons'};
nRows = numel(modelNames);
nUsed = nan(nRows, 1);
rho = nan(nRows, 1);
pVal = nan(nRows, 1);
for k = 1:nRows
    sel = strcmp(condition, taskTags{k});
    if strcmp(modelNames{k}, 'Onset')
        x = nPredOnset(sel);
        y = evOnset(sel);
    else
        x = nPredKin(sel);
        y = evKin(sel);
    end
    nUsed(k) = nnz(sel);
    [rho(k), pVal(k)] = corr(x, y, 'Type', 'Spearman');
end

%% save and print the table
resultT = table(modelNames(:), taskNames(:), predictorNames(:), nUsed, rho, pVal, ...
    'VariableNames', {'model', 'task', 'predictor_variable', 'n', 'spearman_r', 'spearman_p'});
outPath = fullfile(figDir, 'csp_edfig6e_population_ev_vs_n_predictors.tsv');
writetable(resultT, outPath, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outPath);
disp(resultT);

%% draw the table as a vector PDF (header row, one row per model x task, ruled lines)
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 19 5.6], ...
    'PaperUnits', 'centimeters', 'PaperSize', [19 5.6], 'PaperPosition', [0 0 19 5.6]);
ax = axes(fig, 'Position', [0 0 1 1], 'Visible', 'off', 'XLim', [0 1], 'YLim', [0 1]);
hold(ax, 'on');
headers = {'Model', 'Task', 'Predictor variable', 'n', 'Spearman r', 'Spearman p'};
colX = [0.02 0.16 0.29 0.66 0.76 0.89];     % left edge of each column (normalised)
rowY = linspace(0.90, 0.10, nRows + 1);     % header row + one per result row
for c = 1:numel(headers)
    text(ax, colX(c), rowY(1), headers{c}, 'FontWeight', 'bold', 'FontSize', 9, ...
        'VerticalAlignment', 'middle');
end
for k = 1:nRows
    cells = {modelNames{k}, taskNames{k}, predictorNames{k}, sprintf('%d', nUsed(k)), ...
        sprintf('%.3f', rho(k)), sprintf('%.4f', pVal(k))};
    for c = 1:numel(cells)
        text(ax, colX(c), rowY(k + 1), cells{c}, 'FontSize', 9, 'VerticalAlignment', 'middle');
    end
end
% rules: top, under header, bottom
for y = [0.96, mean(rowY(1:2)), 0.04]
    plot(ax, [0.01 0.99], [y y], 'k-', 'LineWidth', 0.8);
end
outPdf = fullfile(figDir, 'csp_edfig6e_population_ev_vs_n_predictors_table.pdf');
exportgraphics(fig, outPdf, 'ContentType', 'vector', 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPdf);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder (excludes any 'TO DELETE' archive).
function T = local_load_latest_ref_table(runsRoot)
    %% list every snapshot, skipping archived ones
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    copies = copies(~contains({copies.folder}, 'TO DELETE'));
    if isempty(copies)
        error('csp_edfig6e_population_ev_vs_n_predictors:noRefTable', ...
            'No Ref_table_*.mat found under %s.', runsRoot);
    end

    %% newest wins: names are timestamp-prefixed, so a plain sort is chronological
    [~, order] = sort({copies.name});
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end
