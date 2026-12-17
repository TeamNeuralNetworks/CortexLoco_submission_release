%% CSP_PLOT_STEPS Detected step events over the normalized foot traces.
%
%   csp_plot_steps('m0023_s01_runway')
%   csp_plot_steps('m0023_s01_runway', 'xlim', [0 15])
%
% The quickest sanity check on step detection: swing and stance onsets are drawn
% on top of the forward foot position they were derived from, so missed or
% spurious steps are visible directly.
%
% Author: Charlotte Bichara

function figHandle = csp_plot_steps(datasetRef, varargin)
    opts = local_parse(varargin{:});
    ds = csp_load_dataset(datasetRef);

    feet = {'right_foot_x_norm', 'left_foot_x_norm'};
    sideLabel = {'Right', 'Left'};
    % event_matrix columns are {R swing, R stance, L swing, L stance}
    eventsPerSide = {[1, 2], [3, 4]};

    figHandle = csp_new_figure(csp_figure_style(), sprintf('Steps: %s', ds.dataset_id), 'double', 0.5);
    tiledlayout(2, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

    %% one panel per side: foot trace with its swing/stance onsets marked
    colors = csp_colors(4);
    axesHandles = gobjects(1, 2);
    for side = 1:2
        ax = nexttile;
        axesHandles(side) = ax;
        hold(ax, 'on');

        trace = local_pick_trace(ds, feet{side});
        yRange = [min(trace, [], 'omitnan'), max(trace, [], 'omitnan')];
        if ~all(isfinite(yRange)) || yRange(1) == yRange(2)
            yRange = [0, 1];
        end
        csp_shade_behaviour_gaps(ax, ds.time, ds.segment_id, ...
            ds.ephys_segment_id, ds.bin_size, yRange);
        plot(ax, ds.time, trace, 'Color', [0.35, 0.35, 0.35], 'LineWidth', 0.9);
        handles = gobjects(1, 2);
        for k = 1:2
            ei = eventsPerSide{side}(k);
            onsets = ds.time(ds.event_matrix(:, ei) > 0);
            for j = 1:numel(onsets)
                h = plot(ax, [onsets(j), onsets(j)], yRange, ...
                    'Color', colors(ei, :), 'LineWidth', 1);
                if j == 1; handles(k) = h; end
            end
        end

        valid = isgraphics(handles);
        if any(valid)
            legend(ax, handles(valid), ds.event_names(eventsPerSide{side}(valid)), ...
                'Location', 'eastoutside', 'Box', 'off', 'Interpreter', 'none');
        end

        ylabel(ax, sprintf('%s foot x', sideLabel{side}));
        xlim(ax, local_xlim(opts, ds));
        box(ax, 'off');
        if side == 2
            xlabel(ax, 'Time (s)');
        end
    end

    % Shared time axis: left and right onsets must stay comparable while zooming,
    % since the point of this figure is their interleaving.
    linkaxes(axesHandles, 'x');

    nEvents = nnz(ds.event_matrix > 0);
    sgtitle(sprintf('%s -- %d step events over %d trials', ...
        ds.dataset_id, nEvents, numel(ds.trials_used)), 'Interpreter', 'none', 'FontSize', 10);
end

%% LOCAL_PARSE Name/value options: 'xlim'.
function opts = local_parse(varargin)
    opts = struct('xlim', []);
    opts = csp_parse_options(opts, 'csp_plot_steps', varargin);
end

%% LOCAL_PICK_TRACE The requested normalized foot signal, erroring if it's absent.
function trace = local_pick_trace(ds, preferred)
    idx = find(strcmp(ds.signal_names, preferred), 1);
    if isempty(idx)
        error('csp_plot_steps:missingSignal', ...
            ['Required signal ''%s'' is not present in %s. ' ...
             'csp_plot_steps no longer falls back to raw traces.'], ...
            preferred, ds.dataset_id);
    end
    trace = ds.signal_matrix(:, idx);
end

%% LOCAL_XLIM The requested x-limits, or the full recording if none were given.
function lims = local_xlim(opts, ds)
    if isempty(opts.xlim)
        lims = [ds.time(1), ds.time(end)];
    else
        lims = opts.xlim;
    end
end
