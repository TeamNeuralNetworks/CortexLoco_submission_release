%% CSP_FIG_GROUP_PIE How many behaviours each neuron tracks, and which it prefers.
%
%   figHandle = csp_fig_group_pie(resultsList, style)
%   figHandle = csp_fig_group_pie(resultsList, style, 'comparisons', cmp)
%   figHandle = csp_fig_group_pie(resultsList, style, 'correction', 'raw')
%   figHandle = csp_fig_group_pie(resultsList, style, 'condition', 'runway')
%
% Five pies pooled across datasets, laid out two rows by three columns:
%   1. how many of the behaviour channels each neuron reaches significance on,
%      "0 ch" ordered last so it closes the circle on the same side as pie 2's
%      "Untuned" slice
%   2. preferred channel against the denominator of every recorded neuron in
%      the cohort: significant neurons by channel, untuned neurons (analysed,
%      no channel reached significance), and neurons excluded before analysis
%      for too few spikes (two shades of grey, since those are two different
%      reasons for showing up grey, not one) -- so the pie is readable as
%      "what happened to everyone we recorded", not just "what happened to
%      the neurons PLS could test"
%   3. which channel the significant neurons prefer, denominator restricted
%      to just those significant neurons. Significant neurons are counted
%      under the highest-EV behaviour that actually clears the chosen null
%      correction for that neuron, so this pie agrees with Fig. 5D and the group
%      maps on both count and behaviour label.
%   4. PLS tuning (preferred behaviour), restricted to neurons that are BOTH
%      PSTH event-locked and PLS-predictive -- the
%      intersection, so an untuned PSTH-event-locked neuron is not in this
%      pie at all.
%   5. the same PLS tuning breakdown, but against the denominator of every
%      PSTH event-locked neuron, whether or not PLS also called it predictive --
%      an "Untuned" slice for the ones PSTH catches and PLS does not, so this
%      pie is readable as "of the neurons PSTH says are event-locked, what does
%      PLS say they're doing", not just the overlap.
% Pies 4 and 5 need 'comparisons', the matching psth_pls_compare results (same
% order as resultsList); without it both tiles show a placeholder.
%
% READ THE FIRST PIE AS A DIAGNOSTIC, NOT A RESULT. The step events follow one
% another in a near-fixed order, so a neuron coupled to the gait rhythm at all
% will clear the null on several channels at different lags. A large "3" or "4"
% slice therefore measures how correlated the channels are, not how broadly
% neurons encode. A mass of multi-channel neurons is therefore expected here and
% is not evidence of mixed selectivity. csp_run_event_kernel is where that
% question is actually answered, by partitioning each neuron's explainable
% variance into what one channel uniquely accounts for and what the four only
% account for together.
%
% OPTIONS
%   'comparisons'  psth_pls_compare results, one per dataset, same order as
%                  resultsList. Required for pies 4 and 5; omitted, both are
%                  placeholders.
%   'correction'   which PLS null p-value every pie thresholds at alpha=0.05:
%                  'fwer' (max-statistic corrected), 'raw' (uncorrected), or
%                  'auto' (default). 'auto' matches whatever correction the
%                  supplied comparisons were built with (comparison.pls_correction,
%                  itself auto-derived by csp_run_psth_pls_compare from the PSTH
%                  mode: 'raw' for the legacy pathway, 'fwer' otherwise), or
%                  'fwer' if no comparisons were supplied. One switch, used the
%                  same way by every pie, so the figure can't end up with pies
%                  1-3 FWER-corrected while
%                  4-5 are raw (or vice versa) against the same PSTH side.
%   'condition'    condition to draw when resultsList contains both Runway and
%                  Ladder. The other condition supplies a chi-square
%                  homogeneity comparison; a white star marks bins that pass
%                  Holm-adjusted, two-sided Fisher exact tests.
%   'psth_panels'  true (default) draws all five onset-specific panels.
%                  false draws only the first three PLS panels, for continuous
%                  kinematics where PSTH event-locking is not defined.
%   'figure_name'  figure window name (default 'Fig. 5E channel preference
%                  summary'). Kinematics uses its own Fig. 6 identifier.
%   'pie_label_font_scale' scale factor for slice labels (default 1).
%   'stack_all_pie_labels' route all labels into side stacks (default false).
%
% Author: Antoine Valera

function figHandle = csp_fig_group_pie(resultsList, style, varargin)
    arguments
        resultsList
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct( ...
        'comparisons', {{}}, 'correction', 'auto', 'condition', '', ...
        'psth_panels', true, 'figure_name', 'Fig. 5E channel preference summary', ...
        'pie_label_font_scale', 1, 'stack_all_pie_labels', false), ...
        'csp_fig_group_pie', varargin);
    opts.correction = validatestring(opts.correction, {'fwer', 'raw', 'auto'});

    allR = local_as_cell(resultsList);
    allC = local_as_cell(opts.comparisons);
    if ~allR{1}.null.computed
        figHandle = local_no_null_figure(allR, style);
        return
    end
    if ~isempty(allC) && numel(allC) ~= numel(allR)
        error('csp_fig_group_pie:comparisonsMismatch', ...
            '%d comparisons for %d PLS results; they must pair one-to-one, same order.', ...
            numel(allC), numel(allR));
    end
    correction = local_resolve_correction(opts.correction, allC, allR);
    [R, C, otherR, otherC] = local_select_condition(allR, allC, opts.condition);
    behaviours = R{1}.behaviours;
    nBeh = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);
    stats = local_pie_stats(R, C, correction);
    otherStats = [];
    if ~isempty(otherR)
        otherStats = local_pie_stats(otherR, otherC, correction);
    end

    countPerNeuron = stats.count_per_neuron;
    preferred = stats.preferred;
    nExcludedMinSpikes = stats.n_excluded_min_spikes;
    eventLockedPreferred = stats.event_locked_preferred;
    psthLockedPreferred = stats.psth_locked_preferred;
    psthLockedTuned = stats.psth_locked_tuned;

    % A third tile crowds titles and slice labels together at the 'double'
    % width/aspect tuned for two, so this is explicitly larger rather than
    % just 'double'. Pie labels are fixed-size text, not data, so it is the
    % physical tile size that buys them room -- shrinking the axes' data
    % limits around a fixed-radius pie does not (it shrinks the label anchor
    % points right along with the pie, so the gap between adjacent labels
    % shrinks too). Five tiles read better as two rows of three than one very
    % wide row. csp_round_pie's xlim/ylim is wider than it is tall (2.3:1.5),
    % so the figure aspect is tuned to match that per-tile ratio rather than
    % the plain width/height split a taller figure would give -- otherwise
    % each round (equal-aspect) pie only fills the width of its tile, leaving
    % a large empty band above and below every row.
    if opts.psth_panels
        figHandle = csp_new_figure(style, opts.figure_name, 1.75 * style.double_column_cm, 0.45);
        tiledlayout(2, 3, 'Padding', 'compact', 'TileSpacing', 'compact');
    else
        % Six kinematic targets produce longer labels than the four gait
        % events. A vertical three-panel layout prevents one pie's labels
        % from intruding into the next panel while retaining a double-column
        % manuscript width.
        figHandle = csp_new_figure(style, opts.figure_name, 'double', 1.1);
        tiledlayout(3, 1, 'Padding', 'compact', 'TileSpacing', 'compact');
    end

    %% pie 1: number of significant channels per neuron
    % "0 ch" ordered last (not first) so its slice closes the circle in the
    % same rotational position as pie 3's (now next) "Untuned" slice, rather
    % than opening it -- the two grey "not tuned to anything" slices then fall
    % on the same side across both pies instead of opposite ones.
    ax = nexttile;
    chOrder = [1:nBeh, 0];
    counts = arrayfun(@(k) sum(countPerNeuron == k), chOrder);
    keep = counts > 0;
    baseLabels = arrayfun(@(k) sprintf('%d ch', k), chOrder, 'UniformOutput', false);
    p0 = csp_round_pie(ax, counts(keep), baseLabels(keep), ...
        'font_scale', opts.pie_label_font_scale, ...
        'stack_all_labels', opts.stack_all_pie_labels);
    % Coloured explicitly by channel count k, not by slice draw order: 0 ch is
    % pure black regardless of where it falls in the ring, and 1..nBeh shade
    % from dark grey to near-white as k grows. A colormap-cycled fill instead
    % ties colour to draw position, which is what put 0 ch (drawn last) at the
    % lightest end rather than the black it's meant to stand out as.
    patches0 = p0(1:2:end);
    keptCh = chOrder(keep);
    for i = 1:numel(patches0)
        patches0(i).FaceColor = local_channel_gray(keptCh(i), nBeh);
    end
    otherCounts = local_channel_counts(otherStats, chOrder);
    [stars, statLabel] = local_compare_pie_bins(counts, otherCounts);
    local_add_significance_stars(ax, patches0, stars(keep), style);
    title(ax, sprintf('Channels reached per neuron (n = %d)%s', numel(countPerNeuron), statLabel), ...
        'FontSize', style.title_font_size);

    %% pie 2 (2nd tile): preferred channel against every recorded neuron,
    %% untuned and spike-excluded included, so the denominator is the whole cohort
    ax = nexttile;
    prefCounts = arrayfun(@(b) sum(preferred == b), 1:nBeh);
    nUntuned = nnz(countPerNeuron == 0);
    sliceCounts3 = [prefCounts, nUntuned, nExcludedMinSpikes];
    sliceLabels3 = [behaviours, {'Untuned', 'N/A (<min spikes)'}];
    sliceColors3 = [colors; 0.75 0.75 0.75; 0.45 0.45 0.45];
    keep3 = sliceCounts3 > 0;
    p3 = csp_round_pie(ax, sliceCounts3(keep3), sliceLabels3(keep3), ...
        'font_scale', opts.pie_label_font_scale, ...
        'stack_all_labels', opts.stack_all_pie_labels);
    patches3 = p3(1:2:end);
    kept3 = find(keep3);
    for i = 1:numel(patches3)
        patches3(i).FaceColor = sliceColors3(kept3(i), :);
    end
    otherCounts3 = local_all_neuron_counts(otherStats, nBeh);
    [stars3, statLabel3] = local_compare_pie_bins(sliceCounts3, otherCounts3);
    local_add_significance_stars(ax, patches3, stars3(keep3), style);
    title(ax, sprintf('All recorded neurons (n = %d)%s', sum(sliceCounts3), statLabel3), ...
        'FontSize', style.title_font_size);

    %% pie 3 (3rd tile): preferred channel among significant neurons
    ax = nexttile;
    keep = prefCounts > 0;
    if any(keep)
        p = csp_round_pie(ax, prefCounts(keep), behaviours(keep), ...
            'font_scale', opts.pie_label_font_scale, ...
            'stack_all_labels', opts.stack_all_pie_labels);
        % pie returns [patch1 text1 patch2 text2 ...], so the odd handles are the
        % wedges in data order. findobj would return them in an order that is not
        % guaranteed, which silently mismatched wedge and colour.
        patches = p(1:2:end);
        kept = find(keep);
        for i = 1:numel(patches)
            patches(i).FaceColor = colors(kept(i), :);
        end
        otherPrefCounts = local_preferred_counts(otherStats, nBeh);
        [stars, statLabel] = local_compare_pie_bins(prefCounts, otherPrefCounts);
        local_add_significance_stars(ax, patches, stars(keep), style);
        title(ax, sprintf('Preferred channel (n = %d significant)%s', ...
            numel(preferred), statLabel), 'FontSize', style.title_font_size);
    else
        text(ax, 0.5, 0.5, 'no significant neurons', 'HorizontalAlignment', 'center');
        axis(ax, 'off');
    end

    if opts.psth_panels
    %% pie 4: PLS tuning of neurons that are both PSTH event-locked and PLS-predictive
    ax = nexttile;
    if isempty(C)
        text(ax, 0.5, 0.5, sprintf(['no comparison data passed\n' ...
            '(csp_fig_group_pie needs ''comparisons'' for this pie)']), ...
            'HorizontalAlignment', 'center', 'FontSize', style.font_size);
        axis(ax, 'off');
        title(ax, 'PLS tuning of event-locked neurons', 'FontSize', style.title_font_size);
    else
        prefCounts4 = arrayfun(@(b) sum(eventLockedPreferred == b), 1:nBeh);
        keep4 = prefCounts4 > 0;
        if any(keep4)
            p4 = csp_round_pie(ax, prefCounts4(keep4), behaviours(keep4), ...
                'font_scale', opts.pie_label_font_scale, ...
                'stack_all_labels', opts.stack_all_pie_labels);
            patches4 = p4(1:2:end);
            kept4 = find(keep4);
        for i = 1:numel(patches4)
            patches4(i).FaceColor = colors(kept4(i), :);
        end
        otherCounts4 = local_event_locked_counts(otherStats, nBeh);
        [stars4, statLabel4] = local_compare_pie_bins(prefCounts4, otherCounts4);
        local_add_significance_stars(ax, patches4, stars4(keep4), style);
    else
        statLabel4 = '';
        text(ax, 0.5, 0.5, 'no neurons significant for both', 'HorizontalAlignment', 'center');
        axis(ax, 'off');
    end
    title(ax, sprintf('PLS tuning, PSTH+PLS both sig. (n = %d)%s', ...
        numel(eventLockedPreferred), statLabel4), 'FontSize', style.title_font_size);
    end

    %% pie 5: PLS tuning of every PSTH event-locked neuron, PLS-untuned ones included
    ax = nexttile;
    if isempty(C)
        text(ax, 0.5, 0.5, sprintf(['no comparison data passed\n' ...
            '(csp_fig_group_pie needs ''comparisons'' for this pie)']), ...
            'HorizontalAlignment', 'center', 'FontSize', style.font_size);
        axis(ax, 'off');
        title(ax, 'PLS tuning of PSTH event-locked neurons', 'FontSize', style.title_font_size);
    else
        prefCounts5 = arrayfun(@(b) sum(psthLockedPreferred == b & psthLockedTuned), 1:nBeh);
        nUntuned5 = nnz(~psthLockedTuned);
        sliceCounts5 = [prefCounts5, nUntuned5];
        sliceLabels5 = [behaviours, {'Untuned'}];
        sliceColors5 = [colors; 0.75 0.75 0.75];
        keep5 = sliceCounts5 > 0;
        if any(keep5)
            p5 = csp_round_pie(ax, sliceCounts5(keep5), sliceLabels5(keep5), ...
                'font_scale', opts.pie_label_font_scale, ...
                'stack_all_labels', opts.stack_all_pie_labels);
            patches5 = p5(1:2:end);
            kept5 = find(keep5);
        for i = 1:numel(patches5)
            patches5(i).FaceColor = sliceColors5(kept5(i), :);
        end
        otherCounts5 = local_psth_locked_counts(otherStats, nBeh);
        [stars5, statLabel5] = local_compare_pie_bins(sliceCounts5, otherCounts5);
        local_add_significance_stars(ax, patches5, stars5(keep5), style);
    else
        statLabel5 = '';
        text(ax, 0.5, 0.5, 'no PSTH event-locked neurons', 'HorizontalAlignment', 'center');
        axis(ax, 'off');
    end
    title(ax, sprintf('PLS tuning of PSTH-locked neurons (n = %d)%s', ...
        numel(psthLockedTuned), statLabel5), 'FontSize', style.title_font_size);
    end
    end

    comparisonNote = '';
    if ~isempty(otherStats)
        comparisonNote = '; white *: Holm-adjusted Fisher p < 0.05';
    end
    sgtitle(sprintf('%d datasets pooled -- multi-channel neurons reflect the shared gait rhythm%s', ...
        numel(R), comparisonNote), 'FontSize', style.title_font_size);
end

%% LOCAL_SELECT_CONDITION Split a combined Runway/Ladder input for a marked comparison.
function [R, C, otherR, otherC] = local_select_condition(allR, allC, requested)
    if isempty(requested)
        R = allR;
        C = allC;
        otherR = {};
        otherC = {};
        return
    end
    requested = lower(char(requested));
    conditions = cellfun(@(r) lower(char(r.condition)), allR, 'UniformOutput', false);
    available = unique(conditions, 'stable');
    if ~ismember(requested, available)
        error('csp_fig_group_pie:unknownCondition', ...
            'Requested condition ''%s'' is absent; available: %s.', ...
            requested, strjoin(available, ', '));
    end
    if numel(available) ~= 2
        error('csp_fig_group_pie:comparisonNeedsTwoConditions', ...
            ['A marked condition pie requires exactly two conditions in resultsList. ' ...
             'Received: %s.'], strjoin(available, ', '));
    end
    keep = strcmp(conditions, requested);
    R = allR(keep);
    otherR = allR(~keep);
    if isempty(allC)
        C = {};
        otherC = {};
    else
        C = allC(keep);
        otherC = allC(~keep);
    end
end

%% LOCAL_PIE_STATS Pool the counts behind all five pie tiles for one condition.
function stats = local_pie_stats(R, C, correction)
    stats = struct('count_per_neuron', [], 'preferred', [], ...
        'n_excluded_min_spikes', 0, 'event_locked_preferred', [], ...
        'psth_locked_preferred', [], 'psth_locked_tuned', []);
    for r = 1:numel(R)
        res = R{r};
        if strcmp(correction, 'raw')
            pValue = res.null.p_value_raw;
        else
            pValue = res.null.p_value_fwer;
        end
        sig = pValue < res.null.alpha;
        [~, preferredThis] = csp_preferred_behaviour_index(res.best_ev, sig);
        stats.count_per_neuron = [stats.count_per_neuron; sum(sig, 2)]; %#ok<AGROW>
        isSig = any(sig, 2);
        stats.preferred = [stats.preferred; preferredThis(isSig)]; %#ok<AGROW>
        if isfield(res, 'boundaries') && isfield(res.boundaries, 'n_excluded_min_spikes')
            stats.n_excluded_min_spikes = stats.n_excluded_min_spikes + ...
                res.boundaries.n_excluded_min_spikes;
        end
        if ~isempty(C)
            [bothPref, lockedPref, lockedTuned] = local_event_locked_stats(res, C{r}, correction);
            stats.event_locked_preferred = [stats.event_locked_preferred; bothPref]; %#ok<AGROW>
            stats.psth_locked_preferred = [stats.psth_locked_preferred; lockedPref]; %#ok<AGROW>
            stats.psth_locked_tuned = [stats.psth_locked_tuned; lockedTuned]; %#ok<AGROW>
        end
    end
end

%% LOCAL_*_COUNTS Return a matching count vector, or empty when no comparator exists.
function counts = local_channel_counts(stats, order)
    if isempty(stats); counts = []; return; end
    counts = arrayfun(@(k) sum(stats.count_per_neuron == k), order);
end

function counts = local_preferred_counts(stats, nBeh)
    if isempty(stats); counts = []; return; end
    counts = arrayfun(@(b) sum(stats.preferred == b), 1:nBeh);
end

function counts = local_all_neuron_counts(stats, nBeh)
    if isempty(stats); counts = []; return; end
    counts = [local_preferred_counts(stats, nBeh), ...
        nnz(stats.count_per_neuron == 0), stats.n_excluded_min_spikes];
end

function counts = local_event_locked_counts(stats, nBeh)
    if isempty(stats); counts = []; return; end
    counts = arrayfun(@(b) sum(stats.event_locked_preferred == b), 1:nBeh);
end

function counts = local_psth_locked_counts(stats, nBeh)
    if isempty(stats); counts = []; return; end
    counts = [arrayfun(@(b) sum(stats.psth_locked_preferred == b & ...
        stats.psth_locked_tuned), 1:nBeh), nnz(~stats.psth_locked_tuned)];
end

%% LOCAL_COMPARE_PIE_BINS Chi-square homogeneity plus Holm-Fisher bin tests.
function [stars, label] = local_compare_pie_bins(counts, otherCounts)
    stars = false(size(counts));
    label = '';
    if isempty(otherCounts) || sum(counts) == 0 || sum(otherCounts) == 0
        return
    end
    keep = (counts + otherCounts) > 0;
    observed = [counts(keep); otherCounts(keep)];
    if size(observed, 2) < 2
        return
    end
    expected = sum(observed, 2) * sum(observed, 1) / sum(observed, 'all');
    chi2 = sum((observed - expected).^2 ./ expected, 'all');
    df = size(observed, 2) - 1;
    pChi2 = gammainc(chi2 / 2, df / 2, 'upper');
    label = sprintf(', \\chi^2 p = %.3g', pChi2);

    rawP = ones(1, numel(counts));
    for i = find(keep)
        rawP(i) = local_fisher_two_sided(counts(i), sum(counts) - counts(i), ...
            otherCounts(i), sum(otherCounts) - otherCounts(i));
    end
    stars(keep) = local_holm_reject(rawP(keep), 0.05);
end

%% LOCAL_FISHER_TWO_SIDED Exact two-sided Fisher test for one pie bin versus all others.
function p = local_fisher_two_sided(a, b, c, d)
    row1 = a + b;
    row2 = c + d;
    col1 = a + c;
    total = row1 + row2;
    lower = max(0, col1 - row2);
    upper = min(row1, col1);
    values = lower:upper;
    logP = gammaln(row1 + 1) - gammaln(values + 1) - gammaln(row1 - values + 1) + ...
        gammaln(row2 + 1) - gammaln(col1 - values + 1) - gammaln(row2 - col1 + values + 1) - ...
        (gammaln(total + 1) - gammaln(col1 + 1) - gammaln(total - col1 + 1));
    probs = exp(logP);
    observed = probs(values == a);
    p = min(1, sum(probs(probs <= observed + 1e-12)));
end

%% LOCAL_HOLM_REJECT Step-down familywise control for the bins within one pie.
function reject = local_holm_reject(pValues, alpha)
    [sorted, order] = sort(pValues);
    rejectSorted = false(size(sorted));
    m = numel(sorted);
    for i = 1:m
        if sorted(i) <= alpha / (m - i + 1)
            rejectSorted(i) = true;
        else
            break
        end
    end
    reject = false(size(pValues));
    reject(order) = rejectSorted;
end

%% LOCAL_ADD_SIGNIFICANCE_STARS Mark changed bins in white, inside their wedges.
function local_add_significance_stars(ax, patches, stars, style)
    for i = find(stars)
        x = mean(patches(i).XData, 'omitnan');
        y = mean(patches(i).YData, 'omitnan');
        text(ax, x, y, '*', 'Color', 'w', 'FontWeight', 'bold', ...
            'FontSize', style.font_size + 5, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'middle', 'Interpreter', 'none');
    end
end

%% LOCAL_EVENT_LOCKED_STATS PLS tuning for PSTH event-locked neurons, two ways.
%
% "Significant" here means: PSTH event-locked per psthResults.significant,
% and PLS-predictive at the matching correction -- the SAME correction
% argument pies 1-3 use, resolved once by local_resolve_correction so pies 4-5
% can never end up compared against PSTH on different statistical footing than
% pies 1-3 are.
%
% Returns:
%   bothPref     preferred behaviour for neurons significant on both sides
%                (pie 4's intersection)
%   lockedPref   preferred behaviour for every PSTH event-locked neuron,
%                regardless of PLS significance (pie 5's denominator)
%   lockedTuned  matching logical: was that neuron also PLS-predictive
function [bothPref, lockedPref, lockedTuned] = local_event_locked_stats(plsResults, comparison, correction)
    [~, iPls] = ismember(comparison.cluster_ids, plsResults.cluster_ids);
    if any(iPls == 0)
        error('csp_fig_group_pie:unmatchedComparison', ...
            'A comparison cluster_id was not found in the matching PLS results.');
    end
    psthSig = any(comparison.psth_sig, 2);
    alpha = plsResults.null.alpha;
    if strcmp(correction, 'raw')
        plsPValue = plsResults.null.p_value_raw;
    else
        plsPValue = plsResults.null.p_value_fwer;
    end
    sigRows = plsPValue < alpha;
    plsSig = any(sigRows(iPls, :), 2);
    [~, preferredAll] = csp_preferred_behaviour_index(plsResults.best_ev, sigRows);
    preferredAll = preferredAll(iPls);

    both = psthSig & plsSig;
    bothPref = preferredAll(both);
    bothPref = bothPref(:);

    lockedPref = preferredAll(psthSig);
    lockedPref = lockedPref(:);
    lockedTuned = plsSig(psthSig);
    lockedTuned = lockedTuned(:);
end

%% LOCAL_RESOLVE_CORRECTION 'auto' matches whatever correction the comparisons were built with,
%% or -- when no comparisons were supplied -- whatever correction the PLS results themselves used.
%
% Without this fallback, a bare csp_fig_group_pie(R, style) call (no
% 'comparisons', a perfectly normal way to see just pies 1-3) would silently
% default to 'fwer' regardless of what the results were actually computed
% with: a legacy_cleanup_v2 run's null uses multiple_comparison='none', so
% every other figure in that run reads raw p-values, and hardcoding 'fwer'
% here would count a different, incompatible set of neurons as significant.
function correction = local_resolve_correction(requested, comparisons, allR)
    if ~strcmp(requested, 'auto')
        correction = requested;
        return
    end
    if isempty(comparisons) || ~isfield(comparisons{1}, 'pls_correction')
        if strcmp(allR{1}.null.correction, 'none')
            correction = 'raw';
        else
            correction = 'fwer';
        end
        return
    end
    correction = comparisons{1}.pls_correction;
    mismatched = ~cellfun(@(c) strcmp(c.pls_correction, correction), comparisons);
    if any(mismatched)
        error('csp_fig_group_pie:mixedCorrection', ...
            ['The supplied comparisons were not all built with the same pls_correction ' ...
             '(%s). Re-run csp_run_psth_pls_compare consistently, or pass ''correction'' ' ...
             'explicitly to override.'], strjoin(unique(cellfun(@(c) c.pls_correction, ...
             comparisons, 'UniformOutput', false)), ', '));
    end
end

%% LOCAL_CHANNEL_GRAY Black for 0 channels, dark grey to near-white for 1..nBeh.
function c = local_channel_gray(k, nBeh)
    if k == 0
        c = [0, 0, 0];
        return
    end
    shade = 0.25 + 0.65 * (k - 1) / max(nBeh - 1, 1);
    c = [shade, shade, shade];
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(resultsList)
    if iscell(resultsList)
        R = resultsList(:)';
    else
        R = {resultsList};
    end
end

%% LOCAL_NO_NULL_FIGURE A placeholder panel explaining why nothing can be shown.
function figHandle = local_no_null_figure(R, style)
    figHandle = csp_new_figure(style, 'Fig. 5E channel preference summary', 'double', 0.45);
    ax = axes(figHandle);
    axis(ax, 'off');
    text(ax, 0.5, 0.5, sprintf(['No permutation null was computed.\n' ...
        'This figure counts significant channels, so it needs one.\n\n' ...
        'Re-run with csp_params_pls(''n_shuffle'', 200).']), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size + 2);
    title(ax, sprintf('%d datasets -- nothing to show', numel(R)), ...
        'FontSize', style.title_font_size);
end
