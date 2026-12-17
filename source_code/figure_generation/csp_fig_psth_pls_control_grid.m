%% CSP_FIG_PSTH_PLS_CONTROL_GRID Full per-neuron PSTH+PLS overlay/raster control sheet.
%
%   figHandles = csp_fig_psth_pls_control_grid(records, condition, style)
%   figHandles = csp_fig_psth_pls_control_grid(records, condition, style, 'rows_per_page', 6)
%
% One ROW per matched (PSTH, PLS) neuron, 8 COLUMNS = 4 behaviours x
% {overlay, raster}. This is a control/QC sheet, not a manuscript figure: it
% lets every individual pair behind a group agreement pie
% (csp_fig_psth_pls_agreement.m) be inspected directly, in the same order
% every time.
%
% Overlay panel: PSTH null-z (left axis, solid) and PLS EV-vs-lag (right axis,
% dotted -- same panel as csp_fig_psth_pls_peak_overlay.m's single-pair
% version), both traces in the SAME behaviour colour when that (neuron,
% behaviour, method) pair is significant, gray otherwise -- line STYLE (solid
% vs dotted), not colour, is what tells the two methods apart, since PSTH and
% PLS significance can disagree for the same pair and a darker/lighter shade
% of the same colour reads as barely-there next to the full-strength trace. A
% filled dot marks each trace's own peak (max |PSTH z|; max PLS EV), so the
% lag/value that actually drives that trace's story doesn't have to be
% eyeballed off the axis. A dot in the top-right corner marks this neuron's
% overall PSTH/PLS agreement category, using csp_fig_psth_pls_agreement.m's
% exact five-way definition and palette (Match++/Match--/PSTH only/PLS
% only/Mismatch, computed across all of this neuron's behaviours, not just
% the one in that column). The row label (first column only) names both
% methods' own significant preferred behaviour, so a PSTH-vs-PLS disagreement
% is readable without hunting across all 4 panels for the tallest peak.
%
% Raster panel: every spike, one line per event occurrence, in the
% behaviour's colour -- the raw data behind the overlay panel's PSTH trace,
% drawn once regardless of significance (it isn't itself a decision).
%
% RECORDS is built by csp_run_psth_pls_control_grid; each element needs:
%   .dataset_id, .mouse_id, .cluster_id
%   .behaviours          1 x 4 cell, the SAME order/names in every record
%   .psth_time_ms        1 x nBins
%   .psth_z              4 x nBins (null-z, one row per behaviour)
%   .psth_sig            1 x 4 logical
%   .pls_lags_ms         1 x nLags
%   .pls_ev_percent      4 x nLags
%   .pls_sig             1 x 4 logical
%   .aligned              1 x 4 cell of .time_s/.event_index/.n_events (raster)
%   .category            1 (Match++) .. 5 (Mismatch)
%   .psth_preferred_behaviour, .pls_preferred_behaviour   name strings, or 'none'
%
% Author: Charlotte Bichara, Antoine Valera

function figHandles = csp_fig_psth_pls_control_grid(records, condition, style, varargin)
    arguments
        records
        condition (1, :) char
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end
    opts = csp_parse_options(struct('rows_per_page', 6), ...
        'csp_fig_psth_pls_control_grid', varargin);

    if isempty(records)
        error('csp_fig_psth_pls_control_grid:noRecords', 'RECORDS is empty.');
    end

    categoryLabels = {'Match (++)', 'Match (--)', 'PSTH only', 'PLS only', 'Mismatch'};
    % Same palette as csp_fig_psth_pls_agreement.m's pie, so a dot in this
    % grid always means the same thing as a slice in that group figure.
    categoryColors = [0.20 0.55 0.20; 0.72 0.86 0.62; 0.20 0.47 0.80; 0.88 0.53 0.20; 0.60 0.60 0.60];

    behaviours = records(1).behaviours;
    nBeh = numel(behaviours);
    behaviourColors = csp_behaviour_colors(behaviours, style);

    %% paginate rows and draw each page as its own tiled figure
    nRows = numel(records);
    rowsPerPage = opts.rows_per_page;
    nPages = ceil(nRows / rowsPerPage);
    figHandles = gobjects(1, nPages);

    % This is a wide QC sheet meant to fill a screen, not a print figure --
    % 8 narrow columns at the usual double_column_cm print width squeezed
    % every panel unreadably. A fixed wide canvas (~6 cm/column) plus a
    % fixed per-row height keeps panels legible regardless of how many rows
    % a page holds.
    widthCm = 48;
    rowHeightCm = 4.2;
    marginCm = 1.8;

    for page = 1:nPages
        rowIdx = (page - 1) * rowsPerPage + 1 : min(page * rowsPerPage, nRows);
        nR = numel(rowIdx);

        heightCm = rowHeightCm * nR + marginCm;
        figHandles(page) = csp_new_figure(style, ...
            sprintf('PSTH/PLS control grid %s page %d', condition, page), widthCm, heightCm / widthCm);
        tl = tiledlayout(figHandles(page), nR, 2 * nBeh, 'Padding', 'compact', 'TileSpacing', 'compact');

        for r = 1:nR
            rec = records(rowIdx(r));
            for b = 1:nBeh
                %% overlay: PSTH null-z (left) + PLS EV-vs-lag (right), category dot
                axOv = nexttile(tl, (r - 1) * 2 * nBeh + 2 * (b - 1) + 1);
                local_draw_overlay(axOv, rec, b, behaviourColors(b, :), categoryColors(rec.category, :), style);
                if b == 1
                    ylabel(axOv, sprintf('%s #%d\nPSTH pref: %s\nPLS pref: %s', ...
                        rec.mouse_id, rec.cluster_id, ...
                        rec.psth_preferred_behaviour, rec.pls_preferred_behaviour), ...
                        'FontSize', max(4, style.font_size - 3), 'Interpreter', 'none', 'FontWeight', 'bold');
                end
                if r == 1
                    title(axOv, sprintf('%s\noverlay', behaviours{b}), ...
                        'Interpreter', 'none', 'FontSize', max(4, style.font_size - 1));
                end

                %% raster: raw spikes for the same behaviour, unfiltered by significance
                axR = nexttile(tl, (r - 1) * 2 * nBeh + 2 * (b - 1) + 2);
                local_draw_raster(axR, rec, b, behaviourColors(b, :), style);
                if r == 1
                    title(axR, sprintf('%s\nraster', behaviours{b}), ...
                        'Interpreter', 'none', 'FontSize', max(4, style.font_size - 1));
                end
            end
        end

        %% one shared category legend per page
        legendAx = nexttile(tl, 1);
        legendHandles = gobjects(1, numel(categoryLabels));
        for c = 1:numel(categoryLabels)
            legendHandles(c) = patch(legendAx, NaN, NaN, categoryColors(c, :));
        end
        lg = legend(legendAx, legendHandles, categoryLabels, 'Orientation', 'horizontal', ...
            'NumColumns', 5, 'Box', 'off', 'FontSize', max(4, style.font_size - 1));
        lg.Layout.Tile = 'south';

        title(tl, sprintf( ...
            '%s -- PSTH/PLS control grid, page %d/%d (neurons %d-%d of %d) -- PSTH z (left) + PLS EV%% vs lag (right), colour = significant, gray = not', ...
            local_condition_label(condition), page, nPages, rowIdx(1), rowIdx(end), nRows), ...
            'Interpreter', 'none', 'FontSize', style.title_font_size);
    end
end

%% LOCAL_DRAW_OVERLAY PSTH null-z (left axis, solid) and PLS EV-vs-lag (right axis, dotted)
%% for one (neuron, behaviour), each with a filled dot at its own peak.
function local_draw_overlay(ax, rec, b, behaviourColor, dotColor, style)
    gray = [0.6, 0.6, 0.6];
    hold(ax, 'on');

    yyaxis(ax, 'left');
    zTrace = rec.psth_z(b, :);
    psthColor = behaviourColor;
    if ~rec.psth_sig(b); psthColor = gray; end
    plot(ax, rec.psth_time_ms, zTrace, '-', 'Color', psthColor, 'LineWidth', 1.0);
    [psthPeakAbsZ, psthPeakIdx] = max(abs(zTrace), [], 'omitnan');
    if isfinite(psthPeakAbsZ)
        plot(ax, rec.psth_time_ms(psthPeakIdx), zTrace(psthPeakIdx), 'o', ...
            'MarkerSize', 4.5, 'MarkerFaceColor', psthColor, 'MarkerEdgeColor', 'none');
    end
    yline(ax, 0, ':', 'Color', [0.75, 0.75, 0.75], 'LineWidth', 0.4);
    ax.YAxis(1).Color = [0.10, 0.10, 0.10];

    yyaxis(ax, 'right');
    evTrace = rec.pls_ev_percent(b, :);
    % Same colour as PSTH (not a darker shade) -- a darker shade of the same
    % hue was barely legible against the solid trace; line STYLE (dotted, thin)
    % is what separates the two methods here, not colour.
    plsColor = behaviourColor;
    if ~rec.pls_sig(b); plsColor = gray; end
    plot(ax, rec.pls_lags_ms, evTrace, ':', 'Color', plsColor, 'LineWidth', 1.1);
    [plsPeakEv, plsPeakIdx] = max(evTrace, [], 'omitnan');
    if isfinite(plsPeakEv)
        plot(ax, rec.pls_lags_ms(plsPeakIdx), evTrace(plsPeakIdx), 'o', ...
            'MarkerSize', 4.5, 'MarkerFaceColor', plsColor, 'MarkerEdgeColor', 'none');
    end
    ax.YAxis(2).Color = plsColor;

    xline(ax, 0, ':', 'Color', [0.62, 0.62, 0.62], 'LineWidth', 0.5);
    local_set_shared_xaxis(ax, rec, style);
    box(ax, 'off');

    % Category dot: fixed corner, normalized axes coordinates so it stays put
    % regardless of each panel's own y-range.
    text(ax, 0.92, 0.90, '\bullet', 'Units', 'normalized', 'Color', dotColor, ...
        'FontSize', 15, 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
end

%% LOCAL_DRAW_RASTER Every spike for one (neuron, behaviour), one line per event occurrence.
function local_draw_raster(ax, rec, b, behaviourColor, style)
    hold(ax, 'on');
    a = rec.aligned{b};
    if ~isempty(a.time_s)
        plot(ax, a.time_s * 1000, a.event_index, '.', 'Color', behaviourColor, 'MarkerSize', 3);
    end
    xline(ax, 0, 'Color', [0.3, 0.3, 0.3], 'LineWidth', 0.6);
    local_set_shared_xaxis(ax, rec, style);
    ylim(ax, [0.5, max(1, a.n_events) + 0.5]);
    set(ax, 'YDir', 'reverse');
    box(ax, 'off');
end

%% LOCAL_SET_SHARED_XAXIS Three ticks only (start/0/end) -- with 8 columns per row, MATLAB's
%% default 5-tick autoscale overlaps neighbouring labels; every panel already carries its own
%% xline(0), so the tick count can drop without losing where zero is.
function local_set_shared_xaxis(ax, rec, style)
    xlim(ax, [rec.psth_time_ms(1), rec.psth_time_ms(end)]);
    set(ax, 'XTick', [rec.psth_time_ms(1), 0, rec.psth_time_ms(end)], ...
        'FontSize', max(4, style.font_size - 3));
end

%% LOCAL_CONDITION_LABEL Title-cased condition label.
function label = local_condition_label(condition)
    label = [upper(condition(1)), lower(condition(2:end))];
end
