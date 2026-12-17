%% CSP_FIG_PSTH_PLS_GROUP Pooled PSTH/PLS comparison, split by condition.
%
% Rows are Runway and Ladder. Columns preserve the same axis order:
%   left:  x = PSTH latency,       y = PLS best lag
%   right: x = PSTH peak |null z|, y = PLS held-out EV (%)
%
% 'selection','all' includes the grey crosses (neither method significant).
% 'selection','any_significant' removes only those crosses and retains pairs
% significant under both methods or either method alone.
% 'selection','both_significant' keeps only pairs significant under both
% methods (circles) -- crosses and single-method triangles are dropped, and
% the reported r/CCC are taken over that same both-significant set.
% 'selection','one_significant' keeps only pairs significant under exactly
% one method (PSTH-only upward triangles or PLS-only downward triangles).
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_fig_psth_pls_group(comparisons, style, varargin)
    arguments
        comparisons
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end

    opts = csp_parse_options(struct('selection', 'all'), ...
        'csp_fig_psth_pls_group', varargin);
    selection = validatestring(opts.selection, ...
        {'all', 'any_significant', 'both_significant', 'one_significant'});
    R = local_as_cell(comparisons);
    conditions = {'runway', 'ladder'};
    behaviours = R{1}.behaviours;
    colors = csp_behaviour_colors(behaviours, style);

    %% pool the per-condition comparisons and find shared axis limits
    P = cell(size(conditions));
    for c = 1:numel(conditions)
        use = cellfun(@(x) strcmpi(x.condition, conditions{c}), R);
        if ~any(use)
            error('csp_fig_psth_pls_group:missingCondition', ...
                'No saved comparison artifact for %s.', conditions{c});
        end
        P{c} = local_pool(R(use), behaviours);
    end

    [lagLim, zLim, evLim] = local_shared_limits(P, selection);
    figHandle = csp_new_figure(style, 'Group PSTH vs PLS by condition', 'double', 0.82);
    tl = tiledlayout(2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% one row per condition: lag-agreement panel, then effect-size panel
    for c = 1:numel(conditions)
        C = P{c};
        conditionLabel = [upper(conditions{c}(1)), conditions{c}(2:end)];

        axLag = nexttile(tl, 2 * c - 1);
        hold(axLag, 'on');
        plot(axLag, lagLim, lagLim, 'k--', 'LineWidth', 0.9);
        xline(axLag, 0, ':', 'Color', [0.82 0.82 0.82]);
        yline(axLag, 0, ':', 'Color', [0.82 0.82 0.82]);
        mask = local_draw(axLag, C.psth_lag_ms, C.pls_lag_ms, C, ...
            colors, selection);
        xlim(axLag, lagLim); ylim(axLag, lagLim);
        axis(axLag, 'square'); box(axLag, 'off');
        xlabel(axLag, 'PSTH lag (ms)'); ylabel(axLag, 'PLS lag (ms)');
        [r, p, n, ccc] = local_stats(C.psth_lag_ms, C.pls_lag_ms, mask, true);
        title(axLag, {sprintf('%s -- R+L', conditionLabel), ...
            sprintf('CCC = %.3f, r = %.3f, p = %s, n = %d', ...
            ccc, r, local_p(p), n)}, 'FontSize', style.font_size, ...
            'FontWeight', 'bold');

        axEv = nexttile(tl, 2 * c);
        hold(axEv, 'on');
        xline(axEv, 0, ':', 'Color', [0.82 0.82 0.82]);
        yline(axEv, 0, ':', 'Color', [0.82 0.82 0.82]);
        mask = local_draw(axEv, C.psth_peak_z, 100 * C.pls_ev, C, ...
            colors, selection);
        local_regression(axEv, C.psth_peak_z, 100 * C.pls_ev, mask);
        xlim(axEv, zLim); ylim(axEv, evLim);
        axis(axEv, 'square'); box(axEv, 'off');
        xlabel(axEv, 'PSTH peak |null z|'); ylabel(axEv, 'PLS EV (%)');
        [r, p, n] = local_stats(C.psth_peak_z, 100 * C.pls_ev, mask, false);
        title(axEv, {sprintf('%s -- R+L', conditionLabel), ...
            sprintf('r = %.3f, p = %s, n = %d', r, local_p(p), n)}, ...
            'FontSize', style.font_size, 'FontWeight', 'bold');

        if c == 1
            local_legend(axEv, behaviours, colors, selection, style);
        end
    end

    switch selection
        case 'all'
            suffix = 'all pairs (grey cross = neither method significant)';
        case 'any_significant'
            suffix = 'significant in at least one method (grey crosses removed)';
        case 'both_significant'
            suffix = 'significant under both methods only (circles only)';
        case 'one_significant'
            suffix = 'significant under exactly one method only (triangles only)';
    end
    title(tl, sprintf('Lag comparison (left) | EV vs PSTH z score (right) -- %s', suffix), ...
        'FontSize', style.title_font_size, 'Interpreter', 'none');
end

%% LOCAL_REGRESSION An unweighted least-squares line over the plotted (masked) points.
function local_regression(ax, x, y, mask)
    xv = x(mask); yv = y(mask);
    valid = isfinite(xv) & isfinite(yv);
    xv = xv(valid); yv = yv(valid);
    if numel(xv) < 2 || numel(unique(xv)) < 2; return; end
    coef = polyfit(xv, yv, 1);
    xx = [min(xv), max(xv)];
    plot(ax, xx, polyval(coef, xx), 'k-', 'LineWidth', 1.1, ...
        'HandleVisibility', 'off');
end

%% LOCAL_DRAW Scatter every behaviour's points, shaped by which method(s) called it significant.
function mask = local_draw(ax, x, y, C, colors, selection)
    mask = isfinite(x) & isfinite(y);
    if strcmp(selection, 'any_significant')
        mask = mask & (C.psth_sig | C.pls_sig);
    elseif strcmp(selection, 'both_significant')
        mask = mask & C.psth_sig & C.pls_sig;
    elseif strcmp(selection, 'one_significant')
        mask = mask & xor(C.psth_sig, C.pls_sig);
    end
    for b = 1:numel(C.behaviours)
        valid = mask(:, b);
        both = valid & C.psth_sig(:, b) & C.pls_sig(:, b);
        psthOnly = valid & C.psth_sig(:, b) & ~C.pls_sig(:, b);
        plsOnly = valid & ~C.psth_sig(:, b) & C.pls_sig(:, b);
        neither = valid & ~C.psth_sig(:, b) & ~C.pls_sig(:, b);
        local_marker(ax, x(:, b), y(:, b), both, 'o', colors(b, :), true);
        local_marker(ax, x(:, b), y(:, b), psthOnly, '^', colors(b, :), true);
        local_marker(ax, x(:, b), y(:, b), plsOnly, 'v', colors(b, :), true);
        local_marker(ax, x(:, b), y(:, b), neither, 'x', [0.62 0.62 0.62], false);
    end
end

%% LOCAL_MARKER Scatter one significance-agreement subset with a given marker shape.
function local_marker(ax, x, y, mask, marker, color, filled)
    if ~any(mask); return; end
    if filled
        scatter(ax, x(mask), y(mask), 24, color, marker, 'filled', ...
            'MarkerFaceAlpha', 0.78);
    else
        scatter(ax, x(mask), y(mask), 18, color, marker, 'LineWidth', 0.55);
    end
end

%% LOCAL_LEGEND One legend covering behaviour colour and significance-agreement shape.
function local_legend(ax, behaviours, colors, selection, style)
    showTriangles = ~strcmp(selection, 'both_significant');
    nEntries = numel(behaviours) + strcmp(selection, 'all') + 2 * showTriangles;
    h = gobjects(1, nEntries); labels = cell(1, nEntries);
    entry = 0;
    for b = 1:numel(behaviours)
        entry = entry + 1;
        h(entry) = plot(ax, NaN, NaN, 'o', 'MarkerSize', 5, ...
            'MarkerFaceColor', colors(b, :), 'MarkerEdgeColor', colors(b, :));
        labels{entry} = behaviours{b};
    end
    grey = [0.45 0.45 0.45];
    if strcmp(selection, 'all')
        entry = entry + 1;
        h(entry) = plot(ax, NaN, NaN, 'x', 'MarkerSize', 5, ...
            'MarkerEdgeColor', grey);
        labels{entry} = 'neither';
    end
    if showTriangles
        for item = {{'^', 'PSTH only'}, {'v', 'PLS only'}}
            entry = entry + 1;
            h(entry) = plot(ax, NaN, NaN, item{1}{1}, 'MarkerSize', 5, ...
                'MarkerFaceColor', grey, 'MarkerEdgeColor', grey);
            labels{entry} = item{1}{2};
        end
    end
    legend(ax, h, labels, 'Location', 'eastoutside', 'Box', 'on', ...
        'FontSize', style.font_size - 1, 'Interpreter', 'none');
end

%% LOCAL_STATS Pearson correlation (and optionally CCC) over the masked, finite pairs.
function [r, p, n, ccc] = local_stats(x, y, mask, computeCcc)
    x = x(mask); y = y(mask);
    valid = isfinite(x) & isfinite(y);
    x = x(valid); y = y(valid); n = numel(x);
    r = NaN; p = NaN; ccc = NaN;
    if n >= 3
        [r, p] = corr(x, y, 'Type', 'Pearson');
    end
    if computeCcc && n >= 2
        cv = cov(x, y, 1);
        ccc = 2 * cv(1, 2) / (cv(1, 1) + cv(2, 2) + (mean(x) - mean(y))^2);
    end
end

%% LOCAL_P Format a p-value for display, with a floor at scientific notation.
function s = local_p(p)
    if ~isfinite(p)
        s = 'n/a';
    elseif p < 0.001
        s = sprintf('%.2e', p);
    else
        s = sprintf('%.3f', p);
    end
end

%% LOCAL_SHARED_LIMITS Axis limits shared across both conditions' panels.
function [lagLim, zLim, evLim] = local_shared_limits(P, selection)
    z = []; ev = [];
    for c = 1:numel(P)
        effectMask = isfinite(P{c}.psth_peak_z) & isfinite(P{c}.pls_ev);
        if strcmp(selection, 'any_significant')
            sig = P{c}.psth_sig | P{c}.pls_sig;
            effectMask = effectMask & sig;
        elseif strcmp(selection, 'both_significant')
            sig = P{c}.psth_sig & P{c}.pls_sig;
            effectMask = effectMask & sig;
        elseif strcmp(selection, 'one_significant')
            sig = xor(P{c}.psth_sig, P{c}.pls_sig);
            effectMask = effectMask & sig;
        end
        z = [z; P{c}.psth_peak_z(effectMask)]; %#ok<AGROW>
        ev = [ev; 100 * P{c}.pls_ev(effectMask)]; %#ok<AGROW>
    end
    % Fixed to the PLS lag scan's own range (csp_params_pls lag_range_ms),
    % not the data's, so a condition/selection with every point on one side
    % still shows the full leads/follows axis rather than cropping to
    % whichever half happened to be populated -- same fix as csp_fig_population_map.
    lagLim = [-400, 400];
    zLim = local_padded_limits(z, true);
    evLim = local_padded_limits(ev, false);
end

%% LOCAL_PADDED_LIMITS Data-driven axis limits with a small margin.
function lim = local_padded_limits(v, startAtZero)
    v = v(isfinite(v));
    if startAtZero
        lo = 0;
    else
        lo = min([v; 0]);
    end
    hi = max([v; 1]);
    pad = max(0.5, 0.06 * (hi - lo));
    lim = [lo - (~startAtZero) * pad, hi + pad];
end

%% LOCAL_POOL Concatenate one condition's comparisons across datasets.
function pooled = local_pool(R, behaviours)
    fields = {'cluster_ids', 'psth_lag_ms', 'pls_lag_ms', 'psth_peak_z', ...
        'pls_ev', 'psth_sig', 'pls_sig'};
    pooled = struct('behaviours', {behaviours});
    for f = 1:numel(fields)
        pooled.(fields{f}) = [];
    end
    for r = 1:numel(R)
        if ~isequal(R{r}.behaviours, behaviours)
            error('csp_fig_psth_pls_group:behaviours', ...
                'All comparisons must use the same behaviour order.');
        end
        for f = 1:numel(fields)
            name = fields{f};
            pooled.(name) = cat(1, pooled.(name), R{r}.(name));
        end
    end
end

%% LOCAL_AS_CELL Accept either one comparison struct or a cell array of them.
function R = local_as_cell(comparisons)
    if iscell(comparisons)
        R = comparisons(:)';
    else
        R = {comparisons};
    end
end
