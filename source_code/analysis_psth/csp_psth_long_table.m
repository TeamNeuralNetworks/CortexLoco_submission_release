%% CSP_PSTH_LONG_TABLE Tidy long form: one row per neuron x event x time bin.
%
%   T = csp_psth_long_table(results)
%
% COLUMNS
%   dataset_id, recording_id, mouse_id, session_id, condition
%   cluster_id, spike_count
%   event, n_events, time_ms
%   rate_hz, null_z
%   threshold_z_fwer, p_value_fwer; NaN when no null was computed
%
% Author: Charlotte Bichara

function T = csp_psth_long_table(results)
    arguments
        results struct
    end

    %% size the long table
    nNeurons = numel(results.cluster_ids);
    nEvents = numel(results.events);
    nBins = numel(results.time_ms);
    nRows = nNeurons * nEvents * nBins;

    hasNull = results.null.computed;

    %% dataset-identity columns, repeated on every row
    datasetId   = repmat({results.dataset_id},   nRows, 1);
    recordingId = repmat({results.recording_id}, nRows, 1);
    mouseId     = repmat({results.mouse_id},     nRows, 1);
    sessionId   = repmat({results.session_id},   nRows, 1);
    condition   = repmat({results.condition},    nRows, 1);

    %% preallocate the per-row columns
    clusterId  = zeros(nRows, 1);
    spikeCount = zeros(nRows, 1);
    event      = cell(nRows, 1);
    nEventsCol = zeros(nRows, 1);
    timeMs     = zeros(nRows, 1);
    rateHz     = zeros(nRows, 1);
    nullZ      = nan(nRows, 1);
    thresholdZFwer = nan(nRows, 1);
    pValueFwer = nan(nRows, 1);
    occupiedBins = zeros(nRows, 1);
    eligible = false(nRows, 1);
    significant = false(nRows, 1);

    %% fill neuron x event x time-bin rows
    row = 0;
    for n = 1:nNeurons
        for e = 1:nEvents
            for k = 1:nBins
                row = row + 1;
                clusterId(row)  = results.cluster_ids(n);
                spikeCount(row) = results.spike_counts(n);
                event{row}      = results.events{e};
                nEventsCol(row) = results.n_events(e);
                timeMs(row)     = results.time_ms(k);
                rateHz(row)     = results.psth(n, e, k);
                nullZ(row)      = results.psth_null_z(n, e, k);
                if hasNull
                    thresholdZFwer(row) = results.null.threshold_z_fwer(n, e);
                    pValueFwer(row) = results.null.p_value_fwer(n, e);
                end
                if isfield(results, 'aligned_occupied_bins')
                    occupiedBins(row) = results.aligned_occupied_bins(n, e);
                    eligible(row) = results.eligible(n, e);
                    significant(row) = results.significant(n, e);
                end
            end
        end
    end

    %% assemble the output table
    T = table(datasetId, recordingId, mouseId, sessionId, condition, ...
        clusterId, spikeCount, event, nEventsCol, timeMs, rateHz, nullZ, ...
        thresholdZFwer, pValueFwer, occupiedBins, eligible, significant, ...
        'VariableNames', {'dataset_id', 'recording_id', 'mouse_id', 'session_id', ...
                          'condition', 'cluster_id', 'spike_count', 'event', ...
                          'n_events', 'time_ms', 'rate_hz', 'null_z', ...
                          'threshold_z_fwer', 'p_value_fwer', ...
                          'aligned_occupied_bins', 'eligible', 'significant'});
end
