%% CSP_FIG5G_EVENT_KERNEL_PREDICTOR_EVENT (formerly script1_event_kernel_population.m) -- Event-kernel (positioned): how many neurons are significant, and for which event?
%
% QUESTION
%   Among ALL recorded onset neurons (109 in runway/Catwalk, 99 in ladder --
%   the reference table's total row count per task), how many are event-kernel
%   positive (the whole-channel model clears its null), and for the positive
%   ones, which single step-event channel best explains them?
%
% WHY "FULL POPULATION" AND NOT JUST THE ANALYSED SUBSET
%   The onset batch (csp_run_onset_batch) only analyses neurons with >= a
%   minimum spike count; neurons below that are never scored by any model.
%   Silently using "89 analysed neurons" as if it were the whole population
%   would hide that ~18-20 neurons per task were excluded before any model
%   ever ran. This script keeps every recorded neuron in the denominator and
%   makes that exclusion its own explicit category instead.
%
% THE THREE-LEVEL EXCLUSION HIERARCHY (per task, out of the total row count)
%   1. Excluded a priori, <20 spikes
%        = NOT PLS2_onset_updated (the onset batch's min-spike-count gate;
%          confirmed against the user's own count: 18 runway / 20 ladder)
%   2. Analysed, but event-kernel (positioned) could not attribute it
%        = PLS2_onset_updated & NOT onset_residuals_positioned_updated
%        WHY: the "positioned" event-kernel places its response window around
%        a neuron's two leading PLS peaks. When no window placement can
%        contain both, csp_event_kernel_results_to_records.m deliberately
%        omits that neuron from the export (window_contains_top2 == 0) rather
%        than report an attribution the method itself does not trust. THIS
%        WAS PREVIOUSLY MISDIAGNOSED (in an earlier version of this analysis)
%        as a reference-table join bug and "corrected" by bypassing it -- that
%        correction was wrong and has been reverted. This exclusion is kept.
%   3. Event-kernel tested (window valid), not significant
%        = onset_residuals_positioned_updated & NOT onset_residuals_positioned_full_sig
%   4. Event-kernel tested AND significant (the whole-model null clears)
%        = onset_residuals_positioned_full_sig
%        Split by best explaining channel: among the (up to 4) step-event
%        channels with a significant UNIQUE contribution
%        (onset_residuals_positioned_sig_by_behavior), the one with the
%        largest unique EV (csp_preferred_behaviour_index, the same
%        significance-aware argmax the reference table itself was built
%        with). A significant neuron with no single significant channel
%        (whole model coupled to the step cycle, but no event stands out --
%        see csp_fig_kernel_partition.m's "grey means coupled, not
%        attributable" reading) falls into its own 'none (ambiguous)' bin.
%
% DATA SOURCE
%   The newest Ref_table_*.mat across every runs/*/tables/ folder under
%   csp_paths().runsRoot -- the same "newest wins" rule
%   csp_augment_reference_table.m and csp_run_kernel_pls_agreement.m use, so
%   this script re-run later automatically picks up whatever is newest then.
%
% OUTPUTS (written next to this script, in figures/)
%   fig5ga_event_kernel_population_breakdown.png
%       Grouped bar, 4 top-level categories (excluded-lowspike,
%       window-excluded, tested-not-significant, tested-significant),
%       runway vs ladder.
%   fig5gb_event_kernel_best_event_pies.png/.pdf
%       Pie (Fig. 5g), 6 categories: the 4 events, 'none (ambiguous)' and
%       'not significant' (which includes the <20-spike and window-excluded
%       neurons), one panel per task, over the full population (109 / 99).
%       The 8-category breakdown stays in the printed counts and in fig5ga.
%
% Author: Matilde Cordero-Erausquin

%% setup: put the project's own layered codebase on the path
projectRoot = fileparts(fileparts(mfilename('fullpath')));
run(fullfile(projectRoot, 'csp_startup.m'));
figDir = fullfile(fileparts(mfilename('fullpath')), 'figures');
if ~isfolder(figDir); mkdir(figDir); end

%% load the newest reference table across every run folder
p = csp_paths();
T = local_load_latest_ref_table(p.runsRoot);

%% correct stale onset_residuals_positioned rows (found this session: see local_drop_stale_kernel_rows)
T = local_drop_stale_kernel_rows(T, 'onset_residuals_positioned');

%% task and column definitions
% 'Behavior' is the reference table's legacy column; 'Catwalk' is this
% project's stored label for what the user calls "runway" (confirmed
% equivalent by the authors).
taskSpecs = struct('label', {'Runway (Catwalk)', 'Ladder'}, 'behavior', {'Catwalk', 'Ladder'});
kp = 'onset_residuals_positioned';   % event-kernel export prefix, positioned window
events = {'R swing', 'R stance', 'L swing', 'L stance'};

%% walk the exclusion hierarchy and the best-event split, per task
nTask = numel(taskSpecs);
breakdown = struct('label', {}, 'n_total', {}, 'n_lowspike', {}, 'n_window_excluded', {}, ...
    'n_not_significant', {}, 'n_significant', {}, 'best_event_counts', {});

for i = 1:nTask
    inTask = strcmp(T.Behavior, taskSpecs(i).behavior);

    %% step 1: the a-priori <20-spike exclusion
    lowSpike = inTask & ~T.PLS2_onset_updated;

    %% step 2: analysed, but the positioned kernel window couldn't place both PLS peaks
    analysed = inTask & T.PLS2_onset_updated;
    windowExcluded = analysed & ~T.([kp '_updated']);

    %% step 3/4: event-kernel tested -- significant vs not
    kernelTested = analysed & T.([kp '_updated']);
    isSig = kernelTested & T.([kp '_full_sig']);
    notSig = kernelTested & ~T.([kp '_full_sig']);

    %% among the significant ones, the best individually-significant channel
    sigRows = find(isSig);
    bestLabel = cell(numel(sigRows), 1);
    for k = 1:numel(sigRows)
        r = sigRows(k);
        sigByBeh = logical(T.([kp '_sig_by_behavior']){r});
        scoreByBeh = T.([kp '_score_by_behavior']){r};
        labels = T.([kp '_behavior_labels']){r};
        if any(sigByBeh)
            [~, bestIdx] = csp_preferred_behaviour_index(scoreByBeh, sigByBeh);
            bestLabel{k} = labels{bestIdx};
        else
            bestLabel{k} = 'none';   % coupled (whole model sig), but no single channel stands out
        end
    end
    eventCounts = zeros(1, numel(events) + 1);
    for e = 1:numel(events)
        eventCounts(e) = nnz(strcmp(bestLabel, events{e}));
    end
    eventCounts(end) = nnz(strcmp(bestLabel, 'none'));

    %% collect, and sanity-check the counts sum back to the task total
    nTotal = nnz(inTask);
    checkSum = nnz(lowSpike) + nnz(windowExcluded) + nnz(notSig) + sum(eventCounts);
    assert(checkSum == nTotal, ...
        'Category counts (%d) do not sum to the task total (%d) for %s -- check the exclusion logic.', ...
        checkSum, nTotal, taskSpecs(i).label);

    breakdown(i) = struct('label', taskSpecs(i).label, 'n_total', nTotal, ...
        'n_lowspike', nnz(lowSpike), 'n_window_excluded', nnz(windowExcluded), ...
        'n_not_significant', nnz(notSig), 'n_significant', sum(eventCounts), ...
        'best_event_counts', eventCounts);
end

%% print a plain-text summary to the console (the durable record if figures are lost)
fprintf('\n=== Script 1: event-kernel (positioned) population summary ===\n');
for i = 1:nTask
    b = breakdown(i);
    fprintf(['\n%s: total=%d\n  <20 spikes excluded: %d\n  window-excluded (positioned, ' ...
        'window_contains_top2==0): %d\n  kernel-tested, not significant: %d\n  ' ...
        'kernel-tested, SIGNIFICANT: %d\n'], ...
        b.label, b.n_total, b.n_lowspike, b.n_window_excluded, b.n_not_significant, b.n_significant);
    for e = 1:numel(events)
        fprintf('    best event = %-10s : %d\n', events{e}, b.best_event_counts(e));
    end
    fprintf('    best event = none (ambiguous): %d\n', b.best_event_counts(end));
end

%% ===================================================================
%% STATISTICS: is the runway vs ladder distribution different?
%% ===================================================================
% Full 8-category contingency table (2 tasks x 8 categories), chi-square test
% of homogeneity, plus targeted 2x2 Fisher exact tests -- one for the overall
% "is this neuron event-kernel+" rate, and one per individual category
% (uncorrected; a Bonferroni threshold for 8 comparisons is p < 0.05/8 =
% 0.00625, noted alongside each p-value below).
catNames = [{'<20 spikes excluded'}, {'window-excluded'}, {'not significant'}, events, {'none (ambiguous)'}];
countsMat = zeros(nTask, numel(catNames));
for i = 1:nTask
    b = breakdown(i);
    countsMat(i, :) = [b.n_lowspike, b.n_window_excluded, b.n_not_significant, b.best_event_counts];
end

fprintf('\n=== chi-square test of homogeneity, runway vs ladder, %d categories ===\n', numel(catNames));
[chi2stat, df, pChi2, expected] = local_chi2_homogeneity(countsMat);
fprintf('chi2(%d) = %.2f, p = %.4f (expected counts as low as %.2f -- interpret small cells with caution)\n', ...
    df, chi2stat, pChi2, min(expected(:)));

fprintf('\n=== event-kernel+ rate (any significant event or ambiguous) out of full population ===\n');
nSigByTask = [breakdown.n_significant];
nTotalByTask = [breakdown.n_total];
[~, pFisher, statsFisher] = fishertest([nSigByTask(1), nTotalByTask(1)-nSigByTask(1); ...
    nSigByTask(2), nTotalByTask(2)-nSigByTask(2)]);
fprintf('runway %d/%d (%.1f%%) vs ladder %d/%d (%.1f%%) -- Fisher exact p = %.4f, OR = %.2f\n', ...
    nSigByTask(1), nTotalByTask(1), 100*nSigByTask(1)/nTotalByTask(1), ...
    nSigByTask(2), nTotalByTask(2), 100*nSigByTask(2)/nTotalByTask(2), pFisher, statsFisher.OddsRatio);

fprintf('\n=== per-category 2x2 Fisher exact (uncorrected; Bonferroni threshold for %d tests: p < %.5f) ===\n', ...
    numel(catNames), 0.05/numel(catNames));
for c = 1:numel(catNames)
    a = countsMat(1, c); bC = nTotalByTask(1) - a;
    cC = countsMat(2, c); dC = nTotalByTask(2) - cC;
    [~, p] = fishertest([a bC; cC dC]);
    fprintf('%-22s runway %3d/%3d (%5.1f%%) vs ladder %3d/%3d (%5.1f%%) -- p = %.4f\n', ...
        catNames{c}, a, nTotalByTask(1), 100*a/nTotalByTask(1), cC, nTotalByTask(2), ...
        100*cC/nTotalByTask(2), p);
end

fprintf(['\n=== shape among event-kernel+ only (4 events + none), for reference -- ' ...
    'is the PREFERENCE pattern different, independent of the overall positive rate? ===\n']);
posOnly = countsMat(:, 4:end);
[chi2P, dfP, pChi2P] = local_chi2_homogeneity(posOnly);
fprintf('chi2(%d) = %.2f, p = %.4f\n', dfP, chi2P, pChi2P);

%% ===================================================================
%% FIGURE 1a: population breakdown bar chart (4 top-level categories)
%% ===================================================================
style = csp_figure_style();
colors4 = csp_colors(4);   % [excluded/negative colours..., significant colour repurposed below]
topCatNames = {'<20 spikes excluded', 'window-excluded', 'not significant', 'SIGNIFICANT'};
topCounts = zeros(nTask, 4);
for i = 1:nTask
    b = breakdown(i);
    topCounts(i, :) = [b.n_lowspike, b.n_window_excluded, b.n_not_significant, b.n_significant];
end

figA = csp_new_figure(style, 'Event-kernel population breakdown', 'double', 0.5);
tlA = tiledlayout(1, nTask, 'Padding', 'compact', 'TileSpacing', 'compact');
yMaxA = max(topCounts(:)) * 1.2;
for i = 1:nTask
    ax = nexttile;
    b = bar(ax, categorical(topCatNames, topCatNames), topCounts(i, :), 0.6, 'FaceColor', 'flat');
    b.CData = colors4;
    hold(ax, 'on');
    for k = 1:4
        text(ax, k, topCounts(i,k) + 0.02*yMaxA, sprintf('%d', topCounts(i,k)), ...
            'HorizontalAlignment', 'center', 'FontSize', max(5, style.font_size - 1));
    end
    ylim(ax, [0, yMaxA]);
    if i == 1; ylabel(ax, 'Neurons (n)'); end
    box(ax, 'off');
    ax.XAxis.TickLabelRotation = 15;
    title(ax, sprintf('%s (n=%d total)', breakdown(i).label, breakdown(i).n_total), ...
        'FontSize', style.title_font_size);
end
sgtitle(sprintf('Event-kernel (positioned): full population breakdown -- Fisher p=%.4f for the significant-rate difference', pFisher), ...
    'FontSize', style.title_font_size);
outPathA = fullfile(figDir, 'fig5ga_event_kernel_population_breakdown.png');
exportgraphics(figA, outPathA, 'Resolution', 200);
fprintf('\nSaved: %s\n', outPathA);
close(figA);

%% ===================================================================
%% FIGURE 1b: best-event pies, out of the FULL population
%% ===================================================================
behColors = csp_behaviour_colors(events, style);
lowSpikeColor = [0.55 0.55 0.55];
windowExclColor = [0.75 0.75 0.75];
notSigColor = [0.90 0.90 0.90];
noneAmbigColor = [0.72 0.72 0.72];
pieColors = [lowSpikeColor; windowExclColor; notSigColor; behColors; noneAmbigColor];
% The published pie has 6 categories: the 4 events, 'none (ambiguous)' (coupled
% but no single event carries a significant unique share) and 'not significant',
% over the FULL population. As everywhere in the study, excluded neurons
% (<20 spikes, window-excluded; columns 1-2 of countsMat) count as not
% significant, so 'not significant' = columns 1-3 summed.
pieColumns = 3:numel(catNames);
pieColors = pieColors(pieColumns, :);
pieCatNames = catNames(pieColumns);
pieCountsMat = countsMat(:, pieColumns);
pieCountsMat(:, 1) = sum(countsMat(:, 1:3), 2);

figB = csp_new_figure(style, 'Best significant event, full population', 'double', 0.68);
tlB = tiledlayout(1, nTask, 'Padding', 'compact', 'TileSpacing', 'compact');
for i = 1:nTask
    counts = pieCountsMat(i, :);
    keep = counts > 0;
    pct = 100 * counts / sum(counts);
    % explicit "n (pct%)" labels -- pie()'s default auto-labels only show pct
    sliceLabels = arrayfun(@(n, p) sprintf('%d (%.0f%%)', n, p), counts(keep), pct(keep), ...
        'UniformOutput', false);
    ax = nexttile;
    ph = pie(ax, counts(keep), sliceLabels);
    patchHandles = findobj(ph, 'Type', 'Patch');
    keepColors = pieColors(keep, :);
    for k = 1:numel(patchHandles)
        patchHandles(k).FaceColor = keepColors(k, :);
        patchHandles(k).EdgeColor = 'w';
        patchHandles(k).LineWidth = 1;
    end
    % push small slices' labels further out radially so adjacent tiny wedges
    % (e.g. 'none (ambiguous)' at <1% next to 'L stance' at 2-3%) don't
    % overlap -- same angular gap reads as more separation at a larger radius.
    % Axis limits are widened to match, so the pushed-out labels stay inside
    % the tile instead of climbing into the title.
    textHandles = findobj(ph, 'Type', 'Text');
    keptPct = pct(keep);
    for k = 1:numel(textHandles)
        textHandles(k).FontSize = style.font_size - 2;
        if keptPct(k) < 2
            textHandles(k).Position = textHandles(k).Position * 1.55;
        elseif keptPct(k) < 6
            textHandles(k).Position = textHandles(k).Position * 1.25;
        end
    end
    axis(ax, [-1.55 1.55 -1.55 1.55]);
    title(ax, sprintf('%s (n=%d total)', breakdown(i).label, sum(counts)), ...
        'FontSize', style.title_font_size);
end
lh = legend(pieCatNames, 'Location', 'southoutside', 'Orientation', 'horizontal', ...
    'NumColumns', 3, 'Box', 'off', 'Interpreter', 'none', 'FontSize', style.font_size - 1);
lh.Layout.Tile = 'south';
sgtitle(tlB, sprintf(['Event-kernel (positioned): best significant event\n' ...
    '(full population; excluded neurons counted as not significant)']), ...
    'FontSize', style.title_font_size - 1);
outPathB = fullfile(figDir, 'fig5gb_event_kernel_best_event_pies.png');
exportgraphics(figB, outPathB, 'Resolution', 200);
fprintf('Saved: %s\n', outPathB);
outPathBPdf = fullfile(figDir, 'fig5gb_event_kernel_best_event_pies.pdf');
exportgraphics(figB, outPathBPdf, 'ContentType', 'vector');
fprintf('Saved: %s\n', outPathBPdf);
close(figB);

%% ===================================================================
%% LOCAL FUNCTIONS
%% ===================================================================

%% LOCAL_DROP_STALE_KERNEL_ROWS Un-flag reference-table rows a newer kernel run silently orphaned.
%
% csp_augment_reference_table.m only overwrites a row when the CURRENT
% augmentation call's records include that neuron (csp_augment_reference_table.m,
% local_apply_entry). A neuron that a NEWER positioned event-kernel run newly
% excludes (window_contains_top2 flips to false, so
% csp_event_kernel_results_to_records.m omits it) therefore keeps whatever an
% OLDER run of the SAME prefix last wrote for it -- *_updated stays true,
% *_full_sig/*_sig_by_behavior keep the old run's numbers -- with nothing in
% the table flagging that this one row no longer describes the same run as
% every other row under that prefix.
%
% Found empirically this session: exactly one row (mouse 0031, Catwalk,
% cluster 84) still carried 20260911_185107's ("shift", pre cycle-cap fix)
% values while every other onset_residuals_positioned row was from the
% superseding 20260912_103235 ("shift_cyclecap") run -- caught by comparing
% this script's own population counts against script6's raw per-dataset scan,
% which is immune to this (it always reads the current run's results.mat
% directly, never the reference table).
%
% Detected generically here (whichever source_file is the MAJORITY among
% updated=true rows wins; any row citing a different source_file is
% re-flagged as not updated, i.e. folded into "excluded" the way the current
% run actually treats it) rather than hardcoded to that one row, so this
% self-corrects if the same orphaning happens again after a future rerun.
function T = local_drop_stale_kernel_rows(T, kp)
    updatedCol = [kp '_updated'];
    srcCol = [kp '_source_file'];
    updated = T.(updatedCol);
    src = T.(srcCol)(updated);
    [u, ~, ic] = unique(src);
    counts = accumarray(ic, 1);
    [~, majIdx] = max(counts);
    majoritySource = u{majIdx};
    stale = updated & ~strcmp(T.(srcCol), majoritySource);
    if any(stale)
        idx = find(stale);
        fprintf(['NOTE: %d row(s) under ''%s'' carry a stale source_file (superseded by a later run ' ...
            'that excluded them without overwriting them) -- treated as excluded, not as tested-and-' ...
            'not-significant:\n'], numel(idx), kp);
        for i = idx(:)'
            fprintf('  Mouse %s, %s, Recording %d, Cluster %d -- stale source: %s\n', ...
                T.Mouse{i}, T.Behavior{i}, T.Recording(i), T.Cluster_ID(i), T.(srcCol){i});
        end
        T.(updatedCol)(stale) = false;
    end
end

%% LOCAL_LOAD_LATEST_REF_TABLE Newest Ref_table_*.mat across every runs/*/tables/ folder.
function T = local_load_latest_ref_table(runsRoot)
    copies = dir(fullfile(char(runsRoot), '*', 'tables', 'Ref_table_*.mat'));
    if isempty(copies)
        error('csp_fig5g_event_kernel_predictor_event:noRefTable', ...
            'No Ref_table_*.mat found under %s.', runsRoot);
    end
    [~, order] = sort({copies.name});   % timestamp-suffixed names sort chronologically
    newest = fullfile(copies(order(end)).folder, copies(order(end)).name);
    fprintf('Loading reference table: %s\n', newest);
    loaded = load(newest, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end

%% LOCAL_CHI2_HOMOGENEITY Chi-square test of homogeneity on an R x C count matrix.
function [chi2stat, df, p, expected] = local_chi2_homogeneity(counts)
    rowTot = sum(counts, 2);
    colTot = sum(counts, 1);
    total = sum(rowTot);
    expected = rowTot * colTot / total;
    chi2stat = sum((counts - expected).^2 ./ expected, 'all');
    df = (size(counts,1) - 1) * (size(counts,2) - 1);
    p = 1 - chi2cdf(chi2stat, df);
end
