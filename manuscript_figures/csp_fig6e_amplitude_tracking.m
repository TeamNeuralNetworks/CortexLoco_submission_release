%% CSP_FIG6E_AMPLITUDE_TRACKING (formerly script4_kinematic_amplitude_onset_status.m) -- Kinematic amplitude tracking: does it depend on onset-encoding status?
%
% QUESTION
%   Among PLS-kin+ neurons (any behaviour PLS2_kin_best_sig), does the
%   fraction whose activity tracks real step-to-step kinematic amplitude
%   differ between:
%     (a) PLS2-onset+ AND PLS2-kin+ (the intersection)
%     (b) PLS2-kin+ but PLS2-onset-
%   for runway and ladder separately, and pooled.
%
% METHOD -- READ, NOT REFIT (changed 2026-10-01)
%   This script used to refit csp_kinematic_step_amplitude itself, because it
%   was written believing csp_run_kinematic_step_amplitude.m's
%   local_reference_rows gated the exported table on "PLS2_onset_best_sig AND
%   PLS2_kin_best_sig" together (line 431 at the time: "rows =
%   rows(rows.PLS2_onset_best_sig & rows.PLS2_kin_best_sig, :);"), so the
%   published kinematic_step_amplitude_*.tsv tables would have never covered
%   PLS-kin+/onset- neurons at all. That onset gate no longer exists in the
%   current source (paper_figures/csp_run_kinematic_step_amplitude.m's
%   local_load_significant_pairs filters on kin-significance alone) -- this
%   run's own kinematic_step_amplitude_summary.tsv reports n_neurons=98
%   (54 Runway + 44 Ladder), the full kin+ population, confirming the saved
%   kinematic_step_amplitude_pairs.tsv already covers both onset+ and
%   onset- PLS-kin+ neurons. So this script now just reads that table and
%   splits it by onset status looked up from the reference table, instead of
%   refitting. (Rerun comparison of 2026-09-28 against 2026-09-25.)
%
%   Every (dataset, cluster, behaviour) pair read from the saved table is
%   labelled 'onset+' or 'onset-' by looking up that neuron's own
%   PLS2_onset_best_sig flag in the reference table, and
%   csp_kinematic_step_amplitude_summary is run separately on each label
%   (each further split pooled/runway/ladder by that function's own condition
%   logic), so the two groups are directly comparable to each other and to
%   the published (onset+/kin+-only) numbers.
%
% OUTPUTS (written next to this script, in figures/)
%   fig6ea_amplitude_tracking_by_onset_status.png
%       Grouped bar: % of neurons with >=1 amplitude-tracking pair
%       (frac_neurons_any_tracking), onset+ vs onset-, x = {pooled, runway,
%       ladder}, with n labels and per-scope Fisher exact p.
%   fig6e_onset_status_summary.tsv
%       The two csp_kinematic_step_amplitude_summary tables (onset+,
%       onset-), stacked with an onset_status column, for a durable numeric
%       record.
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

%% load the newest reference table across every run folder
p = csp_paths();
refTable = local_load_latest_ref_table(p.runsRoot);
required = {'Mouse', 'Recording', 'Behavior', 'Cluster_ID', 'PLS2_onset_best_sig', 'PLS2_kin_best_sig'};
missing = required(~ismember(required, refTable.Properties.VariableNames));
if ~isempty(missing)
    error('csp_fig6e_amplitude_tracking:missingReferenceFlags', ...
        'Reference table is missing required column(s): %s.', strjoin(missing, ', '));
end

%% ===================================================================
%% read every PLS2-kin-significant (neuron, behaviour) pair's real-vs-predicted
%% amplitude-tracking test straight from the production run's own saved table
%% -- see header METHOD note for why this is no longer a refit.
%% ===================================================================
significanceAlpha = 0.05;
kinRunTablesRoot = fullfile(p.runsRoot, '20260928_115738_kinematics_n2000', 'tables');
pairsTsv = fullfile(kinRunTablesRoot, 'kinematic_step_amplitude_pairs.tsv');
if ~isfile(pairsTsv)
    error('csp_fig6e_amplitude_tracking:noPairsTable', ...
        'Expected kinematic_step_amplitude_pairs.tsv not found: %s', pairsTsv);
end
groupStats = readtable(pairsTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('csp_fig6e_amplitude_tracking: read %d PLS-kin+ (neuron, behaviour) pairs from %s\n', height(groupStats), pairsTsv);
groupStats.onset_status = local_onset_status(groupStats.dataset_id, groupStats.cluster_id, refTable);

%% split onset+ (the intersection -- matches the published pipeline) vs onset-
onsetPos = groupStats(strcmp(groupStats.onset_status, 'onset+'), :);
onsetNeg = groupStats(strcmp(groupStats.onset_status, 'onset-'), :);
fprintf('\n=== Script 4: PLS-kin+ pairs by onset status ===\n');
fprintf('onset+ (PLS2_onset+ AND PLS2_kin+, the published intersection): %d pairs\n', height(onsetPos));
fprintf('onset- (PLS2_kin+ only, PLS2_onset-): %d pairs\n', height(onsetNeg));

summaryPos = csp_kinematic_step_amplitude_summary(onsetPos, 'alpha', significanceAlpha);
summaryPos.onset_status = repmat({'onset+'}, height(summaryPos), 1);
summaryNeg = csp_kinematic_step_amplitude_summary(onsetNeg, 'alpha', significanceAlpha);
summaryNeg.onset_status = repmat({'onset-'}, height(summaryNeg), 1);

fprintf('\n--- onset+ (intersection, matches published kinematic_step_amplitude tables) ---\n');
disp(summaryPos(:, {'scope', 'n_pairs', 'n_neurons', 'frac_neurons_any_tracking', ...
    'n_neurons_any_tracking', 'median_r', 'sign_test_p'}));
fprintf('\n--- onset- (PLS-kin+ only, never scored by the published pipeline) ---\n');
disp(summaryNeg(:, {'scope', 'n_pairs', 'n_neurons', 'frac_neurons_any_tracking', ...
    'n_neurons_any_tracking', 'median_r', 'sign_test_p'}));

%% Fisher exact test, onset+ vs onset-, per scope (pooled/runway/ladder), on
%% frac_neurons_any_tracking (the same "any pair tracks" rule the published
%% amp_neurons_any figures use)
fprintf('\n=== Fisher exact, onset+ vs onset-, neuron-level any-tracking rate ===\n');
scopes = intersect(summaryPos.scope, summaryNeg.scope, 'stable');
fisherP = nan(numel(scopes), 1);
for s = 1:numel(scopes)
    rowPos = summaryPos(strcmp(summaryPos.scope, scopes{s}), :);
    rowNeg = summaryNeg(strcmp(summaryNeg.scope, scopes{s}), :);
    aPos = rowPos.n_neurons_any_tracking; nPos = rowPos.n_neurons;
    aNeg = rowNeg.n_neurons_any_tracking; nNeg = rowNeg.n_neurons;
    if nPos == 0 || nNeg == 0
        fprintf('%-8s skipped -- empty group (onset+ n=%d, onset- n=%d)\n', scopes{s}, nPos, nNeg);
        continue
    end
    [~, fisherP(s)] = fishertest([aPos, nPos - aPos; aNeg, nNeg - aNeg]);
    fprintf('%-8s onset+ %d/%d (%.1f%%) vs onset- %d/%d (%.1f%%) -- Fisher p = %.4f\n', ...
        scopes{s}, aPos, nPos, 100*aPos/nPos, aNeg, nNeg, 100*aNeg/nNeg, fisherP(s));
end

%% durable numeric record
summaryAll = [summaryPos; summaryNeg];
summaryAll = movevars(summaryAll, 'onset_status', 'Before', 1);
outTsv = fullfile(figDir, 'fig6e_onset_status_summary.tsv');
writetable(summaryAll, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('\nSaved: %s\n', outTsv);

%% ===================================================================
%% FIGURE 4a: onset+ vs onset- amplitude-tracking rate, by scope
%% ===================================================================
style = csp_figure_style();
scopeOrder = {'pooled', 'runway', 'ladder'};
scopeOrder = scopeOrder(ismember(scopeOrder, scopes));
pctPos = nan(numel(scopeOrder), 1); pctNeg = nan(numel(scopeOrder), 1);
nPosArr = nan(numel(scopeOrder), 1); nNegArr = nan(numel(scopeOrder), 1);
for s = 1:numel(scopeOrder)
    rowPos = summaryPos(strcmp(summaryPos.scope, scopeOrder{s}), :);
    rowNeg = summaryNeg(strcmp(summaryNeg.scope, scopeOrder{s}), :);
    pctPos(s) = 100 * rowPos.frac_neurons_any_tracking;
    pctNeg(s) = 100 * rowNeg.frac_neurons_any_tracking;
    nPosArr(s) = rowPos.n_neurons; nNegArr(s) = rowNeg.n_neurons;
end

fig = csp_new_figure(style, 'Amplitude tracking by onset status', 'single', 0.95);
ax = axes(fig);
ax.Position = [0.13 0.14 0.70 0.68];   % leave room on the right for the legend, on top for the title
barsData = [pctPos, pctNeg];
b = bar(ax, categorical(scopeOrder, scopeOrder), barsData, 1.0);
b(1).FaceColor = [0.85 0.33 0.10]; % onset+
b(2).FaceColor = [0.60 0.60 0.60]; % onset-
hold(ax, 'on');
for s = 1:numel(scopeOrder)
    text(ax, s - 0.15, pctPos(s) + 2, sprintf('%d/%d', round(pctPos(s)/100*nPosArr(s)), nPosArr(s)), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size - 2);
    text(ax, s + 0.15, pctNeg(s) + 2, sprintf('%d/%d', round(pctNeg(s)/100*nNegArr(s)), nNegArr(s)), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size - 2);
end
ylabel(ax, '% neurons with >=1 amplitude-tracking pair', 'FontSize', style.font_size - 1);
ylim(ax, [0, max(barsData(:))*1.3 + 5]);
legend(ax, {'onset+ (published intersection)', 'onset- (PLS-kin+ only)'}, ...
    'Location', 'eastoutside', 'Box', 'off', 'FontSize', style.font_size - 2);
box(ax, 'off');
% sgtitle (not title(ax,...)) -- an axes-anchored title centred on a
% legend-narrowed axes box clips at the figure's left edge; sgtitle centres
% on the whole figure canvas instead.
sgtitle(fig, 'Amplitude tracking: onset+ vs onset- among PLS-kin+ neurons', ...
    'FontSize', style.title_font_size - 2);
outPath = fullfile(figDir, 'fig6ea_amplitude_tracking_by_onset_status.png');
exportgraphics(fig, outPath, 'Resolution', 200, 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPath);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder.
function T = local_load_latest_ref_table(runsRoot)
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    if isempty(copies)
        error('csp_fig6e_amplitude_tracking:noRefTable', ...
            'No Ref_table_*.mat found under %s.', runsRoot);
    end
    [~, order] = sort({copies.name});   % timestamp-suffixed names sort chronologically
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end

%% LOCAL_ONSET_STATUS 'onset+' or 'onset-' per (dataset, cluster) row, by direct
%% reference-table lookup (same join key as local_kin_reference_rows).
function status = local_onset_status(datasetIds, clusterIds, refTable)
    registry = csp_list_datasets();
    status = cell(numel(datasetIds), 1);
    for i = 1:numel(datasetIds)
        row = find(strcmp(registry.dataset_id, datasetIds{i}), 1);
        legacyRecording = csp_legacy_recording_number(registry.recording_id{row});
        condition = csp_legacy_condition_label(registry.condition{row});
        match = strcmp(string(refTable.Mouse), string(registry.mouse_id{row})) & ...
            refTable.Recording == legacyRecording & ...
            strcmpi(string(refTable.Behavior), condition) & ...
            refTable.Cluster_ID == clusterIds(i);
        r = find(match, 1);
        if isempty(r)
            error('csp_fig6e_amplitude_tracking:noReferenceRow', ...
                'No reference-table row found for %s cluster %d.', datasetIds{i}, clusterIds(i));
        end
        if refTable.PLS2_onset_best_sig(r)
            status{i} = 'onset+';
        else
            status{i} = 'onset-';
        end
    end
end

