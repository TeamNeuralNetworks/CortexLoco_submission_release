%% CSP_FIG6G_ENCODING_CATEGORIES (formerly script27_csn_vs_noncsn_encoding_category_stacked_bar.m) -- Encoding-category breakdown (non-encoder / onset+kin- / kin+track- / kin+track+), non-CSn vs CSn, runway vs ladder
%
% CATEGORIES (mutually exclusive, cover every neuron in the full population
% denominator, n=109 runway / n=99 ladder -- neurons never reaching either
% model's null test default to onset_sig=false, kin_sig=false, i.e.
% 'non-encoder', matching this project's established full-population
% convention):
%   non-encoder   onset- AND kin-
%   onset+kin-    PLS2_onset+ significant, PLS2_kin not significant
%   kin+track-    PLS2_kin+ significant, but held-out predicted amplitude
%                 does NOT correlate with true amplitude (p>=0.05 or r<=0)
%   kin+track+    PLS2_kin+ significant AND amplitude-tracked
%
% METHOD: identical to script26 -- READ, NOT REFIT (changed 2026-10-01, see
% csp_fig6e_amplitude_tracking's header for why): reads <kinematics_run>/tables/
% kinematic_step_amplitude_pairs.tsv directly (every PLS2-kin-significant
% pair, no onset gate) instead of refitting, derives the same per-neuron
% 'any tracking pair' flag from it, but keeps every neuron (not filtering to
% optotagging==1) and cross-tabulates by optotagging status x condition.
%
% OUTPUTS (figures/)
%   fig6g_encoding_category_by_csn.tsv        per-neuron record (durable)
%   fig6ga_encoding_category_csn_vs_noncsn.png/.pdf   % stacked bar, 4 groups x 4 categories
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

p = csp_paths();
refTable = local_load_latest_ref_table(p.runsRoot);
required = {'Mouse', 'Recording', 'Behavior', 'Cluster_ID', 'optotagging', ...
    'PLS2_onset_updated', 'PLS2_onset_best_sig', 'PLS2_kin_updated', 'PLS2_kin_best_sig'};
missing = required(~ismember(required, refTable.Properties.VariableNames));
if ~isempty(missing)
    error('csp_fig6g_encoding_categories:missingColumns', 'Reference table is missing required column(s): %s.', strjoin(missing, ', '));
end

%% ===================================================================
%% tag every Ref_table row with its dataset_id and condition (registry join)
%% ===================================================================
registry = csp_list_datasets();
refTable.dataset_id = repmat({''}, height(refTable), 1);
refTable.condition = repmat({''}, height(refTable), 1);
for r = 1:height(registry)
    legacyRecording = csp_legacy_recording_number(registry.recording_id{r});
    condLabel = csp_legacy_condition_label(registry.condition{r});
    match = strcmp(string(refTable.Mouse), string(registry.mouse_id{r})) & ...
        refTable.Recording == legacyRecording & strcmpi(string(refTable.Behavior), condLabel);
    refTable.dataset_id(match) = registry.dataset_id(r);
    refTable.condition(match) = registry.condition(r);
end

%% ===================================================================
%% amplitude-tracking lookup, gated on PLS2_kin_best_sig only (same as csp_fig6e_amplitude_tracking/26)
%% ===================================================================
significanceAlpha = 0.05;
kinRunTablesRoot = fullfile(p.runsRoot, '20260928_115738_kinematics_n2000', 'tables');
pairsTsv = fullfile(kinRunTablesRoot, 'kinematic_step_amplitude_pairs.tsv');
if ~isfile(pairsTsv)
    error('csp_fig6g_encoding_categories:noPairsTable', 'Expected kinematic_step_amplitude_pairs.tsv not found: %s', pairsTsv);
end
groupStats = readtable(pairsTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('csp_fig6g_encoding_categories: read %d PLS-kin+ (neuron, behaviour) pairs from %s\n', height(groupStats), pairsTsv);

neuronKey = strcat(groupStats.dataset_id, '#', string(groupStats.cluster_id));
uniqueNeurons = unique(neuronKey, 'stable');
neuronTracked = false(numel(uniqueNeurons), 1);
neuronDatasetId = cell(numel(uniqueNeurons), 1);
neuronClusterId = nan(numel(uniqueNeurons), 1);
for i = 1:numel(uniqueNeurons)
    rows = neuronKey == uniqueNeurons(i);
    neuronTracked(i) = any(groupStats.p_value(rows) < significanceAlpha & groupStats.r(rows) > 0);
    neuronDatasetId{i} = groupStats.dataset_id{find(rows, 1)};
    neuronClusterId(i) = groupStats.cluster_id(find(rows, 1));
end

%% ===================================================================
%% classify EVERY neuron in the full population (109 runway + 99 ladder)
%% ===================================================================
matched = ~strcmp(refTable.dataset_id, '');
R = refTable(matched, :);
nR = height(R);
onsetSig = R.PLS2_onset_updated & R.PLS2_onset_best_sig;
kinSig = R.PLS2_kin_updated & R.PLS2_kin_best_sig;
tracked = false(nR, 1);
for i = 1:nR
    if ~kinSig(i); continue; end
    key = strcmp(neuronDatasetId, R.dataset_id{i}) & neuronClusterId == R.Cluster_ID(i);
    if any(key)
        tracked(i) = neuronTracked(key);
    end
end

category = repmat({'non_encoder'}, nR, 1);
category(onsetSig & ~kinSig) = {'onset_plus_kin_minus'};
category(kinSig & ~tracked) = {'kin_plus_track_minus'};
category(kinSig & tracked) = {'kin_plus_track_plus'};

isCsn = R.optotagging == 1;
groupLabel = repmat({''}, nR, 1);
groupLabel(~isCsn & strcmp(R.condition, 'runway')) = {'non-CSn runway'};
groupLabel(isCsn & strcmp(R.condition, 'runway')) = {'CSn runway'};
groupLabel(~isCsn & strcmp(R.condition, 'ladder')) = {'non-CSn ladder'};
groupLabel(isCsn & strcmp(R.condition, 'ladder')) = {'CSn ladder'};

outT = table(R.dataset_id, R.condition, R.Cluster_ID, isCsn, onsetSig, kinSig, tracked, category, groupLabel, ...
    'VariableNames', {'dataset_id', 'condition', 'cluster_id', 'is_csn', 'onset_sig', 'kin_sig', ...
    'amplitude_tracked', 'category', 'group_label'});
outTsv = fullfile(figDir, 'fig6g_encoding_category_by_csn.tsv');
writetable(outT, outTsv, 'FileType', 'text', 'Delimiter', '\t');
fprintf('Saved: %s\n', outTsv);

%% ===================================================================
%% cross-tabulate: 4 groups x 4 categories
%% ===================================================================
groups = {'non-CSn runway', 'CSn runway', 'non-CSn ladder', 'CSn ladder'};
categories = {'non_encoder', 'kin_plus_track_plus', 'onset_plus_kin_minus', 'kin_plus_track_minus'};
categoryLabels = {'non-encoder', 'kin+ track+', 'onset+ kin-', 'kin+ track-'};
countMat = zeros(numel(groups), numel(categories));
for g = 1:numel(groups)
    for c = 1:numel(categories)
        countMat(g, c) = nnz(strcmp(outT.group_label, groups{g}) & strcmp(outT.category, categories{c}));
    end
end
nPerGroup = sum(countMat, 2);
pctMat = 100 * countMat ./ nPerGroup;

fprintf('\n=== counts (rows = groups, cols = %s) ===\n', strjoin(categoryLabels, ' | '));
disp(array2table(countMat, 'RowNames', groups, 'VariableNames', categoryLabels));
fprintf('\n=== %% within group ===\n');
disp(array2table(round(pctMat, 1), 'RowNames', groups, 'VariableNames', categoryLabels));

%% ===================================================================
%% FIGURE 27a: percentage-stacked bar, 4 groups x 4 categories
%% ===================================================================
style = csp_figure_style();
colors = [0.75 0.75 0.75;    % non-encoder (grey)
          0.20 0.60 0.35;    % kin+ track+ (green)
          0.30 0.45 0.75;    % onset+ kin- (blue)
          0.55 0.70 0.85];   % kin+ track- (light blue, close to onset+ kin-)

fh = csp_new_figure(style, 'Encoding category: non-CSn vs CSn', 'single', 0.85);
ax = axes(fh);
hold(ax, 'on');
b = bar(ax, categorical(groups, groups), pctMat, 'stacked', 'BarWidth', 0.6);
for c = 1:numel(categories)
    b(c).FaceColor = colors(c, :);
end
ylabel(ax, '% of neurons');
ylim(ax, [0 100]);
set(ax, 'XTickLabelRotation', 20, 'FontSize', style.font_size);
box(ax, 'off');
legend(ax, categoryLabels, 'Location', 'eastoutside', 'Box', 'off', 'FontSize', style.font_size - 1);

for g = 1:numel(groups)
    text(ax, g, 103, sprintf('n=%d', nPerGroup(g)), 'HorizontalAlignment', 'center', 'FontSize', style.font_size - 2);
end
ylim(ax, [0 108]);
sgtitle(fh, 'Encoding category by CSn status and task (full population)', 'FontSize', style.title_font_size);

outPathPng = fullfile(figDir, 'fig6ga_encoding_category_csn_vs_noncsn.png');
exportgraphics(fh, outPathPng, 'Resolution', 200, 'BackgroundColor', 'white');
fprintf('Saved: %s\n', outPathPng);
outPathPdf = fullfile(figDir, 'fig6ga_encoding_category_csn_vs_noncsn.pdf');
exportgraphics(fh, outPathPdf, 'ContentType', 'vector');
fprintf('Saved: %s\n', outPathPdf);
close(fh);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder (excludes any 'TO DELETE' archive).
function T = local_load_latest_ref_table(runsRoot)
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    copies = copies(~contains({copies.folder}, 'TO DELETE'));
    if isempty(copies)
        error('csp_fig6g_encoding_categories:noRefTable', 'No Ref_table_*.mat found under %s.', runsRoot);
    end
    [~, order] = sort({copies.name});
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end

