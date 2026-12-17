%% CSP_PLOT_BOUNDARY_DIAGNOSTIC Show exactly what boundary handling retains.
%
%   csp_plot_boundary_diagnostic('m0023_s01_runway')
%   csp_plot_boundary_diagnostic('m0023_s01_runway', 'trials', [1 2 5])
%   csp_plot_boundary_diagnostic('m0023_s01_runway', 'segments', 4:6)
%   [fig, diagnostic] = csp_plot_boundary_diagnostic(...)
%
% The linked panels show a behaviour trace over the source segments, the rows
% shared by every PLS model after causal-filter and lag support, and the valid
% PSTH event centres with retained/rejected observed events.
%
% Alternating translucent colours identify selected behaviour segments. Grey
% identifies neural-only context: those rows support spike filtering/alignment
% but are never treated as observed behaviour. TRIALS and SEGMENTS may select a
% subset and are combined by intersection when both are supplied.
%
% DIAGNOSTIC contains the masks and segment/event accounting used to draw the
% figure. The function is read-only and does not save an artifact or result.
%
% OPTIONS
%   'trials'       source trial numbers; default all
%   'segments'     Dataset segment ids; default all
%   'signal'       continuous signal name; default 'right_foot_x_norm'
%   'pls_params'   parameters defining filter and lag support
%   'psth_params'  parameters defining the event window
%   'max_neurons'  raster rows, ordered by behaviour spike count (default 25)
%   'style'        csp_figure_style struct
%   'visible'      true (default) or false, useful for automated checks
%
% Author: Charlotte Bichara

function [figHandle, diagnostic] = csp_plot_boundary_diagnostic(datasetRef, varargin)
    opts = local_parse(varargin{:});
    ds = csp_load_dataset(datasetRef);
    local_require_boundary_schema(ds);

    %% resolve the requested segments/trials, and the neural support they need
    selectedSegments = local_select_segments(ds, opts);
    selectedRows = ismember(ds.segment_id, selectedSegments);
    selectedSupport = ismember(ds.ephys_segment_id, selectedSegments);
    if ~any(selectedRows)
        error('csp_plot_boundary_diagnostic:emptySelection', ...
            'The requested trials/segments select no Dataset rows.');
    end

    [plsKeep, psthSafe, preSamples, postSamples] = local_analysis_masks(ds, opts);
    plsKeep = plsKeep & selectedRows;
    psthSafe = psthSafe & selectedRows;

    [segmentTable, eventTable] = local_accounting( ...
        ds, selectedSegments, selectedRows, plsKeep, psthSafe);
    diagnostic = struct( ...
        'dataset_id', ds.dataset_id, ...
        'selected_segments', selectedSegments(:)', ...
        'selected_trials', unique(ds.trial_id(selectedRows))', ...
        'selected_rows', selectedRows, ...
        'selected_ephys_support', selectedSupport, ...
        'pls_keep', plsKeep, ...
        'psth_safe_centres', psthSafe, ...
        'psth_pre_samples', preSamples, ...
        'psth_post_samples', postSamples, ...
        'segments', segmentTable, ...
        'events', eventTable);

    %% draw the three linked panels
    style = opts.style;
    figHandle = csp_new_figure(style, ...
        sprintf('Boundary diagnostic: %s', ds.dataset_id), 'double', 0.70);
    set(figHandle, 'Visible', local_on_off(opts.visible));
    layout = tiledlayout(figHandle, 3, 1, ...
        'Padding', 'compact', 'TileSpacing', 'compact');

    [trace, signalName] = local_signal(ds, opts.signal);
    viewRows = local_view_rows(selectedSupport);
    xLimits = [ds.time(viewRows(1)), ds.time(viewRows(end)) + ds.bin_size];

    axTrace = nexttile(layout);
    local_plot_trace(axTrace, ds, trace, signalName, selectedSegments, ...
        selectedRows, plsKeep, viewRows, style);

    axPls = nexttile(layout);
    local_plot_pls_support( ...
        axPls, ds, selectedRows, selectedSupport, plsKeep, viewRows, opts.max_neurons);

    axPsth = nexttile(layout);
    local_plot_psth_support(axPsth, ds, selectedRows, psthSafe, viewRows, style);

    linkaxes([axTrace, axPls, axPsth], 'x');
    xlim(axTrace, xLimits);
    xlabel(axPsth, 'Concatenated analysis time (s)');

    totalEvents = sum(eventTable.total);
    excludedEvents = sum(eventTable.excluded_edge);
    titleText = sprintf([ ...
        '%s | segments %s | PLS: %d/%d rows retained | ' ...
        'PSTH: %d/%d events retained'], ...
        ds.dataset_id, local_id_text(selectedSegments), nnz(plsKeep), ...
        nnz(selectedRows), totalEvents - excludedEvents, totalEvents);
    sgtitle(layout, titleText, 'Interpreter', 'none', ...
        'FontSize', style.title_font_size);

    fprintf(['csp_plot_boundary_diagnostic: %s, %d segment(s), ' ...
        'PLS retained %d/%d behaviour rows; %d neural-context rows shown; ' ...
        'PSTH retained %d/%d events.\n'], ...
        ds.dataset_id, numel(selectedSegments), nnz(plsKeep), nnz(selectedRows), ...
        nnz(selectedSupport & ~selectedRows), ...
        totalEvents - excludedEvents, totalEvents);
end

%% LOCAL_PARSE Name/value options: trial/segment selection, signal, params, display.
function opts = local_parse(varargin)
    opts = struct( ...
        'trials', [], ...
        'segments', [], ...
        'signal', 'right_foot_x_norm', ...
        'pls_params', csp_params_pls(), ...
        'psth_params', csp_params_psth(), ...
        'max_neurons', 25, ...
        'style', csp_figure_style(), ...
        'visible', true);

    opts = csp_parse_options(opts, 'csp_plot_boundary_diagnostic', varargin);

    if ~(islogical(opts.visible) && isscalar(opts.visible))
        error('csp_plot_boundary_diagnostic:badVisible', ...
            '''visible'' must be a scalar logical.');
    end
    if ~(isscalar(opts.max_neurons) && opts.max_neurons >= 1 && ...
            opts.max_neurons == floor(opts.max_neurons))
        error('csp_plot_boundary_diagnostic:badMaxNeurons', ...
            '''max_neurons'' must be a positive integer.');
    end
end

%% LOCAL_REQUIRE_BOUNDARY_SCHEMA Error with an upgrade path if the Dataset predates schema 3.
function local_require_boundary_schema(ds)
    required = {'segment_id', 'ephys_segment_id', 'trial_id', 'segment_map'};
    missing = required(~isfield(ds, required));
    if ~isempty(missing)
        error('csp_plot_boundary_diagnostic:oldDataset', ...
            'Dataset lacks neural-support fields: %s. Rebuild it with schema csp.dataset/3.', ...
            strjoin(missing, ', '));
    end
end

%% LOCAL_SELECT_SEGMENTS Resolve the trials/segments options to a list of segment ids.
function selected = local_select_segments(ds, opts)
    available = unique(ds.segment_id(ds.segment_id > 0), 'stable')';
    selected = available;

    if ~isempty(opts.trials)
        requestedTrials = unique(opts.trials(:)');
        segmentTrials = [ds.segment_map.trial];
        selected = intersect(selected, find(ismember(segmentTrials, requestedTrials)), 'stable');
    end
    if ~isempty(opts.segments)
        requestedSegments = unique(opts.segments(:)');
        unknown = setdiff(requestedSegments, available);
        if ~isempty(unknown)
            error('csp_plot_boundary_diagnostic:unknownSegment', ...
                'Unknown segment id(s): %s.', local_id_text(unknown));
        end
        selected = intersect(selected, requestedSegments, 'stable');
    end
end

%% LOCAL_ANALYSIS_MASKS The PLS predictor-support mask and the PSTH safe-centre mask.
function [plsKeep, psthSafe, preSamples, postSamples] = local_analysis_masks(ds, opts)
    p = opts.pls_params;
    stepSamples = max(1, round(p.lag_step_ms * ds.sr / 1000));
    lags = round(p.lag_range_ms(1) * ds.sr / 1000):stepSamples: ...
        round(p.lag_range_ms(2) * ds.sr / 1000);
    plsKeep = csp_predictor_support_mask( ...
        ds.segment_id, ds.ephys_segment_id, lags, p.kernel_length);

    windowSeconds = opts.psth_params.window_ms / 1000;
    preSamples = ceil(abs(min(0, windowSeconds(1))) * ds.sr);
    postSamples = ceil(max(0, windowSeconds(2)) * ds.sr);
    rows = (1:numel(ds.time))';
    psthSafe = csp_event_window_mask( ...
        rows, ds.ephys_segment_id, preSamples, postSamples);
end

%% LOCAL_ACCOUNTING Per-segment and per-event retained/excluded counts, as tables.
function [segmentTable, eventTable] = local_accounting( ...
        ds, selectedSegments, selectedRows, plsKeep, psthSafe)
    n = numel(selectedSegments);
    segment = selectedSegments(:);
    trial = zeros(n, 1);
    start_s = zeros(n, 1);
    stop_s = zeros(n, 1);
    n_rows = zeros(n, 1);
    pls_retained = zeros(n, 1);
    psth_safe_centres = zeros(n, 1);

    for i = 1:n
        s = segment(i);
        rows = ds.segment_id == s;
        map = ds.segment_map(s);
        trial(i) = map.trial;
        start_s(i) = ds.time(find(rows, 1, 'first'));
        stop_s(i) = ds.time(find(rows, 1, 'last')) + ds.bin_size;
        n_rows(i) = nnz(rows);
        pls_retained(i) = nnz(plsKeep & rows);
        psth_safe_centres(i) = nnz(psthSafe & rows);
    end
    segmentTable = table(segment, trial, start_s, stop_s, n_rows, ...
        pls_retained, psth_safe_centres);

    nEvents = numel(ds.event_names);
    event = ds.event_names(:);
    total = zeros(nEvents, 1);
    retained = zeros(nEvents, 1);
    for e = 1:nEvents
        eventRows = ds.event_matrix(:, e) > 0 & selectedRows;
        total(e) = nnz(eventRows);
        retained(e) = nnz(eventRows & psthSafe);
    end
    excluded_edge = total - retained;
    eventTable = table(event, total, retained, excluded_edge);
end

%% LOCAL_SIGNAL The requested continuous signal's column, erroring if it's absent.
function [trace, signalName] = local_signal(ds, requested)
    if isempty(requested)
        error('csp_plot_boundary_diagnostic:missingSignal', ...
            'A signal name is required.');
    end

    signalName = char(requested);
    idx = find(strcmp(ds.signal_names, signalName), 1);
    if isempty(idx)
        error('csp_plot_boundary_diagnostic:unknownSignal', ...
            ['Signal ''%s'' is not present in %s. ' ...
             'csp_plot_boundary_diagnostic no longer substitutes another trace.'], ...
            signalName, ds.dataset_id);
    end
    trace = ds.signal_matrix(:, idx);
end

%% LOCAL_VIEW_ROWS The first-to-last row span covering every selected support row.
function viewRows = local_view_rows(selectedRows)
    first = find(selectedRows, 1, 'first');
    last = find(selectedRows, 1, 'last');
    viewRows = first:last;
end

%% LOCAL_PLOT_TRACE Panel 1: the signal trace over shaded segment/support regions.
function local_plot_trace(ax, ds, trace, signalName, selectedSegments, ...
        selectedRows, plsKeep, viewRows, style)
    hold(ax, 'on');
    yRange = local_y_range(trace(viewRows));
    segmentColors = [0.20 0.55 0.75; 0.35 0.70 0.45];

    for i = 1:numel(selectedSegments)
        rows = ds.segment_id == selectedSegments(i);
        local_patch_mask(ax, rows, ds.time, ds.bin_size, yRange, ...
            segmentColors(mod(i - 1, 2) + 1, :), 0.14);
    end

    notSelected = false(size(selectedRows));
    notSelected(viewRows) = ~selectedRows(viewRows);
    local_patch_mask(ax, notSelected, ds.time, ds.bin_size, yRange, ...
        [0.30 0.30 0.30], 0.18);
    local_patch_mask(ax, selectedRows & ~plsKeep, ds.time, ds.bin_size, yRange, ...
        [0.55 0.55 0.55], 0.30);
    csp_shade_behaviour_gaps(ax, ds.time, ds.segment_id, ...
        ds.ephys_segment_id, ds.bin_size, yRange);

    plot(ax, ds.time, trace, 'Color', [0.12 0.12 0.12], ...
        'LineWidth', style.line_width);
    local_segment_labels(ax, ds, selectedSegments, yRange);
    ylabel(ax, signalName, 'Interpreter', 'none');
    title(ax, ['Source segments: alternating colour = observed behaviour; ' ...
        'grey = neural-only context'], 'FontWeight', 'normal');
    box(ax, 'off');
    set(ax, 'XTickLabel', []);
end

%% LOCAL_PLOT_PLS_SUPPORT Panel 2: spike raster over the PLS predictor-support mask.
function local_plot_pls_support( ...
        ax, ds, selectedRows, selectedSupport, plsKeep, viewRows, maxNeurons)
    hold(ax, 'on');
    show = min(maxNeurons, numel(ds.cluster_ids));
    [~, order] = sort(ds.spike_counts, 'descend');
    order = order(1:show);
    yRange = [0.5, show + 0.5];

    local_patch_mask(ax, selectedRows, ds.time, ds.bin_size, yRange, ...
        [0.72 0.72 0.72], 0.60);
    local_patch_mask(ax, plsKeep, ds.time, ds.bin_size, yRange, ...
        [0.20 0.65 0.35], 0.28);
    local_patch_mask(ax, selectedSupport & ~selectedRows, ...
        ds.time, ds.bin_size, yRange, [0.55 0.55 0.55], 0.34);

    notSelected = false(size(selectedRows));
    notSelected(viewRows) = ~selectedSupport(viewRows);
    local_patch_mask(ax, notSelected, ds.time, ds.bin_size, yRange, ...
        [0.30 0.30 0.30], 0.30);
    csp_shade_behaviour_gaps(ax, ds.time, ds.segment_id, ...
        ds.ephys_segment_id, ds.bin_size, yRange);

    for row = 1:show
        st = ds.spiketimes{order(row)};
        bin = floor(st / ds.bin_size) + 1;
        valid = bin >= 1 & bin <= numel(selectedSupport);
        st = st(valid);
        bin = bin(valid);
        st = st(selectedSupport(bin));
        plot(ax, st, row * ones(size(st)), 'k.', 'MarkerSize', 2.5);
    end

    ylim(ax, yRange);
    set(ax, 'YTick', []);
    ylabel(ax, sprintf('Raster\n%d neurons', show));
    title(ax, ['Neural support: raster over green retained behaviour; ' ...
        'grey = ephys-only context'], 'FontWeight', 'normal');
    box(ax, 'off');
    set(ax, 'XTickLabel', []);
end

%% LOCAL_PLOT_PSTH_SUPPORT Panel 3: event onsets, marked retained vs rejected.
function local_plot_psth_support(ax, ds, selectedRows, psthSafe, viewRows, style)
    hold(ax, 'on');
    nEvents = numel(ds.event_names);
    local_patch_mask(ax, selectedRows, ds.time, ds.bin_size, ...
        [0.5, nEvents + 0.5], [0.72 0.72 0.72], 0.35);
    local_patch_mask(ax, psthSafe, ds.time, ds.bin_size, ...
        [0.5, nEvents + 0.5], [0.45 0.72 0.90], 0.25);

    notSelected = false(size(selectedRows));
    notSelected(viewRows) = ~selectedRows(viewRows);
    local_patch_mask(ax, notSelected, ds.time, ds.bin_size, ...
        [0.5, nEvents + 0.5], [0.30 0.30 0.30], 0.30);
    csp_shade_behaviour_gaps(ax, ds.time, ds.segment_id, ...
        ds.ephys_segment_id, ds.bin_size, [0.5, nEvents + 0.5]);

    colors = csp_behaviour_colors(ds.event_names, style);
    for e = 1:nEvents
        eventRows = find(ds.event_matrix(:, e) > 0 & selectedRows);
        retained = psthSafe(eventRows);
        scatter(ax, ds.time(eventRows(retained)), ...
            e * ones(nnz(retained), 1), 18, colors(e, :), 'filled', ...
            'MarkerFaceAlpha', 0.85);
        scatter(ax, ds.time(eventRows(~retained)), ...
            e * ones(nnz(~retained), 1), 24, colors(e, :), 'x', ...
            'LineWidth', 1.2);
    end

    ylim(ax, [0.5, nEvents + 0.5]);
    set(ax, 'YTick', 1:nEvents, 'YTickLabel', ds.event_names, ...
        'TickLabelInterpreter', 'none');
    ylabel(ax, 'Events');
    title(ax, ['PSTH: blue = valid event centre; filled = retained onset; ' ...
        'x = rejected edge onset'], 'FontWeight', 'normal');
    box(ax, 'off');
end

%% LOCAL_PATCH_MASK Shade every contiguous true span of a row mask.
function local_patch_mask(ax, mask, time, binSize, yRange, color, alpha)
    spans = local_spans(mask);
    for i = 1:size(spans, 1)
        x0 = time(spans(i, 1));
        x1 = time(spans(i, 2)) + binSize;
        patch(ax, [x0 x1 x1 x0], yRange([1 1 2 2]), color, ...
            'FaceAlpha', alpha, 'EdgeColor', 'none', ...
            'HandleVisibility', 'off');
    end
end

%% LOCAL_SPANS Start/stop row pairs of every contiguous true run in a mask.
function spans = local_spans(mask)
    mask = logical(mask(:));
    edges = diff([false; mask; false]);
    spans = [find(edges == 1), find(edges == -1) - 1];
end

%% LOCAL_SEGMENT_LABELS Label each shaded segment with its segment/trial id.
function local_segment_labels(ax, ds, selectedSegments, yRange)
    y = yRange(2) - 0.04 * diff(yRange);
    for s = selectedSegments(:)'
        rows = find(ds.segment_id == s);
        centre = mean(ds.time(rows([1 end])));
        label = sprintf('S%d/T%d', s, ds.segment_map(s).trial);
        text(ax, centre, y, label, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'top', 'FontSize', 7, ...
            'Color', [0.20 0.20 0.20], 'Clipping', 'on');
    end
end

%% LOCAL_Y_RANGE A padded y-range covering the finite values, or [0,1] as a fallback.
function yRange = local_y_range(values)
    yRange = [min(values, [], 'omitnan'), max(values, [], 'omitnan')];
    if ~all(isfinite(yRange)) || yRange(1) == yRange(2)
        yRange = [0 1];
    else
        padding = 0.08 * diff(yRange);
        yRange = yRange + [-padding, padding];
    end
end

%% LOCAL_ID_TEXT A compact display string for a (possibly long) list of ids.
function textValue = local_id_text(ids)
    if isempty(ids)
        textValue = 'none';
    elseif numel(ids) <= 8
        textValue = strjoin(string(ids), ',');
    else
        textValue = sprintf('%d-%d (%d total)', ids(1), ids(end), numel(ids));
    end
    textValue = char(textValue);
end

%% LOCAL_ON_OFF 'on'/'off' from a logical, for the Visible figure property.
function value = local_on_off(tf)
    if tf
        value = 'on';
    else
        value = 'off';
    end
end
