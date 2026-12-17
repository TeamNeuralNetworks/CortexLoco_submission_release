%% CSP_FIG_NEURON_RASTER Event-locked raster and PSTH for one neuron.
%
%   figHandle = csp_fig_neuron_raster(results, style)              % best neuron
%   figHandle = csp_fig_neuron_raster(results, style, 'neuron', 7)
%   figHandle = csp_fig_neuron_raster(results, style, 'cluster_id', 53)
%
% One column per event channel. Top row: raster, one line per event occurrence,
% every spike within the window. Bottom row: the z-scored PSTH for the same
% channel, on a shared y scale, with the shuffle threshold when a null exists.
%
% This is the figure to look at before believing any summary. The raster shows
% whether a PSTH bump is carried by most steps or by a handful, which no
% averaged trace can distinguish -- and a mean over 50 events driven by 3 of
% them is the failure mode that summary statistics hide best.
%
% Author: Charlotte Bichara

function figHandle = csp_fig_neuron_raster(results, style, varargin)
    arguments
        results struct
        style struct = csp_figure_style()
    end
    arguments (Repeating)
        varargin
    end

    if ~isfield(results, 'aligned')
        error('csp_fig_neuron_raster:noAlignedSpikes', ...
            ['This results artifact has no .aligned field, so no raster can be drawn.\n' ...
             'It predates aligned-spike storage -- re-run csp_run_psth.']);
    end

    opts = local_parse(varargin{:});
    [z, zLabel, hasNull] = csp_psth_figure_data(results);
    n = local_pick(results, opts, z);

    events = results.events;
    nEvents = numel(events);
    t = results.time_ms;
    colors = csp_behaviour_colors(events, style);

    figHandle = csp_new_figure(style, ...
        sprintf('Raster cluster %d: %s', results.cluster_ids(n), results.dataset_id), ...
        'double', 0.45);
    tiledlayout(2, nEvents, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% top row: one raster per event channel
    rasterAxes = gobjects(1, nEvents);
    for e = 1:nEvents
        ax = nexttile(e);
        rasterAxes(e) = ax;
        hold(ax, 'on');
        a = results.aligned{n, e};
        if ~isempty(a.time_s)
            plot(ax, a.time_s * 1000, a.event_index, '.', ...
                'Color', colors(e, :), 'MarkerSize', 3);
        end
        xline(ax, 0, 'Color', [0.3 0.3 0.3], 'LineWidth', 0.6);
        xlim(ax, [t(1), t(end)]);
        ylim(ax, [0.5, max(1, a.n_events) + 0.5]);
        set(ax, 'XTickLabel', [], 'YDir', 'reverse');
        title(ax, sprintf('%s (%d)', events{e}, a.n_events), ...
            'Interpreter', 'none', 'FontSize', style.font_size, 'FontWeight', 'normal');
        if e == 1; ylabel(ax, 'Event #'); else; set(ax, 'YTickLabel', []); end
        box(ax, 'off');
    end

    %% bottom row: z-scored PSTH, one shared scale across all events
    zAll = z(n, :, :);
    yMax = max(abs(zAll(isfinite(zAll))));
    if isempty(yMax) || ~isfinite(yMax) || yMax <= 0; yMax = 1; end
    yMax = yMax * 1.15;

    psthAxes = gobjects(1, nEvents);
    for e = 1:nEvents
        ax = nexttile(nEvents + e);
        psthAxes(e) = ax;
        hold(ax, 'on');
        yline(ax, 0, 'Color', [0.85 0.85 0.85], 'LineWidth', 0.4);
        plot(ax, t, squeeze(z(n, e, :)), '-', ...
            'Color', colors(e, :), 'LineWidth', style.line_width);
        if hasNull
            thr = results.null.threshold_z(n, e);
            yline(ax, thr, '--', 'Color', style.null_color, 'LineWidth', 0.5);
            yline(ax, -thr, '--', 'Color', style.null_color, 'LineWidth', 0.5);
        end
        xline(ax, 0, 'Color', [0.3 0.3 0.3], 'LineWidth', 0.6);
        xlim(ax, [t(1), t(end)]);
        ylim(ax, [-yMax, yMax]);
        xlabel(ax, 'Time (ms)');
        if e == 1; ylabel(ax, zLabel); else; set(ax, 'YTickLabel', []); end
        box(ax, 'off');
    end

    % Shared time axis across every panel, top and bottom.
    linkaxes([rasterAxes, psthAxes], 'x');

    sgtitle(sprintf('%s -- cluster %d, %d spikes%s', results.dataset_id, ...
        results.cluster_ids(n), results.spike_counts(n), local_null_note(results)), ...
        'Interpreter', 'none', 'FontSize', style.title_font_size);
end

%% LOCAL_PARSE Name/value options: 'neuron', 'cluster_id', 'min_spikes_for_rank'.
function opts = local_parse(varargin)
    opts = struct('neuron', [], 'cluster_id', [], 'min_spikes_for_rank', 200);
    opts = csp_parse_options(opts, 'csp_fig_neuron_raster', varargin);
end

%% LOCAL_PICK Explicit neuron/cluster_id if given, else the top peak-|z| eligible neuron.
function n = local_pick(results, opts, z)
    if ~isempty(opts.cluster_id)
        n = find(results.cluster_ids == opts.cluster_id, 1);
        if isempty(n)
            error('csp_fig_neuron_raster:unknownCluster', ...
                'Cluster %d is not in %s.', opts.cluster_id, results.dataset_id);
        end
        return
    end
    if ~isempty(opts.neuron)
        n = opts.neuron;
        return
    end
    % Peak |z| alone selects the sparsest neuron, whose baseline SD is tiny; pick
    % among cells with enough spikes for the statistic to be stable.
    peak = max(max(abs(z), [], 3, 'omitnan'), [], 2);
    eligible = find(results.spike_counts >= opts.min_spikes_for_rank);
    if isempty(eligible); eligible = (1:numel(peak))'; end
    [~, k] = max(peak(eligible));
    n = eligible(k);
end

%% LOCAL_NULL_NOTE Explain the shuffle-threshold line, or its absence.
function s = local_null_note(results)
    if results.null.computed
        s = sprintf(', dashed = %d-shuffle threshold%s', results.null.n_shuffle, ...
            local_width_note(results));
    else
        s = ', no null computed';
    end
end

%% LOCAL_WIDTH_NOTE ' (peak >= N ms wide)' when the threshold is the joint amplitude+width one, else ''.
function s = local_width_note(results)
    s = '';
    if isfield(results, 'null_width_gate_bins') && results.null_width_gate_bins > 0 && ...
            isfield(results.null, 'threshold_z_amplitude')
        binMs = median(diff(results.time_ms));
        s = sprintf(' (peak >= %g ms wide)', results.null_width_gate_bins * binMs);
    end
end
