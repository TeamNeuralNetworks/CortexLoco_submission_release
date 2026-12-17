%% CSP_PLOT_STICK_DIAGRAM Hindlimb skeleton poses sampled through the gait cycle.
%
%   csp_plot_stick_diagram('m0023_s01_runway', 'crossing', 1, 'legs', 'right')
%   csp_plot_stick_diagram('m0023_s01_runway')              % first few crossings
%   csp_plot_stick_diagram('m0023_s01_runway', 'trial', 3)
%   csp_plot_stick_diagram('m0023_s01_runway', 'dt', 0.08, 'view', 'xy')
%
% Draws the marker chain hip -> knee -> ankle -> foot for each requested leg,
% plus the back1-back2 body line, once every `dt` seconds. Poses run light to
% dark through time so the direction of travel is readable without a legend.
%
% ONE PANEL PER CROSSING
% A crossing is one continuous traverse: one entry of the Dataset's segment_map.
% A trial can contain several, because the mocap is split at long NaN gaps.
% Panels are per crossing rather than per trial because poses from two crossings
% share an x range and would be drawn on top of each other, producing a tangle
% that looks like a tracking failure.
%
% The clearest single figure is one crossing, one leg, sagittal:
%
%   csp_plot_stick_diagram(D, 'crossing', 1, 'legs', 'right', 'view', 'xz')
%
% OPTIONS
%   'crossing'       which crossing(s) to draw, indexing the selected set
%   'trial'          restrict to crossings belonging to this trial
%   'legs'           'both' (default) | 'left' | 'right'
%   'dt'             seconds between drawn poses (default 0.05)
%   'view'           'xz' (default, sagittal) | 'xy' | 'yz'
%   'max_crossings'  cap on panels when none is named (default 4)
%
% Author: Charlotte Bichara

function figHandle = csp_plot_stick_diagram(datasetRef, varargin)
    opts = local_parse(varargin{:});
    ds = csp_load_dataset(datasetRef);

    legs = local_legs(opts.legs);
    markers = local_collect_markers(ds, legs);
    crossings = local_crossings(ds, opts);
    nPanels = numel(crossings);

    figHandle = csp_new_figure(csp_figure_style(), sprintf('Stick: %s', ds.dataset_id), 'double', 0.32 * max(1, nPanels));
    tiledlayout(nPanels, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

    [hAxis, vAxis, hLabel, vLabel] = local_view_axes(opts.view);

    %% one panel per crossing: successive poses, light to dark through time
    for ci = 1:nPanels
        ax = nexttile;
        hold(ax, 'on');

        idx = local_sample_indices(ds, crossings(ci).segment_index, opts.dt);
        shades = local_shades(numel(idx));

        for k = 1:numel(idx)
            for li = 1:numel(legs)
                local_draw_chain(ax, markers, legs{li}, idx(k), shades(k, :), hAxis, vAxis);
            end
            local_draw_body(ax, markers, idx(k), shades(k, :), hAxis, vAxis);
        end

        axis(ax, 'equal');
        box(ax, 'off');
        ylabel(ax, vLabel);
        title(ax, sprintf('trial %d, crossing %d  (%.2f s, %d poses)', ...
            crossings(ci).trial, crossings(ci).index_in_trial, ...
            crossings(ci).duration, numel(idx)), 'FontWeight', 'normal');
        if ci == nPanels
            xlabel(ax, hLabel);
        end
    end

    sgtitle(sprintf('%s -- %s view, %s leg(s), %.0f ms between poses', ...
        ds.dataset_id, opts.view, opts.legs, opts.dt * 1000), ...
        'Interpreter', 'none', 'FontSize', 10);
end

%% LOCAL_PARSE Name/value options: 'crossing', 'trial', 'legs', 'dt', 'view', 'max_crossings'.
function opts = local_parse(varargin)
    opts = struct('crossing', [], 'trial', [], 'legs', 'both', 'dt', 0.05, ...
        'view', 'xz', 'max_crossings', 4);
    opts = csp_parse_options(opts, 'csp_plot_stick_diagram', varargin);
    opts.legs = lower(char(opts.legs));
    opts.view = lower(char(opts.view));
    if ~ismember(opts.legs, {'both', 'left', 'right'})
        error('csp_plot_stick_diagram:badLegs', '''legs'' must be both, left or right.');
    end
    if ~ismember(opts.view, {'xz', 'xy', 'yz'})
        error('csp_plot_stick_diagram:badView', '''view'' must be xz, xy or yz.');
    end
end

%% LOCAL_LEGS Expand the 'legs' option to the list of leg name(s) to draw.
function legs = local_legs(spec)
    switch spec
        case 'both';  legs = {'left', 'right'};
        case 'left';  legs = {'left'};
        case 'right'; legs = {'right'};
    end
end

%% LOCAL_CROSSINGS Resolve the requested crossings to segment_map entries.
function crossings = local_crossings(ds, opts)
    segTrials = [ds.segment_map.trial];

    keep = 1:numel(ds.segment_map);
    if ~isempty(opts.trial)
        keep = find(ismember(segTrials, opts.trial));
        if isempty(keep)
            error('csp_plot_stick_diagram:unknownTrial', ...
                'Trial(s) %s contribute no crossings (trials used: %s).', ...
                mat2str(opts.trial), mat2str(ds.trials_used));
        end
    end

    crossings = struct('segment_index', {}, 'trial', {}, 'index_in_trial', {}, ...
        'duration', {});
    for i = 1:numel(keep)
        s = keep(i);
        trial = segTrials(s);
        sameTrial = find(segTrials == trial);
        crossings(end+1) = struct( ...
            'segment_index', s, ...
            'trial', trial, ...
            'index_in_trial', find(sameTrial == s), ...
            'duration', ds.segment_map(s).duration); %#ok<AGROW>
    end

    if ~isempty(opts.crossing)
        sel = opts.crossing(:)';
        outOfRange = sel(sel < 1 | sel > numel(crossings));
        if ~isempty(outOfRange)
            error('csp_plot_stick_diagram:unknownCrossing', ...
                'Crossing %s requested but only %d available in this selection.', ...
                mat2str(outOfRange), numel(crossings));
        end
        crossings = crossings(sel);
        return
    end

    if numel(crossings) > opts.max_crossings
        crossings = crossings(1:opts.max_crossings);
    end
end

%% LOCAL_SAMPLE_INDICES Time-base rows of ONE crossing, every dt seconds.
function idx = local_sample_indices(ds, segmentIndex, dt)
    segment = ds.segment_map(segmentIndex);
    inSegment = (segment.row_start:segment.row_stop)';
    if isempty(inSegment)
        error('csp_plot_stick_diagram:emptyCrossing', ...
            'Crossing %d covers no samples on the analysis time base.', segmentIndex);
    end

    step = max(1, round(dt * ds.sr));
    idx = unique([inSegment(1):step:inSegment(end), inSegment(end)]);
end

%% LOCAL_COLLECT_MARKERS Pull the raw x/y/z triplet for every marker we draw.
function markers = local_collect_markers(ds, legs)
    markers = struct();
    markers.back1 = local_triplet(ds, 'back1');
    if local_has(ds, 'back2')
        markers.back2 = local_triplet(ds, 'back2');
    else
        % Some recordings carry only one back marker; the body line collapses to a
        % point rather than failing.
        markers.back2 = markers.back1;
    end
    for li = 1:numel(legs)
        for joint = {'hip', 'knee', 'ankle', 'foot'}
            name = sprintf('%s_%s', legs{li}, joint{1});
            markers.(name) = local_triplet(ds, name);
        end
    end
end

%% LOCAL_HAS True if a marker's full x/y/z triplet is present in the dataset.
function tf = local_has(ds, marker)
    tf = all(ismember(strcat(marker, {'_x', '_y', '_z'}), ds.signal_names));
end

%% LOCAL_TRIPLET A marker's x/y/z columns, erroring if any channel is missing.
function xyz = local_triplet(ds, marker)
    axesNames = {'x', 'y', 'z'};
    xyz = nan(numel(ds.time), 3);
    for a = 1:3
        label = sprintf('%s_%s', marker, axesNames{a});
        idx = find(strcmp(ds.signal_names, label), 1);
        if isempty(idx)
            error('csp_plot_stick_diagram:missingMarker', ...
                'Marker channel ''%s'' is not present in this dataset.', label);
        end
        xyz(:, a) = ds.signal_matrix(:, idx);
    end
end

%% LOCAL_SHADES Light to dark, so time direction is readable without a legend.
function shades = local_shades(n)
    if n <= 1
        shades = [0.2, 0.2, 0.2];
        return
    end
    g = linspace(0.78, 0.05, n)';
    shades = [g, g, g];
end

%% LOCAL_VIEW_AXES Column indices and axis labels for the requested 2-D projection.
function [hAxis, vAxis, hLabel, vLabel] = local_view_axes(viewMode)
    switch viewMode
        case 'xz'; hAxis = 1; vAxis = 3; hLabel = 'x (mm)'; vLabel = 'z (mm)';
        case 'xy'; hAxis = 1; vAxis = 2; hLabel = 'x (mm)'; vLabel = 'y (mm)';
        case 'yz'; hAxis = 2; vAxis = 3; hLabel = 'y (mm)'; vLabel = 'z (mm)';
    end
end

%% LOCAL_DRAW_CHAIN Draw one leg's hip->knee->ankle->foot chain at one pose.
function local_draw_chain(ax, markers, leg, idx, color, hAxis, vAxis)
    chain = {'hip', 'knee', 'ankle', 'foot'};
    pts = nan(numel(chain), 3);
    for j = 1:numel(chain)
        pts(j, :) = markers.(sprintf('%s_%s', leg, chain{j}))(idx, :);
    end
    if any(~isfinite(pts(:)))
        return
    end
    plot(ax, pts(:, hAxis), pts(:, vAxis), '-', 'Color', color, 'LineWidth', 1.1);
    plot(ax, pts(:, hAxis), pts(:, vAxis), '.', 'Color', color, 'MarkerSize', 7);
end

%% LOCAL_DRAW_BODY Draw the back1-back2 body line at one pose.
function local_draw_body(ax, markers, idx, color, hAxis, vAxis)
    pts = [markers.back1(idx, :); markers.back2(idx, :)];
    if any(~isfinite(pts(:)))
        return
    end
    plot(ax, pts(:, hAxis), pts(:, vAxis), '-', 'Color', color, 'LineWidth', 1.6);
end
