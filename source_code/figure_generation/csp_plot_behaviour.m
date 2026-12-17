%% CSP_PLOT_BEHAVIOUR Plot behaviour traces returned by csp_behaviour.
%
%   csp_plot_behaviour(beh)
%   csp_plot_behaviour(beh, 'max_channels', 12)
%   figHandle = csp_plot_behaviour(beh, 'xlim', [0 20])
%
% Event channels (the step onsets) are drawn as tick rasters rather than as
% traces, because they are sparse binary counts and a line plot of them is
% unreadable.
%
% Author: Charlotte Bichara

function figHandle = csp_plot_behaviour(beh, varargin)
    opts = local_parse(varargin{:});

    nChannels = size(beh.targets, 2);
    show = min(nChannels, opts.max_channels);
    if show < nChannels
        warning('csp_plot_behaviour:truncated', ...
            'Showing %d of %d channels; raise ''max_channels'' to see more.', show, nChannels);
    end

    t = beh.time(:);
    colors = csp_colors(show);
    isEvent = strcmp(beh.metrics, 'event');

    figHandle = csp_new_figure(csp_figure_style(), sprintf('Behaviour: %s', beh.dataset_id), 'double', 0.6);
    tiledlayout(show, 1, 'Padding', 'compact', 'TileSpacing', 'none');
    axesHandles = gobjects(1, show);

    %% one row per channel: tick raster for events, a line trace otherwise
    for ci = 1:show
        ax = nexttile;
        axesHandles(ci) = ax;
        hold(ax, 'on');
        y = beh.targets(:, ci);

        if isEvent(ci)
            local_shade_gaps(ax, beh, [-0.2, 1.2]);
            onsets = t(y > 0);
            for k = 1:numel(onsets)
                plot(ax, [onsets(k), onsets(k)], [0, 1], 'Color', colors(ci, :), 'LineWidth', 1);
            end
            ylim(ax, [-0.2, 1.2]);
            set(ax, 'YTick', []);
        else
            yRange = [min(y, [], 'omitnan'), max(y, [], 'omitnan')];
            if ~all(isfinite(yRange)) || yRange(1) == yRange(2)
                yRange = [0, 1];
            end
            local_shade_gaps(ax, beh, yRange);
            plot(ax, t, y, 'Color', colors(ci, :), 'LineWidth', 0.9);
        end

        ylabel(ax, local_wrap(beh.target_labels{ci}), 'Rotation', 0, ...
            'HorizontalAlignment', 'right', 'VerticalAlignment', 'middle', ...
            'Interpreter', 'none', 'FontSize', 7);
        box(ax, 'off');
        if ~isempty(opts.xlim)
            xlim(ax, opts.xlim);
        else
            xlim(ax, [t(1), t(end)]);
        end
        if ci < show
            set(ax, 'XTickLabel', []);
        else
            xlabel(ax, 'Time (s)');
        end
    end

    % Shared time axis: zooming or panning one channel moves them all, so
    % features stay aligned across channels while exploring.
    linkaxes(axesHandles, 'x');

    sgtitle(sprintf('%s  (%d channel%s)', beh.dataset_id, nChannels, ...
        local_plural(nChannels)), 'Interpreter', 'none', 'FontSize', 10);
end

%% LOCAL_PARSE Name/value options: 'max_channels', 'xlim'.
function opts = local_parse(varargin)
    opts = struct('max_channels', 20, 'xlim', []);
    opts = csp_parse_options(opts, 'csp_plot_behaviour', varargin);
end

%% LOCAL_SHADE_GAPS Shade neural-only context, when the segment fields are present.
function local_shade_gaps(ax, beh, yRange)
    if isfield(beh, 'segment_id') && isfield(beh, 'ephys_segment_id')
        csp_shade_behaviour_gaps(ax, beh.time(:), beh.segment_id, ...
            beh.ephys_segment_id, beh.bin_size, yRange);
    end
end

%% LOCAL_WRAP Truncate a long channel label to its tail, for the row's y-axis label.
function s = local_wrap(s)
    if numel(s) > 22
        s = ['...', s(end-18:end)];
    end
end

%% LOCAL_PLURAL '' for 1, 's' otherwise.
function s = local_plural(n)
    if n == 1; s = ''; else; s = 's'; end
end
