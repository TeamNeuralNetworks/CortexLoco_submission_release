%% CSP_FIG6B_ONSET_VS_KINEMATICS_OVERLAP (formerly script11_pls_onset_vs_kinematics_neuron_pie.m) -- PLS2-onset vs PLS2-kinematics: neuron-level agreement pie
%
% best_sig (not sig_global) is what the user asked for; in practice the two
% are equivalent for this classification -- csp_preferred_behaviour_index.m
% picks the best-scoring SIGNIFICANT behaviour whenever any exists, and only
% falls back to the best-scoring behaviour overall (necessarily non-
% significant) when none does, so best_sig == any(sig_by_behavior) ==
% sig_global row by row. This script uses best_sig directly, as named.
%
% There is already a validated production figure for this exact comparison
% (csp_fig_pls_onset_kinematics_agreement.m / csp_run_pls_onset_kinematics_agreement.m,
% via PLS2_onset_sig_global / PLS2_kin_sig_global) -- not reused here because
% it uses a different pie style/colour convention (green match/mismatch) than
% the fig5iv style this script was asked to match, and no "Match/Mismatch"
% framing is wanted here, just the plain Onset-only/Both/Kinematics-only/
% Neither split.
%
% DATA SOURCE: Ref_table_260928_122147.mat, from the
% 20260928_115738_kinematics_n2000 run -- the newest locally available table
% with both PLS2_onset_* and PLS2_kin_* populated (the kinematics batch runs
% after onset and carries onset's columns forward). Originally pointed at
% 20260910_095646_kinematics_fwhm_n2000_jointnull_driving (the only run with
% both columns available at the time); updated 2026-09-30 to the
% 20260928_115738_kinematics_n2000 run once it was verified to reproduce the
% same numbers (rerun comparison of 2026-09-28 against 2026-09-25).
% Loaded by its explicit run folder name, not "newest ref table", so this
% script keeps pointing at the same table even after a later run is added.
%
% FULL-POPULATION FRAMING (same convention as script5's fig5i/fig5iv and
% script9): neurons excluded by the onset or kinematics batch's own minimum-
% spike-count gate (NOT PLS2_onset_updated or NOT PLS2_kin_updated) are never
% scored by either model, so they are folded into 'Neither significant'
% rather than dropped from the denominator -- the pie always reads out of the
% full recorded population (109 Runway / 99 Ladder), not just the neurons
% both models happened to be fit for.
%
% OUTPUT (figures/)
%   fig6b_pls_onset_vs_kinematics_neuron_pie.pdf/.png
%       Runway + Ladder neuron-level pies, full recorded population.
%
% Author: Matilde Cordero-Erausquin

%% setup
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end
style = csp_figure_style();

%% load the explicit run's reference table (not "newest" -- see header)
p = csp_paths();
T = local_load_run_ref_table(p.runsRoot, '20260928_115738_kinematics_n2000');

taskSpecs = struct('label', {'Runway', 'Ladder'}, 'behavior', {'Catwalk', 'Ladder'});

%% ===================================================================
%% neuron-level counts: Onset-only / Both / Kinematics-only / Neither,
%% full recorded population per task
%% ===================================================================
rawCounts = zeros(numel(taskSpecs), 4);   % [both, onset_only, kin_only, neither]
nTotalByTask = zeros(numel(taskSpecs), 1);
for i = 1:numel(taskSpecs)
    inTask = strcmp(T.Behavior, taskSpecs(i).behavior);
    nTotalByTask(i) = nnz(inTask);

    hasBoth = inTask & T.PLS2_onset_updated & T.PLS2_kin_updated;
    onsetSig = T.PLS2_onset_best_sig(hasBoth);
    kinSig = T.PLS2_kin_best_sig(hasBoth);

    both = nnz(onsetSig & kinSig);
    onsetOnly = nnz(onsetSig & ~kinSig);
    kinOnly = nnz(~onsetSig & kinSig);
    neither = nnz(~onsetSig & ~kinSig);

    %% fold neurons either batch's <20-spike gate excluded into 'neither'
    nMissing = nTotalByTask(i) - nnz(hasBoth);
    neither = neither + nMissing;

    rawCounts(i, :) = [both, onsetOnly, kinOnly, neither];
    fprintf('%s (n=%d total, %d scored by both models): both=%d, onset-only=%d, kin-only=%d, neither=%d\n', ...
        taskSpecs(i).label, nTotalByTask(i), nnz(hasBoth), both, onsetOnly, kinOnly, neither);
end

%% reorder to [onset-only, both, kin-only, neither] -- same convention (and
%% same hex colours) as script5's fig5i/fig5iv PSTH-vs-PLS2 pies
stackOrder = [2 1 3 4];
hexColors = {'FEBFDB', 'AFA7BC', 'AEDCC1', 'DBD2EB'};   % onset-only, both, kin-only, neither
stackColors = cell2mat(cellfun(@(h) reshape(sscanf(h, '%2x%2x%2x') / 255, 1, 3), ...
    hexColors(:), 'UniformOutput', false));
legendNames = {'Onset only', 'Both significant', 'Kinematics only', 'Neither significant'};
Mcounts = rawCounts(:, stackOrder);

%% ===================================================================
%% figure 11: neuron-level pie, one tile per task, full recorded population
%% ===================================================================
fig = csp_new_figure(style, 'PLS2-onset vs PLS2-kinematics, neuron level (pie)', 'double', 0.6);
tl = tiledlayout(1, numel(taskSpecs), 'Padding', 'compact', 'TileSpacing', 'compact');
for i = 1:numel(taskSpecs)
    counts = Mcounts(i, :);
    keep = counts > 0;
    pct = 100 * counts / sum(counts);
    sliceLabels = arrayfun(@(n, p) sprintf('%d (%.0f%%)', n, p), counts(keep), pct(keep), ...
        'UniformOutput', false);
    ax = nexttile;
    ph = pie(ax, counts(keep), sliceLabels);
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
    title(ax, sprintf('%s (n=%d total)', taskSpecs(i).label, nTotalByTask(i)), ...
        'FontSize', style.title_font_size);
end
lh = legend(legendNames, 'Location', 'southoutside', 'Orientation', 'horizontal', ...
    'Box', 'off', 'Interpreter', 'none', 'FontSize', style.font_size - 1);
lh.Layout.Tile = 'south';
title(tl, 'PLS2-onset vs PLS2-kinematics, neuron level -- full population', ...
    'FontSize', style.title_font_size);

outPathPdf = fullfile(figDir, 'fig6b_pls_onset_vs_kinematics_neuron_pie.pdf');
local_safe_export(fig, outPathPdf, 'ContentType', 'vector');
outPathPng = fullfile(figDir, 'fig6b_pls_onset_vs_kinematics_neuron_pie.png');
local_safe_export(fig, outPathPng, 'Resolution', 200);
close(fig);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_SAFE_EXPORT exportgraphics that warns instead of aborting on a locked file.
% Same rationale as script5's local_safe_export: a figure PDF/PNG open in
% another app cannot be overwritten -- skip just that file and continue.
function local_safe_export(figHandle, outPath, varargin)
    try
        exportgraphics(figHandle, outPath, varargin{:});
        fprintf('Saved: %s\n', outPath);
    catch err
        warning('local_safe_export:writeFailed', ...
            'Could not write %s (%s) -- likely open in another program; skipped.', outPath, err.message);
    end
end

%% LOCAL_LOAD_RUN_REF_TABLE This run's own Ref_table_*.mat (there is exactly one per run's tables/ folder).
function T = local_load_run_ref_table(runsRoot, runId)
    matches = dir(fullfile(char(runsRoot), runId, 'tables', 'Ref_table_*.mat'));
    if isempty(matches)
        error('csp_fig6b_onset_vs_kinematics_overlap:noRefTable', ...
            'No Ref_table_*.mat found under %s.', fullfile(char(runsRoot), runId, 'tables'));
    end
    if numel(matches) > 1
        error('csp_fig6b_onset_vs_kinematics_overlap:ambiguousRefTable', ...
            'Multiple Ref_table_*.mat found under %s; expected exactly one.', ...
            fullfile(char(runsRoot), runId, 'tables'));
    end
    tablePath = fullfile(matches(1).folder, matches(1).name);
    fprintf('Loading reference table: %s\n', tablePath);
    loaded = load(tablePath, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end
