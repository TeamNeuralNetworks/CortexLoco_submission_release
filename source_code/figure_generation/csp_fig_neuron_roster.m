%% CSP_FIG_NEURON_ROSTER One row per neuron, marking its preferred lag per behaviour.
%
%   figHandle = csp_fig_neuron_roster(results, style)
%
% Each row is a neuron; each marker is that neuron's peak for one behaviour,
% placed at its preferred lag, sized by EV and coloured by behaviour. Markers
% from the same neuron are connected to expose their within-neuron lag geometry.
% When a null exists, only significant neuron x behaviour pairs are shown.
%
% Rows are ordered by the preferred lag of each neuron's best behaviour, so a
% population that spans the gait cycle appears as a diagonal band, and one that
% is locked to a single moment appears as a vertical stripe. That ordering is a
% display choice, not a result -- it makes structure visible but can also
% suggest a gradient in noise, so read the spread against the null, not the
% shape.
%
% Accepts one results struct or a cell array of them; a cell array pools every
% dataset onto the same axes. When a null exists, row order is based on the
% neuron's highest-EV significant behaviour, so this figure and Fig. 5D agree on
% which behaviour labels the neuron.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_neuron_roster(results, style)
    arguments
        results
        style struct = csp_figure_style()
    end

    %% pool datasets and order shown neurons by preferred lag of their best behaviour
    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);

    [bestLagMs, bestEv, preferred, sig, hasAnyNull, labels] = local_pool(R);
    nNeurons = numel(labels);
    shown = any(sig, 2);
    shownIdx = find(shown);
    % preferred(n) is NaN for a neuron with no finite score at all (e.g. a
    % zero-component PLS2 fit, see csp_pls2_analysis.m) -- never usable as an
    % array index, and never in shownIdx either since such a neuron also has
    % no significant behaviour. Only resolve prefLag where preferred is
    % actually defined; it is never read for the rest.
    prefLag = nan(nNeurons, 1);
    hasPreferred = ~isnan(preferred);
    prefLag(hasPreferred) = arrayfun(@(n) bestLagMs(n, preferred(n)), find(hasPreferred));
    [~, localOrder] = sort(prefLag(shownIdx));
    order = shownIdx(localOrder);
    nRows = numel(order);

    maxEv = max(bestEv(:), [], 'omitnan');
    if ~isfinite(maxEv) || maxEv <= 0; maxEv = 1; end

    % The pooled title ("N datasets pooled -- ...") runs longer than any single
    % dataset_id, so only the pooled case gets the wider canvas; the
    % per-dataset call keeps the original size.
    if isscalar(R)
        figHandle = csp_new_figure(style, 'Fig. 5S1B neuron lag summary', 'single', 1.15);
    else
        figHandle = csp_new_figure(style, 'Fig. 5S1B neuron lag summary', 'double', 0.7);
    end
    % A bare axes() leaves title() to guess its own headroom, which clips a
    % long title against the figure's left/top edge (csp_new_figure's
    % PaperSize is exactly its on-screen size, so anything that overflows the
    % figure is simply cut off at export, not given a second chance).
    % tiledlayout(1,1) reserves that space properly.
    tl = tiledlayout(figHandle, 1, 1, 'Padding', 'compact');
    ax = nexttile(tl);
    hold(ax, 'on');
    xline(ax, 0, 'Color', [0.75 0.75 0.75], 'LineWidth', 0.8);

    %% one row per neuron: its significant peaks, connected, sized by EV
    % Only isfinite & significant, matching every sibling figure's own
    % inclusion criterion (csp_fig_population_map.m, csp_fig_group_channel_
    % pairs.m, csp_fig_pls_ev_distribution.m, the reference table's own
    % *_sig_by_behavior) -- an EV<=0 filter here used to be an UNDOCUMENTED
    % extra condition unique to this figure, silently dropping a neuron's
    % row to empty even though the title's own "N shown" count never applied
    % that same filter. A significant pair with a small negative held-out EV
    % is a legitimate (if unremarkable) result -- see csp_pls2_analysis.m's
    % ZERO-COMPONENT NEURONS note for why that can happen -- not grounds to
    % hide it from a figure that already claims to show it.
    for row = 1:nRows
        n = order(row);
        valid = isfinite(bestEv(n, :)) & sig(n, :);
        lagValues = bestLagMs(n, valid);
        if numel(lagValues) > 1
            plot(ax, sort(lagValues), repmat(row, 1, numel(lagValues)), '-', ...
                'Color', [0.72 0.72 0.72], 'LineWidth', 0.7);
        end
        for b = 1:numel(behaviours)
            if ~sig(n, b); continue; end
            ev = bestEv(n, b);
            if ~isfinite(ev); continue; end
            % A significant-but-negative EV would otherwise shrink towards
            % (or below) a zero/negative marker size; floor it so it still
            % renders as a small, honestly-unremarkable dot rather than
            % vanishing or erroring.
            sz = max(2, 10 + 90 * (ev / maxEv));
            scatter(ax, bestLagMs(n, b), row, sz, colors(b, :), ...
                'filled', 'MarkerFaceAlpha', style.significant_alpha);
        end
    end

    set(ax, 'YTick', 1:nRows, 'YTickLabel', labels(order), ...
        'FontSize', max(4, style.font_size - 2));
    ylim(ax, [0.5, max(1, nRows) + 0.5]);
    % Fixed to the PLS lag scan's own range (csp_params_pls lag_range_ms), not
    % the data's, so a dataset/pool with every significant point on one side
    % still shows the full leads/follows axis.
    xlim(ax, [-400, 400]);
    xlabel(ax, 'Preferred lag (ms)');
    ylabel(ax, 'Cluster');
    box(ax, 'off');

    handles = local_filled_legend(ax, behaviours, colors, style);
    legend(ax, handles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    % Interpreter 'none': dataset ids/labels contain underscores, which TeX
    % renders as subscripts and silently mangles the identity of the figure.
    % Split across two lines -- one line runs wider than the 'single' canvas
    % and clips left/right at export, since tiledlayout only reserves the
    % title's own extent, it does not shrink text to fit.
    title(ax, sprintf('%s -- %d/%d neurons shown, connected within neuron;\nsize proportional to EV%s', ...
        local_who(R), nRows, nNeurons, local_null_note(hasAnyNull, R)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_POOL Concatenate lag/EV/significance across one or more datasets.
function [bestLagMs, bestEv, preferred, sig, hasAnyNull, labels] = local_pool(R)
    B = numel(R{1}.behaviours);
    bestLagMs = zeros(0, B);
    bestEv = zeros(0, B);
    preferred = zeros(0, 1);
    sig = false(0, B);
    labels = {};
    hasAnyNull = false;

    for r = 1:numel(R)
        res = R{r};
        n = numel(res.cluster_ids);
        bestLagMs = [bestLagMs; res.best_lag_ms];   %#ok<AGROW>
        bestEv = [bestEv; res.best_ev];             %#ok<AGROW>

        hasNull = res.null.computed;
        hasAnyNull = hasAnyNull || hasNull;
        if hasNull
            sigThis = res.null.p_value < res.null.alpha;
            [~, preferredThis] = csp_preferred_behaviour_index(res.best_ev, sigThis);
            preferred = [preferred; preferredThis(:)]; %#ok<AGROW>
            sig = [sig; sigThis];                   %#ok<AGROW>
        else
            preferred = [preferred; res.preferred(:)];  %#ok<AGROW>
            sig = [sig; true(n, B)];                %#ok<AGROW>
        end

        for k = 1:n
            if isscalar(R)
                labels{end+1} = sprintf('%d', res.cluster_ids(k)); %#ok<AGROW>
            else
                labels{end+1} = sprintf('%s #%d', res.mouse_id, res.cluster_ids(k)); %#ok<AGROW>
            end
        end
    end
end

%% LOCAL_WHO Dataset id, or how many were pooled.
function who = local_who(R)
    if isscalar(R)
        who = R{1}.dataset_id;
    else
        who = sprintf('%d datasets pooled', numel(R));
    end
end

%% LOCAL_NULL_NOTE Explain the significance filter, or its absence -- and which correction it actually used.
% Not hardcoded to "FWER": a legacy_cleanup_v2 run computes its null with
% multiple_comparison='none', so results.null.p_value there is the RAW
% p-value, not FWER-corrected. Claiming "FWER" regardless of
% results.null.correction would misdescribe exactly the runs this codebase
% actually produces under legacy mode.
function s = local_null_note(hasNull, R)
    if ~hasNull
        s = ', no null computed';
        return
    end
    if strcmp(R{1}.null.correction, 'none')
        label = 'raw';
    else
        label = 'max-stat FWER';
    end
    s = sprintf(', %s p < %.2g only', label, R{1}.null.alpha);
end

%% LOCAL_FILLED_LEGEND Invisible dummy points, one per behaviour colour, for the legend.
function handles = local_filled_legend(ax, behaviours, colors, style)
    handles = gobjects(1, numel(behaviours));
    for b = 1:numel(behaviours)
        handles(b) = scatter(ax, NaN, NaN, 28, colors(b, :), 'filled', ...
            'MarkerFaceAlpha', style.significant_alpha);
    end
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(results)
    if iscell(results)
        R = results(:)';
    else
        R = {results};
    end
end
