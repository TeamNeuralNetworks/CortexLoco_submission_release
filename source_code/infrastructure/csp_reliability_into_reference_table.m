%% CSP_RELIABILITY_INTO_REFERENCE_TABLE Write csp_run_reliability results into the reference-table columns.
%
%   [T, report] = csp_reliability_into_reference_table(T, results)
%   [T, report] = csp_reliability_into_reference_table(T, results, 'write_best_event', false)
%
% T is the reference table (one row per neuron). RESULTS is one
% csp_run_reliability results struct, or a cell array / struct array of them (one
% per recording). Rows are matched on (Mouse, Recording, Behavior, Cluster_ID)
% exactly as csp_augment_reference_table does. Nothing is read from or written to
% disk: the caller decides whether and where the returned table is saved.
%
% Columns written, for every neuron present in RESULTS (a neuron with no
% significant event is not in RESULTS and its row is left as it was):
%
%   per best event
%     reliabilityRatio_of_best     reliability, first steps excluded
%     reliabilityRatioFS_of_best   reliability, first steps only
%     NumFirstStep                 number of valid first steps
%     deltaWindow_of_best          per-step delta FR, first steps excluded
%     deltaWindowFS_of_best        per-step delta FR, first steps only
%     PSTH_onset_raw_best_behavior best event (only with 'write_best_event')
%   per event (1x4: right swing, right stance, left swing, left stance); only the
%   events present in RESULTS are written, the other slots keep their value
%     reliabilityRatioAllSig       reliability over all valid steps
%     Mean_deltaWindowAllSig       mean delta FR over all valid steps
%
% 'write_best_event' (default true) also writes the best event itself. The
% manuscript's corrected analysis takes the reliability of the best event rather
% than of whichever event the first version of the script had picked, so the two
% columns must agree; turn it off to keep the table's own best event and have
% the call fail if they disagree.
%
% Author: Charlotte Bichara

function [T, report] = csp_reliability_into_reference_table(T, results, opts)
    arguments
        T table
        results
        opts.write_best_event (1,1) logical = true
    end

    %% validate inputs
    required = {'Mouse', 'Recording', 'Behavior', 'Cluster_ID', 'PSTH_onset_raw_best_behavior'};
    missing = required(~ismember(required, T.Properties.VariableNames));
    if ~isempty(missing)
        error('csp_reliability_into_reference_table:missingColumns', ...
            'Reference table lacks: %s', strjoin(missing, ', '));
    end
    if isstruct(results)
        results = num2cell(results);
    end

    %% make sure the destination columns exist
    n = height(T);
    T = local_ensure_numeric(T, 'reliabilityRatio_of_best', n);
    T = local_ensure_numeric(T, 'reliabilityRatioFS_of_best', n);
    T = local_ensure_numeric(T, 'NumFirstStep', n);
    T = local_ensure_cell(T, 'deltaWindow_of_best', n);
    T = local_ensure_cell(T, 'deltaWindowFS_of_best', n);
    T = local_ensure_cell(T, 'reliabilityRatioAllSig', n);
    T = local_ensure_cell(T, 'Mean_deltaWindowAllSig', n);

    %% write each recording
    behavior = string(T.Behavior);
    nBest = 0;
    nUnmatched = 0;
    nConflict = 0;
    touched = false(n, 1);
    for k = 1:numel(results)
        res = results{k};
        legacyRecording = csp_legacy_recording_number(res.recording_id);
        inRecording = string(T.Mouse) == string(res.mouse_id) & ...
            T.Recording == legacyRecording & ...
            strcmpi(behavior, csp_legacy_condition_label(res.condition));

        for j = 1:numel(res.cluster_id)
            row = find(inRecording & T.Cluster_ID == res.cluster_id(j), 1);
            if isempty(row)
                nUnmatched = nUnmatched + 1;
                continue
            end
            event = res.event_index(j);

            %% per-event values, one slot per event
            % slots of events that are not in the results keep whatever the table held;
            % a row with nothing yet starts at 0, the table's own placeholder
            if isempty(T.reliabilityRatioAllSig{row})
                T.reliabilityRatioAllSig{row} = zeros(1, 4);
            end
            if isempty(T.Mean_deltaWindowAllSig{row})
                T.Mean_deltaWindowAllSig{row} = zeros(1, 4);
            end
            touched(row) = true;
            allSigReliability = T.reliabilityRatioAllSig{row};
            allSigDelta = T.Mean_deltaWindowAllSig{row};
            allSigReliability(event) = res.reliability_ratio_all_steps(j);
            allSigDelta(event) = res.mean_delta_window_all_steps(j);
            T.reliabilityRatioAllSig{row} = allSigReliability;
            T.Mean_deltaWindowAllSig{row} = allSigDelta;

            %% best-event values
            if res.is_best_event(j)
                if ~opts.write_best_event && T.PSTH_onset_raw_best_behavior(row) ~= event
                    nConflict = nConflict + 1;
                    continue
                end
                T.reliabilityRatio_of_best(row) = res.reliability_ratio(j);
                T.reliabilityRatioFS_of_best(row) = res.reliability_ratio_first_step(j);
                T.NumFirstStep(row) = res.n_first_step(j);
                T.deltaWindow_of_best{row} = res.delta_window{j};
                T.deltaWindowFS_of_best{row} = res.delta_window_first_step{j};
                if opts.write_best_event
                    T.PSTH_onset_raw_best_behavior(row) = event;
                end
                nBest = nBest + 1;
            end
        end
    end

    %% report what happened
    if nConflict > 0
        error('csp_reliability_into_reference_table:bestEventMismatch', ...
            ['%d neuron(s) have a best event in the results that differs from ' ...
             'the table. Pass ''write_best_event'', true to take the results'' one.'], nConflict);
    end
    report = struct('n_best_written', nBest, 'n_unmatched', nUnmatched, ...
        'n_rows_touched', nnz(touched));
    if nUnmatched > 0
        warning('csp_reliability_into_reference_table:unmatchedRows', ...
            '%d (mouse, recording, behavior, cluster) keys had no row in the table.', nUnmatched);
    end
end

%% LOCAL_ENSURE_NUMERIC Add an all-NaN numeric column if the table lacks it.
function T = local_ensure_numeric(T, name, n)
    if ~ismember(name, T.Properties.VariableNames)
        T.(name) = nan(n, 1);
    end
end

%% LOCAL_ENSURE_CELL Add an all-empty cell column if the table lacks it.
function T = local_ensure_cell(T, name, n)
    if ~ismember(name, T.Properties.VariableNames)
        T.(name) = repmat({[]}, n, 1);
    end
end
