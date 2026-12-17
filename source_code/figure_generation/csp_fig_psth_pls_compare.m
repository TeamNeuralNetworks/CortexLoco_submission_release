%% CSP_FIG_PSTH_PLS_COMPARE Scatter the PSTH and PLS estimates against each other.
%
%   figHandle = csp_fig_psth_pls_compare(csp_compare_psth_pls(pls, psth))
%   figHandle = csp_fig_psth_pls_compare(comparison, csp_figure_style())
%
% Left: PSTH latency against PLS best lag, one dot per (neuron, behaviour), with
% the identity line. Points near it mean the two methods place the neuron's
% response at the same delay. Right: PLS explained variance against PSTH peak
% |z|, the two effect sizes. Colour encodes behaviour; when both nulls were
% computed the marker encodes which method called the pair significant
% (o = both, ^ = PSTH only, v = PLS only, x = neither).
%
% A cell array pools datasets without refitting either analysis. Use
% 'selection','both_significant' to display only pairs called significant by
% both null-corrected methods.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandle = csp_fig_psth_pls_compare(comparison, style, varargin)
    arguments
        comparison
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end

    opts = csp_parse_options(struct('selection', 'all'), ...
        'csp_fig_psth_pls_compare', varargin);
    comparison = local_pool(comparison);
    selection = validatestring(opts.selection, {'all', 'both_significant'});
    behaviours = comparison.behaviours;
    colors = csp_behaviour_colors(behaviours, style);
    showSig = comparison.pls_has_null && comparison.psth_has_null;
    if strcmp(selection, 'both_significant') && ~showSig
        error('csp_fig_psth_pls_compare:noNull', ...
            'The significant-only view requires null results from both methods.');
    end

    figHandle = csp_new_figure(style, ...
        sprintf('PSTH vs PLS: %s', comparison.dataset_id), 'double', 0.62);
    tl = tiledlayout(1, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% panel 1: lag vs lag
    ax = nexttile;
    hold(ax, 'on');
    x = comparison.psth_lag_ms;
    y = comparison.pls_lag_ms;
    % Fixed to the PLS lag scan's own range (csp_params_pls lag_range_ms), not
    % the data's, so a dataset with every point on one side still shows the
    % full leads/follows axis -- same fix as csp_fig_population_map.
    lims = [-400, 400];
    plot(ax, lims, lims, '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 0.6);
    xline(ax, 0, 'Color', [0.85 0.85 0.85]);
    yline(ax, 0, 'Color', [0.85 0.85 0.85]);
    local_scatter(ax, x, y, colors, comparison, showSig, selection);
    local_regression(ax, x, y, comparison, selection);
    xlim(ax, lims); ylim(ax, lims);
    axis(ax, 'square'); box(ax, 'off');
    xlabel(ax, 'PSTH latency (ms)');
    ylabel(ax, 'PLS best lag (ms)');
    title(ax, sprintf('Lag agreement  (%s)', local_corr_note(x, y, comparison, showSig)), ...
        'FontWeight', 'normal', 'FontSize', style.font_size);

    %% panel 2: EV vs |z|
    ax = nexttile;
    hold(ax, 'on');
    x = 100 * comparison.pls_ev;
    y = comparison.psth_peak_z;
    local_scatter(ax, x, y, colors, comparison, showSig, selection);
    local_regression(ax, x, y, comparison, selection);
    box(ax, 'off');
    xlabel(ax, 'PLS explained variance (%)');
    ylabel(ax, 'PSTH peak |z|');
    title(ax, sprintf('Effect size  (%s)', local_corr_note(x, y, comparison, showSig)), ...
        'FontWeight', 'normal', 'FontSize', style.font_size);

    local_legend(ax, behaviours, colors, showSig, style, selection);

    title(tl, sprintf('PSTH vs PLS  --  %s  (%d neurons)%s%s', comparison.dataset_id, ...
        numel(comparison.cluster_ids), local_null_note(showSig, selection), ...
        local_selection_note(selection)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_REGRESSION An unweighted least-squares line over the plotted (masked) points.
function local_regression(ax, x, y, comparison, selection)
    mask = isfinite(x) & isfinite(y);
    if strcmp(selection, 'both_significant')
        mask = mask & comparison.pls_sig & comparison.psth_sig;
    end
    xv = x(mask); yv = y(mask);
    if numel(xv) < 2 || numel(unique(xv)) < 2; return; end
    coef = polyfit(xv, yv, 1);
    xx = [min(xv), max(xv)];
    plot(ax, xx, polyval(coef, xx), 'k-', 'LineWidth', 1.1, ...
        'HandleVisibility', 'off');
end

%% LOCAL_SCATTER One coloured point per (neuron, behaviour), shape by agreement.
function local_scatter(ax, x, y, colors, comparison, showSig, selection)
    nB = numel(comparison.behaviours);
    sz = 26;
    for b = 1:nB
        xb = x(:, b);
        yb = y(:, b);
        v = isfinite(xb) & isfinite(yb);
        if strcmp(selection, 'both_significant')
            v = v & comparison.pls_sig(:, b) & comparison.psth_sig(:, b);
        end
        if ~any(v); continue; end
        if showSig
            pls = comparison.pls_sig(:, b);
            psth = comparison.psth_sig(:, b);
            local_marker(ax, xb, yb, v &  pls &  psth, 'o', colors(b, :), sz, true);
            local_marker(ax, xb, yb, v & ~pls &  psth, '^', colors(b, :), sz, true);
            local_marker(ax, xb, yb, v &  pls & ~psth, 'v', colors(b, :), sz, true);
            local_marker(ax, xb, yb, v & ~pls & ~psth, 'x', colors(b, :), sz, false);
        else
            scatter(ax, xb(v), yb(v), sz, colors(b, :), 'filled', ...
                'MarkerFaceAlpha', 0.7);
        end
    end
end

%% LOCAL_MARKER Scatter one significance-agreement subset with a given marker shape.
function local_marker(ax, x, y, mask, sym, color, sz, filled)
    if ~any(mask); return; end
    if filled
        scatter(ax, x(mask), y(mask), sz, color, sym, 'filled', 'MarkerFaceAlpha', 0.75);
    else
        scatter(ax, x(mask), y(mask), sz, color, sym, 'LineWidth', 1.0);
    end
end

%% LOCAL_CORR_NOTE Correlate the pairs that mean something, and say which those are.
%
% Pooling every pair is the wrong number, and it is the misleading one. The PSTH
% profile of a locomoting animal oscillates across the whole window, so on a
% neuron with no real event locking the argmax of |z| lands on an arbitrary
% cycle. Those pairs contribute pure scatter, and when there are eighty of them
% around a handful of real responses they set the pooled r almost by themselves.
%
% So when both nulls exist the correlation is taken over the pairs significant in
% BOTH, and the label says so. Without a null there is nothing to filter on, and
% the number is reported as the unfiltered thing it is rather than passed off as
% an agreement measure.
function s = local_corr_note(x, y, comparison, showSig)
    v = isfinite(x) & isfinite(y);
    if showSig
        v = v & comparison.psth_sig & comparison.pls_sig;
        label = 'both sig';
    else
        label = 'unfiltered';
    end
    if nnz(v) >= 3
        r = corr(x(v), y(v), 'Type', 'Pearson');
        s = sprintf('r = %.2f, n = %d %s', r, nnz(v), label);
    else
        s = sprintf('n = %d %s', nnz(v), label);
    end
end

%% LOCAL_LEGEND One horizontal legend in a reserved south tile.
function local_legend(ax, behaviours, colors, showSig, style, selection)
    h = gobjects(0);
    labels = {};
    for b = 1:numel(behaviours)
        h(end+1) = plot(ax, NaN, NaN, 'o', 'MarkerFaceColor', colors(b, :), ...
            'MarkerEdgeColor', 'none', 'MarkerSize', 5); %#ok<AGROW>
        labels{end+1} = behaviours{b}; %#ok<AGROW>
    end
    if showSig && strcmp(selection, 'all')
        grey = [0.5 0.5 0.5];
        syms = {'o', '^', 'v', 'x'};
        names = {'both sig', 'PSTH only', 'PLS only', 'neither'};
        for k = 1:4
            face = grey;
            if k == 4; face = 'none'; end
            h(end+1) = plot(ax, NaN, NaN, syms{k}, 'MarkerEdgeColor', grey, ...
                'MarkerFaceColor', face, 'MarkerSize', 5); %#ok<AGROW>
            labels{end+1} = names{k}; %#ok<AGROW>
        end
    end
    lg = legend(ax, h, labels, 'Orientation', 'horizontal', 'Box', 'off', ...
        'NumColumns', numel(labels), 'FontSize', style.font_size - 1);
    lg.Layout.Tile = 'south';
end

%% LOCAL_NULL_NOTE Explain the marker encoding, or the lack of a null.
function s = local_null_note(showSig, selection)
    if showSig
        if strcmp(selection, 'all')
            s = '  --  marker = significance agreement';
        else
            s = '';
        end
    else
        s = '  --  no null computed';
    end
end

%% LOCAL_SELECTION_NOTE Note when only both-method-significant pairs are shown.
function s = local_selection_note(selection)
    if strcmp(selection, 'both_significant')
        s = '  --  both-method significant pairs only';
    else
        s = '';
    end
end

%% LOCAL_POOL Concatenate compatible saved comparison artifacts by neuron.
function pooled = local_pool(comparison)
    if ~iscell(comparison)
        pooled = comparison;
        return
    end
    R = comparison(:)';
    if isempty(R)
        error('csp_fig_psth_pls_compare:empty', 'No comparison artifacts supplied.');
    end
    pooled = R{1};
    fields = {'cluster_ids', 'psth_lag_ms', 'pls_lag_ms', 'psth_peak_z', ...
        'pls_ev', 'psth_sig', 'pls_sig'};
    for r = 2:numel(R)
        if ~isequal(R{r}.behaviours, pooled.behaviours)
            error('csp_fig_psth_pls_compare:behaviours', ...
                'All pooled datasets must use the same behaviour order.');
        end
        for f = 1:numel(fields)
            name = fields{f};
            pooled.(name) = cat(1, pooled.(name), R{r}.(name));
        end
        pooled.pls_has_null = pooled.pls_has_null && R{r}.pls_has_null;
        pooled.psth_has_null = pooled.psth_has_null && R{r}.psth_has_null;
    end
    pooled.dataset_id = sprintf('%d datasets pooled', numel(R));
end
