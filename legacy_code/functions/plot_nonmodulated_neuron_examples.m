function nSelected = plot_nonmodulated_neuron_examples(outDir, recording, WGO, clusters, FRmean, tablePath, stepsZ, stepsTime, stepsX, stepsY, stepSpikes, refStep)
% Export PDFs for neurons that are not stride modulated (MI <= 50), phase locked
% (Phaselock_metricP >= 0.05) nor event locked (no 1 in PSTH_onset_sig_by_behavior),
% as classified in the eventlock PSTH table; no spike-count threshold.
% Raster/PSTH/polar figures come straight from FRalignStepsDTW, called on the selected neurons only.
% Also saves all steps concatenated in time with each neuron's spikes, to pick a segment.

persistent T tableKey
if isempty(T) || ~strcmp(tableKey, tablePath)
    S = load(tablePath, 'No_SS_Cluster_ID_Table');
    T = S.No_SS_Cluster_ID_Table;
    tableKey = tablePath;
end

if ~exist(outDir, 'dir'), mkdir(outDir); end
nBins = size(FRmean, 2);
mrgPhase = round(nBins/12);
miThresh = 50;

sel = [];
for clu = 1:numel(clusters)
    row = find(T.Cluster_ID == clusters(clu) & T.Recording == recording & strcmp(T.Behavior, WGO), 1);
    if isempty(row), continue, end
    v = T.PSTH_onset_sig_by_behavior{row};
    if any(v(:) == 1) || T.Phaselock_metricP(row) < 0.05, continue, end

    mv = FRmean(clu,:);
    [~, pk] = max(mv);
    winIdx = max(1, pk-mrgPhase):min(nBins, pk+mrgPhase);
    xs = sort(mv);
    BL = mean(xs(1:floor(nBins/3)));
    MI = (1 - BL/mean(mv(winIdx))) * 100;
    if ~(MI > miThresh), sel(end+1) = clu; end %#ok<AGROW> % NaN MI (no spikes) counts as not modulated, as in Analysis_stride_mod
end
nSelected = numel(sel);
if nSelected == 0, return, end

prevVis = get(groot, 'DefaultFigureVisible');
set(groot, 'DefaultFigureVisible', 'off');
restoreVis = onCleanup(@() set(groot, 'DefaultFigureVisible', prevVis));

FRalignStepsDTW(stepsZ, stepsTime, stepsX, stepSpikes(sel,:), clusters(sel), refStep, stepsY, true);

base = sprintf('%s_rec%d', lower(WGO), recording);
figRaster = findobj('Type', 'figure', 'Name', 'FRalignStepsDTW warped spike raster and PSTH');
figPolar = findobj('Type', 'figure', 'Name', 'FRalignStepsDTW phase polar plots');
exportgraphics(figRaster(1), fullfile(outDir, [base '_raster_psth.pdf']), 'ContentType', 'vector');
exportgraphics(figPolar(1), fullfile(outDir, [base '_polar.pdf']), 'ContentType', 'vector');
close([figRaster; figPolar]);

% Steps concatenated in recording time order
numSteps = numel(stepsZ);
[~, timeOrder] = sort(cellfun(@(t) t(1), stepsTime));
gap = 0.1;
xOffset = zeros(1, numSteps); cursor = 0;
for k = 1:numSteps
    i = timeOrder(k);
    xOffset(i) = cursor - stepsTime{i}(1);
    cursor = cursor + (stepsTime{i}(end) - stepsTime{i}(1)) + gap;
end

fig = figure('Color','w','Units','centimeters','Position',[2 2 60 4 + 3*numel(sel)]);
tl = tiledlayout(fig, numel(sel) + 1, 1, 'TileSpacing','compact','Padding','compact');
ax = nexttile(tl); hold(ax,'on');
for i = 1:numSteps
    plot(ax, stepsTime{i} + xOffset(i), stepsZ{i}, 'k', 'LineWidth', 0.8);
end
xlim(ax, [0 cursor]); ylabel(ax, 'Foot Z'); title(ax, sprintf('%s rec %d: all steps concatenated', WGO, recording));
for n = 1:numel(sel)
    ax2 = nexttile(tl); hold(ax2,'on');
    for i = 1:numSteps
        st = stepSpikes{sel(n),i}(:)' + xOffset(i);
        plot(ax2, [st; st], repmat([0; 1], 1, numel(st)), 'k', 'LineWidth', 0.5);
    end
    xlim(ax2, [0 cursor]); ylim(ax2, [0 1]); yticks(ax2, []); ylabel(ax2, sprintf('clu %d', clusters(sel(n))));
end
linkaxes(findobj(fig, 'Type', 'axes'), 'x');
xlabel(ax2, 'Concatenated step time (s)');
exportgraphics(fig, fullfile(outDir, [base '_steps_concatenated.pdf']), 'ContentType', 'vector');
close(fig);

fprintf('%s rec %d: non stride/phase/event neurons (cluster IDs): %s\n', WGO, recording, mat2str(clusters(sel)));
end
