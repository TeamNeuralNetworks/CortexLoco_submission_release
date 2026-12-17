%% CSP_FIG_PSTH_PLS_PEAK_OVERLAY Inspect PSTH and PLS lag-profile peak placement.
%
%   figs = csp_fig_psth_pls_peak_overlay(plsResults, psthResults)
%
% Creates paginated panels for every matched neuron x behaviour pair whose
% selected PLS-EV or PSTH-|null-z| threshold is cleared.  Each panel overlays
% the PSTH null-z trace (black, left axis) with the PLS lag-resolved
% contribution profile that underlies Fig. 5C's best-lag estimate (behaviour colour,
% right axis).  A black dashed line marks the PSTH max-|z| lag and a coloured
% dotted line marks the PLS max-EV lag.  The two methods have different
% units, so the shared lag axis is paired with separate y axes rather than
% arbitrarily normalising either curve.
%
% Options:
%   'condition'       condition to display (default 'runway')
%   'selection'       'pls_ev' (default) or 'psth_abs_z'
%   'min_ev_percent'  strict lower PLS-EV threshold for 'pls_ev' (default 2)
%   'min_psth_abs_z'  strict PSTH max-|null-z| threshold for 'psth_abs_z'
%                    (default 4)
%   'other_method_nonsignificant' require the method not used for selection
%                    to be non-significant (default false)
%   'panels_per_page' maximum panels on each PDF page (default 16)
%
% This is a Fig. 5C diagnostic extension, not a manuscript-manifest row.
%
% Author: Charlotte Bichara, Antoine Valera

function figHandles = csp_fig_psth_pls_peak_overlay(plsResults, psthResults, style, varargin)
    arguments
        plsResults
        psthResults
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct( ...
        'condition', 'runway', 'selection', 'pls_ev', 'min_ev_percent', 2, ...
        'min_psth_abs_z', 4, 'other_method_nonsignificant', false, ...
        'panels_per_page', 16), ...
        'csp_fig_psth_pls_peak_overlay', varargin);
    opts.selection = validatestring(opts.selection, {'pls_ev', 'psth_abs_z'});
    validateattributes(opts.min_ev_percent, {'numeric'}, {'scalar', 'finite'});
    validateattributes(opts.min_psth_abs_z, {'numeric'}, {'scalar', 'finite', 'nonnegative'});
    validateattributes(opts.panels_per_page, {'numeric'}, {'scalar', 'integer', 'positive'});

    P = local_as_cell(plsResults);
    S = local_as_cell(psthResults);
    validateattributes(opts.other_method_nonsignificant, {'logical', 'numeric'}, {'scalar'});
    opts.other_method_nonsignificant = logical(opts.other_method_nonsignificant);
    records = local_records(P, S, char(opts.condition), opts);
    thresholdLabel = local_threshold_label(opts);
    if isempty(records)
        error('csp_fig_psth_pls_peak_overlay:noPairs', ...
            'No %s pairs had %s with both traces available.', ...
            opts.condition, thresholdLabel);
    end

    nPanels = numel(records);
    nCols = min(4, opts.panels_per_page);
    nRows = ceil(opts.panels_per_page / nCols);
    nPages = ceil(nPanels / opts.panels_per_page);
    figHandles = gobjects(1, nPages);
    for page = 1:nPages
        first = (page - 1) * opts.panels_per_page + 1;
        last = min(page * opts.panels_per_page, nPanels);
        pageRecords = records(first:last);
        figHandles(page) = csp_new_figure(style, 'PSTH and PLS lag-profile peaks', ...
            'double', 0.90);
        tl = tiledlayout(figHandles(page), nRows, nCols, ...
            'Padding', 'compact', 'TileSpacing', 'compact');
        for k = 1:numel(pageRecords)
            ax = nexttile(tl, k);
            local_panel(ax, pageRecords(k), style, ...
                mod(k - 1, nCols) == 0, mod(k, nCols) == 0, ...
                k > numel(pageRecords) - nCols);
        end
        title(tl, {sprintf('%s mismatch profiles [page %d/%d, pairs %d-%d of %d]', ...
                opts.condition, page, nPages, first, last, nPanels), ...
            thresholdLabel, ...
            'black = PSTH null-z (dashed peak); colour = PLS lag effect (dotted peak when resolved)'}, ...
            'Interpreter', 'none', 'FontSize', style.title_font_size);
    end
end

%% LOCAL_PANEL One matched neuron x behaviour with a common lag axis and two y axes.
function local_panel(ax, rec, style, showLeftLabel, showRightLabel, showXLabel)
    hold(ax, 'on');
    yyaxis(ax, 'left');
    plot(ax, rec.psth_time_ms, rec.psth_z, '-', 'Color', [0.10, 0.10, 0.10], ...
        'LineWidth', 0.8);
    yline(ax, 0, ':', 'Color', [0.72, 0.72, 0.72], 'LineWidth', 0.45);
    plot(ax, rec.psth_peak_lag_ms, rec.psth_peak_z, 'o', 'MarkerSize', 3.8, ...
        'MarkerFaceColor', [0.10, 0.10, 0.10], 'MarkerEdgeColor', 'none');
    ax.YAxis(1).Color = [0.10, 0.10, 0.10];
    if showLeftLabel
        ylabel(ax, 'PSTH null-z');
    else
        ax.YAxis(1).TickLabels = {};
    end

    yyaxis(ax, 'right');
    plot(ax, rec.pls_lags_ms, rec.pls_ev_percent, '-', 'Color', rec.color, ...
        'LineWidth', 1.0);
    yline(ax, 0, ':', 'Color', [0.72, 0.72, 0.72], 'LineWidth', 0.45);
    if isfinite(rec.pls_peak_lag_ms)
        plot(ax, rec.pls_peak_lag_ms, rec.pls_peak_ev_percent, 'o', 'MarkerSize', 3.8, ...
            'MarkerFaceColor', rec.color, 'MarkerEdgeColor', 'none');
    end
    ax.YAxis(2).Color = rec.color;
    if showRightLabel
        ylabel(ax, 'PLS lag effect, \DeltaEV (%)');
    else
        ax.YAxis(2).TickLabels = {};
    end

    xline(ax, 0, ':', 'Color', [0.62, 0.62, 0.62], 'LineWidth', 0.55);
    xline(ax, rec.psth_peak_lag_ms, '--', 'Color', [0.10, 0.10, 0.10], ...
        'LineWidth', 0.7);
    if isfinite(rec.pls_peak_lag_ms)
        xline(ax, rec.pls_peak_lag_ms, ':', 'Color', rec.color, 'LineWidth', 1.0);
    end
    xlim(ax, [-400, 400]);
    box(ax, 'off');
    if showXLabel
        xlabel(ax, 'Lag from event (ms)');
    else
        ax.XTickLabel = {};
    end
    plsLagLabel = 'PLS no resolved lag';
    if isfinite(rec.pls_peak_lag_ms)
        plsLagLabel = sprintf('PLS %+d ms', round(rec.pls_peak_lag_ms));
    end
    title(ax, sprintf('%s | cl %d | %s\nfull EV %.1f%%; PSTH %+d ms; %s', ...
        rec.dataset_id, rec.cluster_id, rec.behaviour, rec.best_ev_percent, ...
        round(rec.psth_peak_lag_ms), plsLagLabel), ...
        'Interpreter', 'none', 'FontSize', max(5, style.font_size - 2), ...
        'FontWeight', 'normal');
end

%% LOCAL_RECORDS Match PLS/PSTH datasets, neurons and behaviour labels before thresholding.
function records = local_records(P, S, condition, opts)
    records = local_empty_records();
    for r = 1:numel(P)
        pls = P{r};
        if ~strcmpi(pls.condition, condition)
            continue
        end
        hit = find(cellfun(@(x) strcmp(x.dataset_id, pls.dataset_id), S));
        if numel(hit) ~= 1
            error('csp_fig_psth_pls_peak_overlay:matchDataset', ...
                'Expected exactly one PSTH result for PLS dataset %s; found %d.', ...
                pls.dataset_id, numel(hit));
        end
        psth = S{hit};
        if ~strcmpi(psth.condition, condition)
            error('csp_fig_psth_pls_peak_overlay:conditionMismatch', ...
                'PLS/PSTH conditions differ for %s.', pls.dataset_id);
        end
        [hasBehaviour, psthBehaviour] = ismember(pls.behaviours, psth.events);
        if ~all(hasBehaviour)
            error('csp_fig_psth_pls_peak_overlay:behaviours', ...
                'PSTH result for %s lacks one or more PLS behaviours.', pls.dataset_id);
        end
        [sharedIds, iPls, iPsth] = intersect(pls.cluster_ids, psth.cluster_ids, 'stable');
        if isempty(sharedIds)
            error('csp_fig_psth_pls_peak_overlay:noSharedClusters', ...
                'PLS and PSTH results share no clusters for %s.', pls.dataset_id);
        end
        colors = csp_behaviour_colors(pls.behaviours);
        for n = 1:numel(sharedIds)
            for b = 1:numel(pls.behaviours)
                bestEvPercent = 100 * pls.best_ev(iPls(n), b);
                z = reshape(psth.psth_null_z(iPsth(n), psthBehaviour(b), :), 1, []);
                ev = 100 * reshape(pls.ev(iPls(n), b, :), 1, []);
                if ~any(isfinite(z)) || ~any(isfinite(ev))
                    continue
                end
                [psthPeakZ, psthPeakIdx] = max(abs(z), [], 'omitnan');
                psthPeakAbsZ = psthPeakZ;
                if z(psthPeakIdx) < 0
                    psthPeakZ = -psthPeakZ;
                end
                psthSig = logical(psth.significant(iPsth(n), psthBehaviour(b)));
                plsSig = pls.null.p_value(iPls(n), b) < pls.null.alpha;
                switch opts.selection
                    case 'pls_ev'
                        keep = isfinite(bestEvPercent) && bestEvPercent > opts.min_ev_percent;
                        otherNonSignificant = ~psthSig;
                    case 'psth_abs_z'
                        keep = isfinite(psthPeakAbsZ) && psthPeakAbsZ > opts.min_psth_abs_z;
                        otherNonSignificant = ~plsSig;
                end
                if ~keep || (opts.other_method_nonsignificant && ~otherNonSignificant)
                    continue
                end
                % Re-evaluate flatness from the plotted profile so regenerated
                % diagnostics are also correct for older saved PLS artifacts
                % that still contain max()'s first-lag tie-break.
                plsPeakIdx = local_resolved_peak_index(ev);
                if isfinite(plsPeakIdx)
                    plsPeakEv = ev(plsPeakIdx);
                    plsPeakLagMs = pls.lags_ms(plsPeakIdx);
                else
                    plsPeakEv = NaN;
                    plsPeakLagMs = NaN;
                end
                rec = struct( ...
                    'dataset_id', pls.dataset_id, ...
                    'cluster_id', sharedIds(n), ...
                    'behaviour', pls.behaviours{b}, ...
                    'color', colors(b, :), ...
                    'best_ev_percent', bestEvPercent, ...
                    'psth_time_ms', psth.time_ms, ...
                    'psth_z', z, ...
                    'psth_peak_lag_ms', psth.time_ms(psthPeakIdx), ...
                    'psth_peak_z', psthPeakZ, ...
                    'psth_peak_abs_z', psthPeakAbsZ, ...
                    'pls_lags_ms', pls.lags_ms, ...
                    'pls_ev_percent', ev, ...
                    'pls_peak_lag_ms', plsPeakLagMs, ...
                    'pls_peak_ev_percent', plsPeakEv);
                records(end+1) = rec; %#ok<AGROW>
            end
        end
    end
end

%% LOCAL_RESOLVED_PEAK_INDEX Return NaN when a lag profile has no unique structure.
function idx = local_resolved_peak_index(values)
    [peak, idx] = max(values, [], 'omitnan');
    profileRange = max(values, [], 'omitnan') - min(values, [], 'omitnan');
    if ~isfinite(peak) || profileRange < 10 * eps(max(abs(peak), 1))
        idx = NaN;
    end
end

%% LOCAL_EMPTY_RECORDS Typed empty structure for robust record accumulation.
function records = local_empty_records()
    records = struct('dataset_id', {}, 'cluster_id', {}, 'behaviour', {}, ...
        'color', {}, 'best_ev_percent', {}, 'psth_time_ms', {}, 'psth_z', {}, ...
        'psth_peak_lag_ms', {}, 'psth_peak_z', {}, 'psth_peak_abs_z', {}, 'pls_lags_ms', {}, ...
        'pls_ev_percent', {}, 'pls_peak_lag_ms', {}, 'pls_peak_ev_percent', {});
end

%% LOCAL_THRESHOLD_LABEL Human-readable strict selector used in figure headers and errors.
function label = local_threshold_label(opts)
    switch opts.selection
        case 'pls_ev'
            label = sprintf('PLS EV > %g%%', opts.min_ev_percent);
        case 'psth_abs_z'
            label = sprintf('PSTH |null-z| > %g', opts.min_psth_abs_z);
    end
    if opts.other_method_nonsignificant
        switch opts.selection
            case 'pls_ev'
                label = [label, ' and PSTH non-significant'];
            case 'psth_abs_z'
                label = [label, ' and PLS non-significant'];
        end
    end
end

%% LOCAL_AS_CELL Accept one results struct or a cell array of them.
function R = local_as_cell(results)
    if iscell(results)
        R = results(:)';
    else
        R = {results};
    end
end
