%% CSP_FIG_KERNEL_ROSTER One row per neuron with a significant channel-specific contribution.
%
%   figHandle = csp_fig_kernel_roster(results, style)
%
% Mirrors csp_fig_neuron_roster's layout, for the event-kernel model instead
% of PLS: each row is a neuron, each marker is one channel's peak tap, sized
% by that channel's UNIQUE explained variance (the share no other channel can
% account for), coloured by channel. Only channels that cleared the surrogate
% null are drawn, and only neurons with at least one such channel get a row --
% a neuron whose only explainable variance is the shared/inseparable term
% never appears here, by construction.
%
% A neuron is only eligible when its channel attribution is one the paper
% reports: its window could be placed (window_contains_top2 is not 0; the
% reference-table export drops the others too) and its whole model is coupled
% (null.full p < alpha). This is csp_report_values' rule, so the row count
% here is the kernel_n_coupled x has_significant_unique count it reports.
%
% Accepts one results struct or a cell array of them; a cell array pools
% every dataset onto the same axes.
%
% Author: Antoine Valera

function figHandle = csp_fig_kernel_roster(results, style)
    arguments
        results
        style struct = csp_figure_style()
    end

    %% pool datasets and keep only neurons with >=1 significant channel
    R = local_as_cell(results);
    behaviours = R{1}.behaviours;
    B = numel(behaviours);
    colors = csp_behaviour_colors(behaviours, style);

    [peakTap, uniqueEv, sig, labels] = local_pool(R, B);
    nTotal = numel(labels);
    shown = any(sig, 2);
    shownIdx = find(shown);

    if isempty(shownIdx)
        figHandle = local_empty_figure(style, R, nTotal);
        return
    end

    %% order rows by the tap of each neuron's strongest significant channel
    prefTap = nan(numel(shownIdx), 1);
    for k = 1:numel(shownIdx)
        n = shownIdx(k);
        row = uniqueEv(n, :);
        row(~sig(n, :)) = -Inf;
        [~, b] = max(row);
        prefTap(k) = peakTap(n, b);
    end
    [~, localOrder] = sort(prefTap, 'ascend', 'MissingPlacement', 'last');
    order = shownIdx(localOrder);
    nRows = numel(order);

    maxEv = max(uniqueEv(sig), [], 'omitnan');
    if ~isfinite(maxEv) || maxEv <= 0; maxEv = 1; end

    %% one row per neuron: its significant channels, connected, sized by unique R^2
    % The pooled title ("N datasets pooled -- ...") runs longer than any single
    % dataset_id, so only the pooled case gets the wider canvas; the
    % per-dataset call keeps the original size.
    if isscalar(R)
        figHandle = csp_new_figure(style, 'Kernel roster', 'single', 1.15);
    else
        figHandle = csp_new_figure(style, 'Kernel roster', 'double', 0.7);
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

    for row = 1:nRows
        n = order(row);
        validB = sig(n, :);
        lagValues = peakTap(n, validB);
        if numel(lagValues) > 1
            plot(ax, sort(lagValues), repmat(row, 1, numel(lagValues)), '-', ...
                'Color', [0.72 0.72 0.72], 'LineWidth', 0.7);
        end
        for b = 1:B
            if ~sig(n, b); continue; end
            ev = uniqueEv(n, b);
            % Only isfinite, matching csp_fig_neuron_roster.m's identical fix
            % and for the identical reason: a significant-but-non-positive
            % unique R^2 (CV noise on a small/shared contribution, the same
            % mechanism as csp_pls2_analysis.m's ZERO-COMPONENT NEURONS note)
            % is a legitimate if unremarkable result, not grounds to silently
            % drop the row below its own title's claimed count.
            if ~isfinite(ev); continue; end
            sz = max(2, 10 + 90 * (ev / maxEv));
            scatter(ax, peakTap(n, b), row, sz, colors(b, :), ...
                'filled', 'MarkerFaceAlpha', style.significant_alpha);
        end
    end

    set(ax, 'YTick', 1:nRows, 'YTickLabel', labels(order), ...
        'FontSize', max(4, style.font_size - 2));
    ylim(ax, [0.5, nRows + 0.5]);
    xlabel(ax, 'Peak tap (ms)');
    ylabel(ax, 'Neuron');
    box(ax, 'off');

    handles = local_filled_legend(ax, behaviours, colors, style);
    legend(ax, handles, behaviours, 'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');

    % Interpreter 'none': dataset ids/labels contain underscores, which TeX
    % renders as subscripts and silently mangles the identity of the figure.
    title(ax, sprintf(['%s -- %d/%d neurons (window placed, whole model coupled, ' ...
        '>=1 significant channel); size ~ unique R^2'], ...
        local_who(R), nRows, nTotal), 'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_REPORTABLE Neurons whose channel attribution is reported: window placed (or fixed mode) and whole model coupled.
function keep = local_reportable(res)
    keep = true(numel(res.cluster_ids), 1);
    if isfield(res, 'window_contains_top2')
        % 0 = a positioned window could not hold the two leading peaks; NaN = fixed mode
        keep = keep & ~(res.window_contains_top2(:) == 0);
    end
    if isfield(res.null, 'full') && ~isempty(res.null.full)
        keep = keep & res.null.full.p_value(:) < res.null.alpha;
    end
end

%% LOCAL_POOL Concatenate peak tap, unique EV, and significance across one or more datasets.
function [peakTap, uniqueEv, sig, labels] = local_pool(R, B)
    peakTap = zeros(0, B);
    uniqueEv = zeros(0, B);
    sig = false(0, B);
    labels = {};

    for r = 1:numel(R)
        res = R{r};
        n = numel(res.cluster_ids);
        peakTap = [peakTap; res.peak_tap_ms];     %#ok<AGROW>
        uniqueEv = [uniqueEv; res.unique_ev];     %#ok<AGROW>

        if res.null.computed
            % Same inclusion rule as csp_report_values' kernel counts: a
            % channel only counts for a neuron whose window could be placed
            % (a truncated window's attribution is not trusted, and the
            % reference-table export drops it too) and whose whole model is
            % coupled to the channels at all.
            uniqueSig = res.null.unique.p_value < res.null.alpha;
            uniqueSig(~local_reportable(res), :) = false;
            sig = [sig; uniqueSig]; %#ok<AGROW>
        else
            sig = [sig; false(n, B)];             %#ok<AGROW>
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

%% LOCAL_FILLED_LEGEND Invisible dummy points, one per behaviour colour, for the legend.
function handles = local_filled_legend(ax, behaviours, colors, style)
    handles = gobjects(1, numel(behaviours));
    for b = 1:numel(behaviours)
        handles(b) = scatter(ax, NaN, NaN, 28, colors(b, :), 'filled', ...
            'MarkerFaceAlpha', style.significant_alpha);
    end
end

%% LOCAL_EMPTY_FIGURE A placeholder panel for when no neuron clears the null on any channel.
function figHandle = local_empty_figure(style, R, nTotal)
    figHandle = csp_new_figure(style, 'Kernel roster', 'single', 0.6);
    ax = axes(figHandle);
    axis(ax, 'off');
    text(ax, 0.5, 0.5, sprintf('No neuron reached significance on any channel (n = %d checked).', nTotal), ...
        'HorizontalAlignment', 'center', 'FontSize', style.font_size + 1);
    title(ax, local_who(R), 'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_AS_CELL Accept either one results struct or a cell array of them.
function R = local_as_cell(results)
    if iscell(results)
        R = results(:)';
    else
        R = {results};
    end
end
