%% CSP_EDFIG5C_ONSET_VS_EVENT_KERNEL_OVERLAP (formerly script45_plsonset_vs_event_kernel_overlap_donuts.m) -- Overlap between PLS-onset+ and event-kernel+ (reverse model) neurons, as 4 pie charts
%
% DEFINITIONS
%   PLS-onset+     onset_sig of csp_fig6g_encoding_categories (Fig. 6h)
%   event-kernel+  window contains both leading PLS peaks AND whole-model
%                  coupling significant (csp_edfig5c_event_kernel_events_per_neuron TSV, includes the one
%                  "ambiguous" neuron per task with no significant event
%                  channel, n_events = 0).
%   NB the event-kernel+ set is NOT a subset of PLS-onset+.
%
% METHOD: READ, NOT REFIT. Run csp_fig6g_encoding_categories and csp_edfig5c_event_kernel_events_per_neuron first.
%
% OUTPUTS (figures/)
%   edfig5cc_plsonset_vs_event_kernel_pie.png/.pdf
%   edfig5c_plsonset_vs_event_kernel_per_neuron.tsv   per-neuron flags (durable)
%   edfig5c_plsonset_vs_event_kernel_summary.tsv      counts per task
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
catFile = fullfile(figDir, 'fig6g_encoding_category_by_csn.tsv');
kernelFile = fullfile(figDir, 'edfig5c_kernel_nevents_per_neuron.tsv');
for f = {catFile, kernelFile}
    if ~isfile(f{1})
        error('csp_edfig5c_onset_vs_event_kernel_overlap:missingInput', 'Run csp_fig6g_encoding_categories and csp_edfig5c_event_kernel_events_per_neuron first: %s not found.', f{1});
    end
end

%% flag PLS-onset+ and event-kernel+ for every neuron
catT = readtable(catFile, 'FileType', 'text', 'Delimiter', '\t');
kernelT = readtable(kernelFile, 'FileType', 'text', 'Delimiter', '\t');
neuronKey = strcat(catT.dataset_id, '#', string(catT.cluster_id));
plsOnset = logical(catT.onset_sig);
kernelPos = ismember(neuronKey, strcat(kernelT.dataset_id, '#', string(kernelT.cluster_id)));
if nnz(kernelPos) ~= height(kernelT)
    error('csp_edfig5c_onset_vs_event_kernel_overlap:joinFailed', '%d event-kernel+ neurons are missing from the csp_fig6g_encoding_categories table.', height(kernelT) - nnz(kernelPos));
end

%% save the per-neuron record
perNeuron = table(catT.dataset_id, catT.condition, catT.cluster_id, plsOnset, kernelPos, ...
    'VariableNames', {'dataset_id', 'condition', 'cluster_id', 'pls_onset_sig', 'event_kernel_sig'});
writetable(perNeuron, fullfile(figDir, 'edfig5c_plsonset_vs_event_kernel_per_neuron.tsv'), 'FileType', 'text', 'Delimiter', '\t');

%% count the overlap per task
tasks = {'runway', 'ladder'};
taskTitles = {'Runway', 'Ladder'};
counts = zeros(numel(tasks), 4);       % [both, PLS-onset only, kernel only, neither]
records = {};
for t = 1:numel(tasks)
    inTask = strcmp(catT.condition, tasks{t});
    counts(t, :) = [nnz(inTask & plsOnset & kernelPos), nnz(inTask & plsOnset & ~kernelPos), ...
        nnz(inTask & ~plsOnset & kernelPos), nnz(inTask & ~plsOnset & ~kernelPos)];
    nOnset = counts(t, 1) + counts(t, 2);
    nKernel = counts(t, 1) + counts(t, 3);
    fprintf('%s: N=%d | PLS-onset+ %d | event-kernel+ %d | both %d | onset only %d | kernel only %d | neither %d\n', ...
        tasks{t}, nnz(inTask), nOnset, nKernel, counts(t, :));
    fprintf('   event-kernel+ among PLS-onset+: %.1f%% | PLS-onset+ among event-kernel+: %.1f%%\n', ...
        100 * counts(t, 1) / nOnset, 100 * counts(t, 1) / nKernel);
    records(end+1, :) = {tasks{t}, nnz(inTask), nOnset, nKernel, counts(t, :), ...
        100 * counts(t, 1) / nOnset, 100 * counts(t, 1) / nKernel}; %#ok<AGROW>
end
summaryT = table(string(records(:, 1)), cell2mat(records(:, 2)), cell2mat(records(:, 3)), cell2mat(records(:, 4)), ...
    cell2mat(records(:, 5)), cell2mat(records(:, 6)), cell2mat(records(:, 7)), ...
    'VariableNames', {'condition', 'n_neurons', 'n_pls_onset', 'n_event_kernel', 'both_onlyOnset_onlyKernel_neither', ...
    'pct_kernel_among_onset', 'pct_onset_among_kernel'});
writetable(summaryT, fullfile(figDir, 'edfig5c_plsonset_vs_event_kernel_summary.tsv'), 'FileType', 'text', 'Delimiter', '\t');



%% draw one pie per task, full population (same order and colours as script11)
style = csp_figure_style();
stackOrder = [2 1 3 4];                    % counts are [both, onset only, kernel only, neither] -> [onset only, both, kernel only, neither]
hexColors = {'FEBFDB', 'AFA7BC', 'AEDCC1', 'DBD2EB'};
stackColors = cell2mat(cellfun(@(h) reshape(sscanf(h, '%2x%2x%2x') / 255, 1, 3), hexColors(:), 'UniformOutput', false));
legendNames = {'PLS-onset only', 'Both significant', 'Event-kernel only', 'Neither significant'};
fig = csp_new_figure(style, 'PLS-onset vs event-kernel neuron level (pie)', 'double', 0.6);
tl = tiledlayout(1, numel(tasks), 'Padding', 'compact', 'TileSpacing', 'compact');
for t = 1:numel(tasks)
    sliceCounts = counts(t, stackOrder);
    keep = sliceCounts > 0;
    pct = 100 * sliceCounts / sum(sliceCounts);
    sliceLabels = arrayfun(@(n, p) sprintf('%d (%.0f%%)', n, p), sliceCounts(keep), pct(keep), 'UniformOutput', false);
    ax = nexttile;
    ph = pie(ax, sliceCounts(keep), sliceLabels);
    patchHandles = findobj(ph, 'Type', 'Patch');
    keepColors = stackColors(keep, :);
    for k = 1:numel(patchHandles)
        patchHandles(k).FaceColor = keepColors(k, :);
        patchHandles(k).EdgeColor = 'w';
        patchHandles(k).LineWidth = 1;
    end
    textHandles = findobj(ph, 'Type', 'Text');
    for k = 1:numel(textHandles)
        textHandles(k).FontSize = style.font_size - 1;
    end
    title(ax, sprintf('%s (n=%d total)', taskTitles{t}, sum(counts(t, :))), 'FontSize', style.title_font_size);
end
lh = legend(legendNames, 'Location', 'southoutside', 'Orientation', 'horizontal', 'Box', 'off', 'Interpreter', 'none', 'FontSize', style.font_size - 1);
lh.Layout.Tile = 'south';
title(tl, 'PLS-onset vs event-kernel, neuron level -- full population', 'FontSize', style.title_font_size);
exportgraphics(fig, fullfile(figDir, 'edfig5cc_plsonset_vs_event_kernel_pie.png'), 'Resolution', 200);
exportgraphics(fig, fullfile(figDir, 'edfig5cc_plsonset_vs_event_kernel_pie.pdf'), 'ContentType', 'vector');
close(fig);
