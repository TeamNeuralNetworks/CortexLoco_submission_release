%% CSP_FIG1C_EDFIG1B_WAVEFORMS (formerly Waveform_analysis_opto.m, branch cleanup_v2) -- Waveforms, depths and probe positions of the units, Fig. 1c and Ext. Data Fig. 1b
%
% The average waveform of every unit is the WF column of the frozen reference
% table (101 samples at 20 kHz, -40 to +60 samples around the spike, normalised
% as in plot_waveforms.m); the raw recordings are not needed. A unit recorded in
% both tasks appears in two rows of the table and is counted once, on its first
% row with a valid waveform. Units with no valid waveform in any row are left out
% (reported in the log).
%
% Not ported from Waveform_analysis_opto.m: the firing-rate comparison between
% locomotion and open field, the burst-index histograms and the elbow plots, none
% of which is a panel of the manuscript; the injection-site contours, which read
% .xlsx files that are not part of the data release.
%
% OUTPUTS (written next to this script, in figures/)
%   fig1c_average_waveform.pdf/.png      mean +/- SD of the normalised waveforms
%   fig1c_depth_per_mouse.pdf/.png       depth of every unit per mouse, tagged units in green
%   fig1c_probe_positions.pdf/.png       ML against AP position of each mouse's probe
%   edfig1b_waveform_features.pdf/.png   k-means clusters of the waveforms (3 PCs,
%       cluster waveforms) and the half-amplitude duration against the
%       trough-to-peak time of every unit, tagged units circled
%   edfig1b_waveform_features.tsv        the same numbers, one row per unit
%
% Author: Charlotte Bichara

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
set(0, 'DefaultFigureVisible', 'off');

fs = 20000;                         % ephys sampling rate (Hz)
nClusters = 3;                      % k-means clusters of the waveforms
varianceThreshold = 90;             % % of variance kept by the PCA
interpFactor = 10;                  % upsampling of the waveform for the Buzsaki features
T = csp_load_reference_table('eventlock_psth_table_4eventsPAPER2.mat');

%% one row per unit: first row with a valid waveform
mouse = string(T.Mouse);
unitKey = mouse + "_" + string(T.Recording) + "_" + string(T.Cluster_ID);
validWF = cellfun(@(x) ~isempty(x) && ~all(isnan(x(:))), T.WF);
[uKeys, ~, grp] = unique(unitKey, 'stable');
firstRow = nan(numel(uKeys), 1);
for u = 1:numel(uKeys)
    r = find(grp == u & validWF, 1);
    if ~isempty(r); firstRow(u) = r; end
end
keep = ~isnan(firstRow);
rows = firstRow(keep);
fprintf('%d units in the table, %d with a valid waveform (%d without)\n', ...
    numel(uKeys), nnz(keep), nnz(~keep));

WF = cell2mat(cellfun(@(x) x(:)', T.WF(rows), 'UniformOutput', false));
unitMouse = mouse(rows);
% a unit is tagged when any of its rows is (the flag is per unit)
tagged = false(nnz(keep), 1);
kk = find(keep);
for i = 1:numel(kk)
    tagged(i) = any(T.optotagging(grp == kk(i)) == 1);
end
coords = cell2mat(cellfun(@(c) c(:)', T.Coordinates(rows), 'UniformOutput', false));
depthUm = coords(:, 1);             % corrected depth (um, negative below the surface)
mlAP = coords(:, 2:3);              % ML, AP position of the probe (mm)
nUnits = size(WF, 1);
timeMs = ((1:size(WF, 2)) - 41) / fs * 1000;   % sample 41 is the spike time (window -40 to +60)

%% Fig. 1c: average waveform
fig = figure('Color', 'w', 'Position', [100 100 450 400]);
m = mean(WF, 1); sd = std(WF, 0, 1);
hold on
fill([timeMs, fliplr(timeMs)], [m + sd, fliplr(m - sd)], [0.2 0.4 1], 'FaceAlpha', 0.25, 'EdgeColor', 'none');
plot(timeMs, m, 'b', 'LineWidth', 2);
xlabel('Time from spike (ms)'); ylabel('Normalised amplitude');
title(sprintf('Average waveform (n = %d units)', nUnits));
box off
local_save(fig, figDir, 'fig1c_average_waveform');

%% Fig. 1c: depth of the units per mouse
fig = figure('Color', 'w', 'Position', [100 100 600 450]);
[mice, ~, mIdx] = unique(unitMouse, 'stable');
hold on
scatter(mIdx(~tagged), depthUm(~tagged), 20, [0.5 0.5 0.5], 'filled', 'jitter', 'on', 'jitterAmount', 0.15);
scatter(mIdx(tagged), depthUm(tagged), 20, 'g', 'filled', 'jitter', 'on', 'jitterAmount', 0.15);
xlim([0 numel(mice) + 1]); xticks(1:numel(mice)); xticklabels("Mouse " + mice);
ylim([-1300 0]); ylabel('Depth (\mum)'); title('Depth of the units (tagged: green)');
box off
local_save(fig, figDir, 'fig1c_depth_per_mouse');

%% Fig. 1c: probe positions
fig = figure('Color', 'w', 'Position', [100 100 450 450]);
hold on
cols = lines(numel(mice));
for k = 1:numel(mice)
    p = mlAP(mIdx == k, :);
    scatter(median(p(:, 1)), median(p(:, 2)), 30, cols(k, :), 'filled');
end
scatter(0, 0, 40, 'k', 'x');
legend([cellstr("Mouse " + mice); {'bregma'}], 'Location', 'eastoutside', 'Box', 'off');
xlabel('ML (mm)'); ylabel('AP (mm)'); title('Probe positions'); axis equal; grid on
local_save(fig, figDir, 'fig1c_probe_positions');

%% ED1b: PCA and k-means of the waveforms (rng default, 10 replicates, as in the script)
[~, score, ~, ~, explained] = pca(WF);
numPCs = find(cumsum(explained) >= varianceThreshold, 1);
reduced = score(:, 1:numPCs);
rng('default');
[clusterIdx, ~] = kmeans(reduced, nClusters, 'Replicates', 10, 'Start', 'plus');
clusterColors = lines(nClusters);
fprintf('PCA: %d components keep %d %% of the variance\n', numPCs, varianceThreshold);

%% ED1b: half-amplitude duration and trough-to-peak time of every unit
halfAmpMs = nan(nUnits, 1);
peakTroughMs = nan(nUnits, 1);
skipped = false(nUnits, 1);
for i = 1:nUnits
    wf = WF(i, :);
    tOrig = 1:numel(wf);
    tInterp = linspace(1, numel(wf), numel(wf) * interpFactor);
    wfI = interp1(tOrig, wf, tInterp, 'pchip');

    % trough, then the peaks around it
    [~, locMin] = min(wfI);
    if locMin > 46 * interpFactor
        skipped(i) = true; continue
    end
    [~, locPeaks] = findpeaks(wfI, 'MinPeakHeight', 0.5, 'MinPeakProminence', 0.2);
    if numel(locPeaks) == 1
        locPeaks = [];
        [~, locPeaks(1)] = max(wfI(1:locMin));
        [~, locPeaks(2)] = max(wfI(locMin:end));
        locPeaks(2) = locMin + locPeaks(2);
    end
    if any(locPeaks > 80 * interpFactor) || numel(locPeaks) ~= 2
        skipped(i) = true; continue
    end

    % half-amplitude crossings on each side of the trough
    halfAmp = (wfI(locMin) + wfI(locPeaks(1))) / 2;
    [~, h1] = min(abs(wfI(1:locMin) - halfAmp));
    [~, h2] = min(abs(wfI(locMin:locPeaks(2)) - halfAmp));
    h2 = h2 + locMin;
    halfAmpMs(i) = 1000 * (h2 - h1) / (fs * interpFactor);
    peakTroughMs(i) = 1000 * (locPeaks(2) - locMin) / (fs * interpFactor);
end
fprintf('Buzsaki features: %d units kept, %d skipped (waveform problem)\n', nnz(~skipped), nnz(skipped));

%% ED1b figure
fig = figure('Color', 'w', 'Position', [100 100 1500 450]);
subplot(1, 3, 1); hold on
for c = 1:nClusters
    sel = clusterIdx == c;
    scatter3(score(sel, 1), score(sel, 2), score(sel, 3), 25, clusterColors(c, :), 'filled');
end
scatter3(score(tagged, 1), score(tagged, 2), score(tagged, 3), 40, 'k');
xlabel(sprintf('PC1 %d %%', round(explained(1)))); ylabel(sprintf('PC2 %d %%', round(explained(2))));
zlabel(sprintf('PC3 %d %%', round(explained(3)))); view(3); grid on; title('Waveforms: PCA');

subplot(1, 3, 2); hold on
for c = 1:nClusters
    plot(timeMs, WF(clusterIdx == c, :)', 'Color', [clusterColors(c, :) 0.25]);
end
for c = 1:nClusters
    plot(timeMs, mean(WF(clusterIdx == c, :), 1), 'k', 'LineWidth', 2);
end
xlabel('Time from spike (ms)'); ylabel('Normalised amplitude'); title('k-means clusters'); box off

subplot(1, 3, 3); hold on
for c = 1:nClusters
    sel = clusterIdx == c;
    scatter(halfAmpMs(sel), peakTroughMs(sel), 25, clusterColors(c, :), 'filled');
end
scatter(halfAmpMs(tagged), peakTroughMs(tagged), 40, 'k');
xlabel('Half-amplitude duration (ms)'); ylabel('Trough to peak time (ms)');
title(sprintf('Buzsaki ratio (n = %d units)', nnz(~skipped))); box off
local_save(fig, figDir, 'edfig1b_waveform_features');

%% table
out = table(unitMouse, T.Recording(rows), T.Cluster_ID(rows), tagged, depthUm, clusterIdx, ...
    halfAmpMs, peakTroughMs, skipped, ...
    'VariableNames', {'mouse', 'recording', 'cluster_id', 'optotagged', 'depth_um', ...
    'waveform_cluster', 'half_amplitude_ms', 'trough_to_peak_ms', 'skipped'});
writetable(out, fullfile(figDir, 'edfig1b_waveform_features.tsv'), 'FileType', 'text', 'Delimiter', '\t');
fprintf('units per k-means cluster: %s; tagged units: %d\n', mat2str(histcounts(clusterIdx, 0.5:nClusters + 0.5)), nnz(tagged));

%% LOCAL_SAVE Write one figure as PDF and PNG, then close it.
function local_save(fig, figDir, name)
    exportgraphics(fig, fullfile(figDir, [name '.pdf']), 'ContentType', 'vector');
    exportgraphics(fig, fullfile(figDir, [name '.png']), 'Resolution', 150);
    close(fig);
end
