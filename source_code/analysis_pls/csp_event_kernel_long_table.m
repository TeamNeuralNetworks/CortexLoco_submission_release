%% CSP_EVENT_KERNEL_LONG_TABLE Tidy long form: one row per neuron x behaviour channel.
%
%   T = csp_event_kernel_long_table(results)
%
% The unit of inference here is the (neuron, channel) pair, not (neuron,
% channel, lag) as in the PLS: the kernel model does not scan lags, it fits the
% whole latency profile at once, so a channel has one unique-variance number
% rather than one per lag. The kernel shape itself lives in the .mat struct.
%
% COLUMNS
%   dataset_id, recording_id, mouse_id, session_id, condition
%   cluster_id, spike_count, behaviour
%   ev_full          held-out R2 of the all-channel model (repeated per row)
%   ev_single        held-out R2 of this channel alone -- the gross association
%   ev_drop          held-out R2 of the model WITHOUT this channel
%   unique_ev        ev_full - ev_drop
%   unique_fraction  unique_ev / ev_full
%   shared_ev        ev_full - sum of unique (repeated per row)
%   peak_tap_ms      tap of the largest absolute kernel weight, a summary only
%   is_preferred     this channel has the neuron's largest unique_ev
%   p_unique, p_unique_raw, unique_threshold   primary and raw null on unique_ev
%   p_full                                     primary null on ev_full
%   is_significant_unique, is_significant_full at the null's alpha
%
% Author: Antoine Valera

function T = csp_event_kernel_long_table(results)
    arguments
        results struct
    end

    %% size the long table
    nNeurons = numel(results.cluster_ids);
    nBehaviours = numel(results.behaviours);
    nRows = nNeurons * nBehaviours;

    hasNull = results.null.computed;
    alpha = results.null.alpha;

    %% dataset-identity columns, repeated on every row
    datasetId   = repmat({results.dataset_id},   nRows, 1);
    recordingId = repmat({results.recording_id}, nRows, 1);
    mouseId     = repmat({results.mouse_id},     nRows, 1);
    sessionId   = repmat({results.session_id},   nRows, 1);
    condition   = repmat({results.condition},    nRows, 1);

    %% preallocate the per-row columns
    clusterId  = zeros(nRows, 1);
    spikeCount = zeros(nRows, 1);
    behaviour  = cell(nRows, 1);
    evFull     = nan(nRows, 1);
    evSingle   = nan(nRows, 1);
    evDrop     = nan(nRows, 1);
    uniqueEv   = nan(nRows, 1);
    uniqueFrac = nan(nRows, 1);
    sharedEv   = nan(nRows, 1);
    peakTapMs  = nan(nRows, 1);
    isPreferred = false(nRows, 1);
    pUnique     = nan(nRows, 1);
    pUniqueRaw  = nan(nRows, 1);
    uniqueThreshold = nan(nRows, 1);
    pFull       = nan(nRows, 1);
    sigUnique   = false(nRows, 1);
    sigFull     = false(nRows, 1);

    %% fill neuron x behaviour rows
    row = 0;
    for n = 1:nNeurons
        for b = 1:nBehaviours
            row = row + 1;
            clusterId(row)  = results.cluster_ids(n);
            spikeCount(row) = results.spike_counts(n);
            behaviour{row}  = results.behaviours{b};
            evFull(row)     = results.ev_full(n);
            evSingle(row)   = results.ev_single(n, b);
            evDrop(row)     = results.ev_drop(n, b);
            uniqueEv(row)   = results.unique_ev(n, b);
            uniqueFrac(row) = results.unique_fraction(n, b);
            sharedEv(row)   = results.shared_ev(n);
            peakTapMs(row)  = results.peak_tap_ms(n, b);
            isPreferred(row) = (b == results.preferred(n));

            if hasNull
                pUnique(row)    = results.null.unique.p_value(n, b);
                pUniqueRaw(row) = results.null.unique.p_value_raw(n, b);
                uniqueThreshold(row) = results.null.unique.threshold(n, b);
                pFull(row)      = results.null.full.p_value(n);
                sigUnique(row)  = pUnique(row) < alpha;
                sigFull(row)    = pFull(row) < alpha;
            end
        end
    end

    %% assemble the output table
    T = table(datasetId, recordingId, mouseId, sessionId, condition, ...
        clusterId, spikeCount, behaviour, evFull, evSingle, evDrop, ...
        uniqueEv, uniqueFrac, sharedEv, peakTapMs, isPreferred, ...
        pUnique, pUniqueRaw, uniqueThreshold, pFull, sigUnique, sigFull, ...
        'VariableNames', {'dataset_id', 'recording_id', 'mouse_id', 'session_id', ...
                          'condition', 'cluster_id', 'spike_count', 'behaviour', ...
                          'ev_full', 'ev_single', 'ev_drop', 'unique_ev', ...
                          'unique_fraction', 'shared_ev', 'peak_tap_ms', ...
                          'is_preferred', 'p_unique', 'p_unique_raw', ...
                          'unique_threshold', 'p_full', ...
                          'is_significant_unique', 'is_significant_full'});
end
