%% CSP_PLS_LONG_TABLE Tidy long form of a PLS result: one row per neuron x behaviour x lag.
%
%   T = csp_pls_long_table(results)
%
% This is the interchange layer. Group analysis, summary statistics and every
% figure query this rather than the nested struct, which is why aggregating
% across animals is a `groupsummary` over concatenated tables instead of a
% second pipeline.
%
% COLUMNS
%   dataset_id, recording_id, mouse_id, session_id, condition
%   cluster_id, spike_count
%   behaviour, lag_ms, ev
%   is_peak      this row is the neuron's best lag for that behaviour
%   is_preferred that behaviour is the neuron's overall best
%   ev_threshold, p_value   max-statistic FWER-corrected null statistics
%   ev_threshold_raw, p_value_raw, p_value_fwer
%                          explicit raw and corrected values; NaN without null
%   pls2_full_ev            output-specific EV from the one-neuron joint model
%   pls2_joint_ev           mean EV across all jointly modelled outputs
%   pls2_lag_effect         held-out EV lost after removing this lag contribution
%   pls2_is_peak            maximum PLS2 lag contribution for this output
%   pls2_ev_threshold, pls2_p_value   max-statistic FWER-corrected canonical
%                          PLS null statistics, on pls2_full_ev (per neuron x
%                          behaviour); NaN without one
%   pls2_ev_threshold_raw, pls2_p_value_raw, pls2_p_value_fwer
%                          explicit raw and corrected values; NaN without a null
%   pls2_lag_ev_threshold, pls2_lag_p_value   max-statistic FWER-corrected null
%                          statistics on pls2_lag_effect, with LAG as the
%                          family (one threshold per neuron x behaviour, from
%                          that cell's own null draws' max over lags) rather
%                          than neuron x behaviour as pls2_p_value uses; NaN
%                          without a null. Answers "is this specific lag
%                          distinguishable from this neuron's own best noisy
%                          lag", not "is this neuron predictive at all" --
%                          see csp_pls2_null.m. Filter is_peak & this column
%                          for "is the nominal peak lag itself significant",
%                          and drop is_peak for "every lag this neuron clears,
%                          whether or not it's the nominal peak."
%   pls2_lag_ev_threshold_raw, pls2_lag_p_value_raw, pls2_lag_p_value_fwer
%                          explicit raw and corrected values; NaN without a null
%
% Author: Antoine Valera

function T = csp_pls_long_table(results)
    arguments
        results struct
    end

    %% size the long table
    nNeurons = numel(results.cluster_ids);
    nBehaviours = numel(results.behaviours);
    nLags = numel(results.lags_ms);
    nRows = nNeurons * nBehaviours * nLags;

    hasNull = results.null.computed;

    %% dataset-identity columns, repeated on every row
    datasetId   = repmat({results.dataset_id},   nRows, 1);
    recordingId = repmat({results.recording_id}, nRows, 1);
    mouseId     = repmat({results.mouse_id},     nRows, 1);
    sessionId   = repmat({results.session_id},   nRows, 1);
    condition   = repmat({results.condition},    nRows, 1);

    %% preallocate the per-row columns
    clusterId   = zeros(nRows, 1);
    spikeCount  = zeros(nRows, 1);
    behaviour   = cell(nRows, 1);
    lagMs       = zeros(nRows, 1);
    ev          = zeros(nRows, 1);
    isPeak      = false(nRows, 1);
    isPreferred = false(nRows, 1);
    evThreshold = nan(nRows, 1);
    pValue      = nan(nRows, 1);
    evThresholdRaw = nan(nRows, 1);
    pValueRaw      = nan(nRows, 1);
    pValueFwer     = nan(nRows, 1);
    pls2FullEv     = nan(nRows, 1);
    pls2JointEv    = nan(nRows, 1);
    pls2LagEffect  = nan(nRows, 1);
    pls2IsPeak     = false(nRows, 1);
    pls2EvThreshold    = nan(nRows, 1);
    pls2PValue         = nan(nRows, 1);
    pls2EvThresholdRaw = nan(nRows, 1);
    pls2PValueRaw      = nan(nRows, 1);
    pls2PValueFwer      = nan(nRows, 1);
    pls2LagEvThreshold    = nan(nRows, 1);
    pls2LagPValue         = nan(nRows, 1);
    pls2LagEvThresholdRaw = nan(nRows, 1);
    pls2LagPValueRaw      = nan(nRows, 1);
    pls2LagPValueFwer     = nan(nRows, 1);
    hasPls2Null = isfield(results, 'pls2') && isfield(results.pls2, 'null') && ...
        results.pls2.null.computed;
    hasPls2LagNull = hasPls2Null && isfield(results.pls2.null, 'lag') && ...
        results.pls2.null.lag.computed;

    %% fill neuron x behaviour x lag rows
    row = 0;
    for n = 1:nNeurons
        for b = 1:nBehaviours
            peakIdx = results.best_lag_idx(n, b);
            for l = 1:nLags
                row = row + 1;
                clusterId(row)   = results.cluster_ids(n);
                spikeCount(row)  = results.spike_counts(n);
                behaviour{row}   = results.behaviours{b};
                lagMs(row)       = results.lags_ms(l);
                ev(row)          = results.ev(n, b, l);
                isPeak(row)      = (l == peakIdx);
                isPreferred(row) = (b == results.preferred(n));
                if hasNull
                    evThreshold(row) = results.null.threshold(n, b);
                    pValue(row)      = results.null.p_value(n, b);
                    evThresholdRaw(row) = results.null.threshold_raw(n, b);
                    pValueRaw(row)      = results.null.p_value_raw(n, b);
                    pValueFwer(row)     = results.null.p_value_fwer(n, b);
                end
                if isfield(results, 'pls2')
                    pls2FullEv(row) = results.pls2.per_neuron.ev(n, b);
                    pls2JointEv(row) = results.pls2.per_neuron.joint_ev(n);
                    pls2LagEffect(row) = results.pls2.per_neuron.lag_effect(n, b, l);
                    pls2IsPeak(row) = l == results.pls2.per_neuron.best_lag_idx(n, b);
                    if hasPls2Null
                        pls2EvThreshold(row)    = results.pls2.null.threshold(n, b);
                        pls2PValue(row)         = results.pls2.null.p_value(n, b);
                        pls2EvThresholdRaw(row) = results.pls2.null.threshold_raw(n, b);
                        pls2PValueRaw(row)      = results.pls2.null.p_value_raw(n, b);
                        pls2PValueFwer(row)     = results.pls2.null.p_value_fwer(n, b);
                    end
                    if hasPls2LagNull
                        pls2LagEvThreshold(row)    = results.pls2.null.lag.threshold(n, b, l);
                        pls2LagPValue(row)         = results.pls2.null.lag.p_value(n, b, l);
                        pls2LagEvThresholdRaw(row) = results.pls2.null.lag.threshold_raw(n, b, l);
                        pls2LagPValueRaw(row)      = results.pls2.null.lag.p_value_raw(n, b, l);
                        pls2LagPValueFwer(row)     = results.pls2.null.lag.p_value_fwer(n, b, l);
                    end
                end
            end
        end
    end

    %% assemble the output table
    T = table(datasetId, recordingId, mouseId, sessionId, condition, ...
        clusterId, spikeCount, behaviour, lagMs, ev, isPeak, isPreferred, ...
        evThreshold, pValue, evThresholdRaw, pValueRaw, pValueFwer, ...
        pls2FullEv, pls2JointEv, pls2LagEffect, pls2IsPeak, ...
        pls2EvThreshold, pls2PValue, pls2EvThresholdRaw, pls2PValueRaw, pls2PValueFwer, ...
        pls2LagEvThreshold, pls2LagPValue, pls2LagEvThresholdRaw, ...
        pls2LagPValueRaw, pls2LagPValueFwer, ...
        'VariableNames', {'dataset_id', 'recording_id', 'mouse_id', 'session_id', ...
                          'condition', 'cluster_id', 'spike_count', 'behaviour', ...
                          'lag_ms', 'ev', 'is_peak', 'is_preferred', ...
                          'ev_threshold', 'p_value', 'ev_threshold_raw', ...
                          'p_value_raw', 'p_value_fwer', 'pls2_full_ev', ...
                          'pls2_joint_ev', 'pls2_lag_effect', 'pls2_is_peak', ...
                          'pls2_ev_threshold', 'pls2_p_value', 'pls2_ev_threshold_raw', ...
                          'pls2_p_value_raw', 'pls2_p_value_fwer', ...
                          'pls2_lag_ev_threshold', 'pls2_lag_p_value', ...
                          'pls2_lag_ev_threshold_raw', 'pls2_lag_p_value_raw', ...
                          'pls2_lag_p_value_fwer'});
end
