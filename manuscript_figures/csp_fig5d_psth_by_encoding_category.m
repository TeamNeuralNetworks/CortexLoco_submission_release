%% CSP_FIG5D_PSTH_BY_ENCODING_CATEGORY (formerly script39_psth_locked_vs_encoding_category_venn.m) -- How PSTH+ (event-locked) neurons split into time-encoders / angle-encoders / non-encoders, as a table + Venn
%
% POPULATION
%   Full population, n=109 runway / n=99 ladder (208 total). PSTH+ means
%   PSTH_onset_updated & PSTH_onset_sig_global (identical to the
%   PSTH_onset_best_sig definition; checked below).
%
% VENN
%   Three sets: PSTH+, time-encoders, angle-encoders. Time- and angle-encoders
%   are mutually exclusive by construction, so those two circles never touch;
%   each overlaps PSTH+. PSTH+ outside both = PSTH+ non-encoders. Circle areas
%   and the two overlap areas are proportional to their counts (one scale per
%   panel; the scale differs between panels).
%
% DATA SOURCE (READ, NOT REFIT)
%   - newest Ref_table_*.mat under csp_paths().runsRoot (PSTH significance)
%   - figures/fig6g_encoding_category_by_csn.tsv (per-neuron category; run
%     csp_fig6g_encoding_categories first if it is missing)
%
% OUTPUTS (figures/)
%   fig5d_psth_category_psth_locked_by_category.tsv       per-neuron record (durable)
%   fig5d_psth_category_psth_locked_summary.tsv           the table printed below
%   fig5d_psth_categorya_psth_locked_category_venn.png/.pdf  Venn, runway | ladder | pooled
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

p = csp_paths();
refTable = local_load_latest_ref_table(p.runsRoot);

%% tag every Ref_table row with its dataset_id and condition (registry join, as in csp_fig6g_encoding_categories)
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
R = refTable(~strcmp(refTable.dataset_id, ''), :);

%% attach the Fig. 6h category from csp_fig6g_encoding_categories's per-neuron table
category27 = fullfile(figDir, 'fig6g_encoding_category_by_csn.tsv');
if ~isfile(category27)
    error('csp_fig5d_psth_by_encoding_category:noCategoryTable', 'Run csp_fig6g_encoding_categories first: %s not found.', category27);
end
catT = readtable(category27, 'FileType', 'text', 'Delimiter', '\t');
[found, loc] = ismember(strcat(R.dataset_id, '#', string(R.Cluster_ID)), ...
    strcat(catT.dataset_id, '#', string(catT.cluster_id)));
if ~all(found)
    error('csp_fig5d_psth_by_encoding_category:joinFailed', '%d Ref_table neurons have no csp_fig6g_encoding_categories category.', nnz(~found));
end
R.category = catT.category(loc);

%% flag PSTH+ neurons and the three encoding groups
psthSig = R.PSTH_onset_updated & R.PSTH_onset_sig_global;
psthSigAlt = R.PSTH_onset_updated & R.PSTH_onset_best_sig;
fprintf('PSTH+ via sig_global: %d, via best_sig: %d, disagreeing neurons: %d\n', ...
    nnz(psthSig), nnz(psthSigAlt), nnz(psthSig ~= psthSigAlt));
isTime = ismember(R.category, {'onset_plus_kin_minus', 'kin_plus_track_minus'});
isAngle = strcmp(R.category, 'kin_plus_track_plus');
isNon = strcmp(R.category, 'non_encoder');

%% save the per-neuron record
outT = table(R.dataset_id, R.condition, R.Cluster_ID, psthSig, R.category, ...
    'VariableNames', {'dataset_id', 'condition', 'cluster_id', 'psth_sig', 'category'});
writetable(outT, fullfile(figDir, 'fig5d_psth_category_psth_locked_by_category.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% count the Venn regions per condition (runway, ladder, pooled)
conditions = {'runway', 'ladder', 'all'};
regionNames = {'psth_n', 'time_n', 'angle_n', 'psth_and_time', 'psth_and_angle', 'psth_only_nonenc', ...
    'time_only', 'angle_only', 'neither'};
counts = zeros(numel(conditions), numel(regionNames));
for c = 1:numel(conditions)
    if strcmp(conditions{c}, 'all')
        inCond = true(height(R), 1);
    else
        inCond = strcmp(R.condition, conditions{c});
    end
    counts(c, :) = [nnz(inCond & psthSig), nnz(inCond & isTime), nnz(inCond & isAngle), ...
        nnz(inCond & psthSig & isTime), nnz(inCond & psthSig & isAngle), nnz(inCond & psthSig & isNon), ...
        nnz(inCond & ~psthSig & isTime), nnz(inCond & ~psthSig & isAngle), nnz(inCond & ~psthSig & isNon)];
end
summaryT = array2table(counts, 'VariableNames', regionNames, 'RowNames', conditions);
summaryT.N = [nnz(strcmp(R.condition, 'runway')); nnz(strcmp(R.condition, 'ladder')); height(R)];
disp(summaryT);
writetable(summaryT, fullfile(figDir, 'fig5d_psth_category_psth_locked_summary.tsv'), ...
    'FileType', 'text', 'Delimiter', '\t', 'WriteRowNames', true);

%% draw the area-proportional Euler diagram (rectangles of equal height), one row per condition
% Circles cannot do this exactly: time- and angle-encoders are disjoint, yet each
% must overlap PSTH+ by a prescribed area. With rectangles of one common height
% every area is proportional to its width, so every set and overlap is exact.
% One horizontal scale (neurons per unit width) is shared by all three rows.
timeColor = [0.95 0.45 0.50];
angleColor = [0.20 0.60 0.35];
psthColor = [0.45 0.55 0.90];
fh = figure('Color', 'w', 'Position', [100 100 1500 760]);
ax = axes(fh);
hold(ax, 'on');
rowStep = 2.6;
barHeight = 0.9;
for c = 1:numel(conditions)
    n = cell2struct(num2cell(counts(c, :)), regionNames, 2);
    y0 = (numel(conditions) - c) * rowStep;

    %% x extents: time | psth+ | angle, laid out so time and angle never touch
    timeX = [0, n.time_only + n.psth_and_time];
    psthX = [n.time_only, n.time_only + n.psth_n];
    angleLeft = n.time_only + n.psth_n - n.psth_and_angle;
    angleX = [angleLeft, angleLeft + n.angle_n];

    %% draw the three rectangles
    % patch (not rectangle) so the face alpha is honoured and overlaps show as blended colours
    patch(ax, timeX([1 2 2 1]), y0 + barHeight*[0 0 1 1], timeColor, 'FaceAlpha', 0.45, 'EdgeColor', timeColor*0.7, 'LineWidth', 1.5);
    patch(ax, angleX([1 2 2 1]), y0 + barHeight*[0 0 1 1], angleColor, 'FaceAlpha', 0.55, 'EdgeColor', angleColor*0.7, 'LineWidth', 1.5);
    patch(ax, psthX([1 2 2 1]), y0 + barHeight*[0 0 1 1], psthColor, 'FaceAlpha', 0.30, 'EdgeColor', [0.2 0.3 0.6], 'LineWidth', 1.5);

    %% region counts at the centre of each region (bold = overlaps)
    yMid = y0 + barHeight / 2;
    xTimeOnly = n.time_only / 2;
    xLensT = n.time_only + n.psth_and_time / 2;
    xNon = n.time_only + n.psth_and_time + n.psth_only_nonenc / 2;
    xLensG = angleLeft + n.psth_and_angle / 2;
    xAngleOnly = angleLeft + n.psth_and_angle + n.angle_only / 2;
    text(ax, xTimeOnly, yMid, sprintf('%d', n.time_only), 'HorizontalAlignment', 'center', 'FontSize', 14);
    text(ax, xLensT, yMid, sprintf('%d', n.psth_and_time), 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
    text(ax, xNon, yMid, sprintf('%d', n.psth_only_nonenc), 'HorizontalAlignment', 'center', 'FontSize', 14, 'Color', [0.35 0.35 0.35]);
    text(ax, xNon, y0 - 0.12, 'PSTH+ non-enc.', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'FontSize', 9, 'Color', [0.35 0.35 0.35]);
    text(ax, xLensG, yMid, sprintf('%d', n.psth_and_angle), 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
    if n.angle_only < 8
        % sliver too narrow for its own count: write it to the right of the bar
        text(ax, angleX(2) + 1.5, yMid, sprintf('%d', n.angle_only), 'HorizontalAlignment', 'left', 'FontSize', 14);
    else
        text(ax, xAngleOnly, yMid, sprintf('%d', n.angle_only), 'HorizontalAlignment', 'center', 'FontSize', 14);
    end

    %% set labels above each rectangle
    text(ax, mean(timeX), y0 + barHeight + 0.1, sprintf('Time-encoders (n=%d)', n.time_n), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontSize', 11, 'Color', timeColor*0.6);
    text(ax, mean(psthX), y0 + barHeight + 0.55, sprintf('PSTH+ (event-locked) (n=%d)', n.psth_n), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontSize', 11, 'Color', [0.2 0.3 0.6]);
    text(ax, mean(angleX), y0 + barHeight + 0.1, sprintf('Angle-encoders (n=%d)', n.angle_n), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom', 'FontSize', 11, 'Color', angleColor*0.6);
    text(ax, -2, yMid, sprintf('%s\nN=%d', conditions{c}, summaryT.N(c)), 'HorizontalAlignment', 'right', 'FontSize', 13, 'FontWeight', 'bold');
end
xlim(ax, [-22 max(counts(:, 4)) + max(counts(:, 7)) + max(counts(:, 5)) + 20]);
ylim(ax, [-0.7, (numel(conditions) - 1) * rowStep + barHeight + 1.2]);
axis(ax, 'off');
title(ax, 'PSTH+ neurons by encoding category (area = number of neurons, same scale in every row)', 'FontSize', 13);
exportgraphics(fh, fullfile(figDir, 'fig5d_psth_categorya_psth_locked_category_venn.png'), 'Resolution', 200, 'BackgroundColor', 'white');
exportgraphics(fh, fullfile(figDir, 'fig5d_psth_categorya_psth_locked_category_venn.pdf'), 'ContentType', 'vector');
close(fh);

%% LOCAL FUNCTIONS

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder (excludes any 'TO DELETE' archive).
function T = local_load_latest_ref_table(runsRoot)
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    copies = copies(~contains({copies.folder}, 'TO DELETE'));
    if isempty(copies)
        error('csp_fig5d_psth_by_encoding_category:noRefTable', 'No Ref_table_*.mat found under %s.', runsRoot);
    end
    [~, order] = sort({copies.name});
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end
