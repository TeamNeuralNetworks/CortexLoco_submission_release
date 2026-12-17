%% CSP_RUN_PHASE_EXAMPLE Step-cycle example panel of one neuron, chosen by the caller.
%
%   report = csp_run_phase_example('m0023_s03_ladder', 12)
%   report = csp_run_phase_example(datasetId, clusterId, 'save', false)
%
% Draws the warped raster, the firing rate by phase and the polar vectors of ONE
% neuron (csp_phase_example_neuron + csp_fig_phase_example). The neuron is
% always an argument: nothing here decides which neuron illustrates a figure.
%
% The steps, reference step and spike assignment are those of csp_run_phase_dtw,
% so the neuron is shown exactly as it was scored.
%
% OPTIONS
%   'params'   csp_params_phase_dtw() struct (default csp_params_phase_dtw())
%   'save'     write the figure (default true), to figures/<dataset_id>/
%   'close'    close it after saving (default true)
%   'style'    csp_figure_style() struct
%
% OUTPUT (struct): example (csp_phase_example_neuron's output), figure_path.
%
% Author: Charlotte Bichara

function report = csp_run_phase_example(datasetRef, clusterId, varargin)
    opts = csp_parse_options(struct('params', [], 'save', true, 'close', true, ...
        'style', csp_figure_style()), 'csp_run_phase_example', varargin);
    if isempty(opts.params); opts.params = csp_params_phase_dtw(); end
    params = opts.params;

    %% load the Dataset and order the steps as csp_run_phase_dtw does
    datasetParams = csp_params_dataset();
    ds = csp_load_dataset(datasetRef, 'params', datasetParams);
    legacy = ds.cleanup_v2_legacy;
    traces = legacy.step_traces;
    [~, order] = sort(legacy.step_frames{1}(:), 'ascend');
    traces = traces(order);
    stepX = {traces.x}';
    stepTime = {traces.time}';
    nSteps = numel(traces);

    %% the chosen neuron's spikes, split by step
    n = find(ds.cluster_ids == clusterId, 1);
    if isempty(n)
        error('csp_run_phase_example:noNeuron', 'Cluster %d is not in dataset %s.', ...
            clusterId, ds.dataset_id);
    end
    legacySpikes = csp_legacy_concat_spikes(ds.spiketimes{n}, ds.segment_map) + ...
        params.spike_shift_frames / datasetParams.fs_mocap;
    stepSpikes = cell(nSteps, 1);
    for i = 1:nSteps
        stepSpikes{i} = legacySpikes(legacySpikes >= traces(i).start_time & ...
            legacySpikes <= traces(i).stop_time);
    end

    %% warping reference of this task and its swing-to-stance transition
    taskIndex = 1 + strcmpi(ds.condition, 'ladder');
    refStep = csp_load_dtw_reference(params, taskIndex);
    normRef = resample((refStep - min(refStep)) ./ max(refStep - min(refStep)), 1, 2);
    [~, transitionIndex] = max(normRef);
    transition = transitionIndex / numel(normRef);

    %% compute and draw
    seed = params.rng_seed + clusterId;
    ex = csp_phase_example_neuron(stepX, stepTime, stepSpikes, refStep, seed);
    report = struct('example', ex, 'figure_path', '');
    if opts.save
        fh = csp_fig_phase_example(ex, opts.style, 'transition', transition, ...
            'title', sprintf('%s, cluster %d', ds.dataset_id, clusterId));
        report.figure_path = csp_save_figure(fh, sprintf('phase_example_%s_cluster%d', ...
            ds.dataset_id, clusterId), 'subdir', ds.dataset_id, 'style', opts.style);
        if opts.close
            close(fh);
        end
    end
end
