%% CSP_PLOT_RASTER Spike raster for one dataset, optionally over the rate traces.
%
%   csp_plot_raster('m0023_s01_runway')
%   csp_plot_raster('m0023_s01_runway', 'max_neurons', 30)
%   csp_plot_raster('m0023_s01_runway', 'show_rate', true)
%   csp_plot_raster('m0023_s01_runway', 'events', true)    % mark step onsets
%
% Neurons are ordered by spike count, so the most active are at the top and a
% quiet recording is obvious at a glance.
%
% OPTIONS
%   'max_neurons'  default 40
%   'show_rate'    add a second panel with causally smoothed rates
%   'events'       overlay step-event onsets as vertical lines
%   'xlim'         [start end] seconds
%
% Author: Charlotte Bichara

function figHandle = csp_plot_raster(datasetRef, varargin)
    opts = local_parse(varargin{:});
    ds = csp_load_dataset(datasetRef);

    [~, order] = sort(ds.spike_counts, 'descend');
    show = min(numel(order), opts.max_neurons);
    order = order(1:show);

    figHandle = csp_new_figure(csp_figure_style(), sprintf('Raster: %s', ds.dataset_id), 'double', 0.55);
    if opts.show_rate
        tiledlayout(2, 1, 'Padding', 'compact', 'TileSpacing', 'compact');
        axRaster = nexttile;
    else
        axRaster = axes(figHandle);
    end

    %% top (or only) panel: the spike raster, ordered by spike count
    hold(axRaster, 'on');
    csp_shade_behaviour_gaps(axRaster, ds.time, ds.segment_id, ...
        ds.ephys_segment_id, ds.bin_size, [0.5, show + 0.5]);
    if opts.events
        local_overlay_events(axRaster, ds, [0.5, show + 0.5]);
    end
    for row = 1:show
        st = ds.spiketimes{order(row)};
        if isempty(st); continue; end
        plot(axRaster, st, row * ones(size(st)), 'k.', 'MarkerSize', 3);
    end
    ylabel(axRaster, 'Neuron (by spike count)');
    ylim(axRaster, [0.5, show + 0.5]);
    xlim(axRaster, local_xlim(opts, ds));
    box(axRaster, 'off');
    supportCounts = cellfun(@numel, ds.spiketimes(order));
    title(axRaster, sprintf('%s -- %d of %d clusters, %d spikes in displayed support', ...
        ds.dataset_id, show, numel(ds.cluster_ids), sum(supportCounts)), ...
        'Interpreter', 'none');

    %% optional bottom panel: causally smoothed, vertically offset rate traces
    if opts.show_rate
        kernel = csp_causal_kernel(opts.tau_rise, opts.tau_decay, opts.kernel_length, 'sum');
        rawRates = csp_spike_rate_matrix(ds.spiketimes(order), numel(ds.time), ds.sr, 1);
        rates = csp_segment_filter(rawRates, kernel, ds.ephys_segment_id);

        axRate = nexttile;
        hold(axRate, 'on');
        offsetStep = max(max(rates, [], 'all', 'omitnan'), eps);
        rateTop = max(offsetStep * show, offsetStep);
        csp_shade_behaviour_gaps(axRate, ds.time, ds.segment_id, ...
            ds.ephys_segment_id, ds.bin_size, [0, rateTop]);
        colors = csp_colors(min(show, 8));
        for row = 1:show
            plot(axRate, ds.time, rates(:, row) + (row - 1) * offsetStep, ...
                'Color', colors(mod(row - 1, size(colors, 1)) + 1, :), 'LineWidth', 0.7);
        end
        ylabel(axRate, 'Rate (offset)');
        xlabel(axRate, 'Time (s)');
        xlim(axRate, local_xlim(opts, ds));
        set(axRate, 'YTick', []);
        box(axRate, 'off');

        % Shared time axis: a spike in the raster stays above its own rate bump
        % while zooming.
        linkaxes([axRaster, axRate], 'x');
    else
        xlabel(axRaster, 'Time (s)');
    end
end

%% LOCAL_PARSE Name/value options: 'max_neurons', 'show_rate', 'events', 'xlim', kernel params.
function opts = local_parse(varargin)
    opts = struct('max_neurons', 40, 'show_rate', false, 'events', false, ...
        'xlim', [], 'tau_rise', 1, 'tau_decay', 5, 'kernel_length', 25);
    opts = csp_parse_options(opts, 'csp_plot_raster', varargin);
end

%% LOCAL_XLIM The requested x-limits, or the full recording if none were given.
function lims = local_xlim(opts, ds)
    if isempty(opts.xlim)
        lims = [ds.time(1), ds.time(end)];
    else
        lims = opts.xlim;
    end
end

%% LOCAL_OVERLAY_EVENTS Faint vertical lines at every step-event onset.
function local_overlay_events(ax, ds, yRange)
    colors = csp_colors(numel(ds.event_names));
    for ei = 1:numel(ds.event_names)
        onsets = ds.time(ds.event_matrix(:, ei) > 0);
        for k = 1:numel(onsets)
            plot(ax, [onsets(k), onsets(k)], yRange, 'Color', [colors(ei, :), 0.25], ...
                'LineWidth', 0.5, 'HandleVisibility', 'off');
        end
    end
end
