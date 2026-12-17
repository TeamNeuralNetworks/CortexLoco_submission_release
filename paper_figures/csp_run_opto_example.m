%% CSP_RUN_OPTO_EXAMPLE Fig. 4a raster and PSTH of one unit around the laser pulses, unit chosen by the caller.
%
%   report = csp_run_opto_example('m0026_s01', 17)
%   report = csp_run_opto_example(recordingId, clusterId, 'save', false)
%
% Draws the laser-aligned raster and PSTH of ONE unit (csp_opto_example_neuron +
% csp_fig_opto_example). The unit is always an argument: nothing here decides which
% unit illustrates a figure. The spikes and laser onsets are those of
% csp_run_optotagging, read from the recording's sorted spikes (curated good
% units) and its laser events.
%
% OPTIONS
%   'window_s'  analysis window around the onset (default [-0.1 0.3])
%   'laser_s'   pulse start/stop drawn as a band (default [0 0.1])
%   'save'      write the figure (default true), to figures/<recording_id>/
%   'close'     close it after saving (default true)
%   'style'     csp_figure_style() struct
%
% OUTPUT (struct): example (csp_opto_example_neuron's output), tagged (whether
% csp_run_optotagging tags this unit), figure_path.
%
% Author: Charlotte Bichara

function report = csp_run_opto_example(recordingId, clusterId, varargin)
    opts = csp_parse_options(struct('window_s', [-0.1 0.3], 'laser_s', [0 0.1], ...
        'save', true, 'close', true, 'style', csp_figure_style()), ...
        'csp_run_opto_example', varargin);

    %% the unit's spikes and the laser onsets
    params = csp_params_optotagging();
    ev = csp_read_opto_events(recordingId);
    ks = csp_read_sorted_spikes(ev.recording_id, params.cluster_quality);
    if ~ismember(clusterId, ks.cluster_ids)
        error('csp_run_opto_example:noUnit', ...
            'Cluster %d is not a curated good unit of %s.', clusterId, ev.recording_id);
    end
    spikeTimes = ks.spike_times(ks.spike_clusters == clusterId);

    %% raster and PSTH
    ex = csp_opto_example_neuron(spikeTimes, ev.stim_onsets_s, 'window_s', opts.window_s);

    %% is the unit tagged by the pipeline's criteria
    tagging = csp_run_optotagging(ev.recording_id, 'save', false);
    tagged = tagging.optotagged(tagging.cluster_id == clusterId);

    report = struct('example', ex, 'tagged', tagged, 'figure_path', '');
    fprintf('%s cluster %d: %d pulses, %d spikes in the window, tagged = %d\n', ...
        ev.recording_id, clusterId, ex.n_pulses, numel(ex.spike_time_s), tagged);
    if opts.save
        fh = csp_fig_opto_example(ex, opts.style, 'laser_s', opts.laser_s, ...
            'title', sprintf('%s, cluster %d', ev.recording_id, clusterId));
        report.figure_path = csp_save_figure(fh, sprintf('opto_example_%s_cluster%d', ...
            ev.recording_id, clusterId), 'subdir', ev.recording_id, 'style', opts.style);
        if opts.close
            close(fh);
        end
    end
end
