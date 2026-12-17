%% CSP_BEHAVIOUR Load behaviour signals for one dataset, selected by name.
%
%   csp_behaviour('m0023_s01_runway')                        % list valid names
%   beh = csp_behaviour('m0023_s01_runway', 'left_ankle_x_norm')
%   beh = csp_behaviour('m0023_s01_runway', 'left_ankle_*_norm')       % 3-D speed
%   beh = csp_behaviour('m0023_s01_runway', 'left_ankle_*_norm[angle]')
%   beh = csp_behaviour('m0023_s01_runway', '**[angle]')               % all joint angles
%   beh = csp_behaviour('m0023_s01_runway', {'left_foot_x','right_foot_x'})
%   beh = csp_behaviour('m0023_s01_runway', '**')                      % everything
%   beh = csp_behaviour('m0023_s01_runway', spec, 'render', true)      % and plot it
%
% Called with one argument it prints the catalog of valid names for that
% dataset and returns them.
%
% The spec grammar is documented in csp_resolve_behaviour_spec.
%
% OUTPUT
%   .dataset_id .recording_id .condition .mouse_id .session_id
%   .spec .targets (T x C) .target_labels .target_source_names .metrics
%   .time .sr .bin_size .validTimeSegments
%
% Author: Charlotte Bichara

function beh = csp_behaviour(datasetRef, spec, varargin)
    if nargin < 2
        spec = '';
    end
    opts = local_parse(varargin{:});

    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);

    %% no spec -> print and return the catalog of valid names instead of loading
    if isempty(spec)
        beh = local_print_catalog(ds);
        return
    end

    %% resolve the spec against this dataset's signals and events
    [targets, labels, info] = csp_resolve_behaviour_spec( ...
        ds.signal_names, ds.signal_matrix, ds.event_names, ds.event_matrix, spec, ds.sr);

    %% assemble the output struct
    beh = struct();
    beh.dataset_id          = ds.dataset_id;
    beh.recording_id        = ds.recording_id;
    beh.condition           = ds.condition;
    beh.mouse_id            = ds.mouse_id;
    beh.session_id          = ds.session_id;
    beh.spec                = spec;
    beh.targets             = targets;
    beh.target_labels       = labels;
    beh.target_source_names = info.source_names;
    beh.metrics             = info.metrics;
    beh.time                = ds.time;
    beh.sr                  = ds.sr;
    beh.bin_size            = ds.bin_size;
    beh.validTimeSegments   = ds.validTimeSegments;
    beh.segment_id          = ds.segment_id;
    beh.ephys_segment_id    = ds.ephys_segment_id;

    if opts.render
        csp_plot_behaviour(beh);
    end
end

%% LOCAL_PARSE Name/value options: 'render', 'dataset_params'.
function opts = local_parse(varargin)
    opts = struct('render', false, 'dataset_params', []);
    opts = csp_parse_options(opts, 'csp_behaviour', varargin);
    if isempty(opts.dataset_params)
        opts.dataset_params = csp_params_dataset();
    end
end

%% LOCAL_PRINT_CATALOG Print every valid signal/event name for this dataset.
function names = local_print_catalog(ds)
    fprintf('\n%s -- %d continuous behaviours:\n', ds.dataset_id, numel(ds.signal_names));
    fprintf('  %s\n', strjoin(ds.signal_names, ', '));
    fprintf('%d event behaviours:\n  %s\n', numel(ds.event_names), strjoin(ds.event_names, ', '));
    fprintf(['Metrics: [position] [velocity] [acceleration] [speed] [angle].\n' ...
             'Wildcards: marker_* pools x/y/z (default [speed]); ** takes everything.\n' ...
             '[angle] applies to left/right ankle, knee and hip; **[angle] returns all of them.\n']);
    names = [ds.signal_names, ds.event_names];
end
