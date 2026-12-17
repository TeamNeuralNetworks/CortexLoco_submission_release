%% CSP_RUN_PSTH_BOUTS Lightweight quiet-boundary diagnostic derived from PSTH.
%
%   B = csp_run_psth_bouts('m0023_s03_ladder', psthResults)
%
% This does not fit a PSTH or run a surrogate. It consumes an existing PSTH
% Results struct, finds quiet boundaries in the canonical Dataset, and stores
% the raw bout-level data needed by Fig. 20 in a separate artifact.
%
% Author: Charlotte Bichara

function [results, boutTable] = csp_run_psth_bouts(datasetRef, psthResults, varargin)
    opts = csp_parse_options(struct('params', [], 'dataset_params', [], ...
        'save', true, 'render', false), 'csp_run_psth_bouts', varargin);
    if isempty(opts.params); opts.params = csp_params_psth_bouts(); end
    if isempty(opts.dataset_params); opts.dataset_params = csp_params_dataset(); end

    %% require a matching PSTH result for the same dataset
    if ~strcmp(psthResults.schema, csp_results_schema('psth'))
        error('csp_run_psth_bouts:badPsthSchema', ...
            'Expected %s, got %s.', csp_results_schema('psth'), psthResults.schema);
    end
    ds = csp_load_dataset(datasetRef, 'params', opts.dataset_params);
    if ~strcmp(ds.dataset_id, psthResults.dataset_id)
        error('csp_run_psth_bouts:datasetMismatch', ...
            'Dataset %s does not match PSTH Results %s.', ...
            ds.dataset_id, psthResults.dataset_id);
    end
    if ~isfield(psthResults, 'null') || ~isfield(psthResults.null, 'computed') || ...
            ~psthResults.null.computed
        error('csp_run_psth_bouts:nullRequired', ...
            ['Quiet-bout diagnostics need a PSTH result with a computed null so ' ...
             'anticipatory units are explicit rather than silently empty. Re-run ' ...
             'the PSTH with n_shuffle >= 1.']);
    end
    keep = ismember(ds.cluster_ids, psthResults.cluster_ids);

    %% assemble the results struct
    results = struct('schema', csp_results_schema('psth_bouts'), ...
        'dataset_id', psthResults.dataset_id, ...
        'recording_id', psthResults.recording_id, ...
        'condition', psthResults.condition, 'mouse_id', psthResults.mouse_id, ...
        'session_id', psthResults.session_id, ...
        'events', {psthResults.events}, 'cluster_ids', psthResults.cluster_ids, ...
        'quiet_bouts', csp_psth_quiet_bouts(ds, psthResults, keep(:), opts.params));

    params = struct('quiet_bouts', opts.params, ...
        'psth_params_id', psthResults.provenance.params_id);
    results.provenance = csp_provenance('inputs', {}, 'params', params, ...
        'params_id', csp_params_id(params, 'psth_bouts'));
    results.provenance.dataset_id = ds.dataset_id;
    results.provenance.dataset_provenance = ds.provenance;
    results.provenance.psth = psthResults.provenance;

    boutTable = local_table(results);
    if opts.save
        csp_write_results('psth_bouts', results, boutTable);
    end
    if opts.render
        csp_show(results);
    end
end

%% LOCAL_TABLE Tidy long form: one row per quiet-boundary bout.
function T = local_table(results)
    Q = results.quiet_bouts;
    n = numel(Q.onset) + numel(Q.offset);
    datasetId = repmat(string(results.dataset_id), n, 1);
    recordingId = repmat(string(results.recording_id), n, 1);
    condition = repmat(string(results.condition), n, 1);
    boundary = strings(n, 1); trial = zeros(n, 1); segmentId = zeros(n, 1);
    eventNames = strings(n, 1); quietDurationS = zeros(n, 1);
    eventGapS = zeros(n, 1); nAnticipatoryUnits = zeros(n, 1);
    row = 0;
    for i = 1:numel(Q.onset)
        row = row + 1; b = Q.onset(i);
        boundary(row) = "before_first"; trial(row) = b.trial;
        segmentId(row) = b.segment_id; eventNames(row) = strjoin(b.first_event_names, ' + ');
        quietDurationS(row) = b.quiet_before_s; eventGapS(row) = b.quiet_to_event_gap_s;
        nAnticipatoryUnits(row) = numel(b.cluster_ids);
    end
    for i = 1:numel(Q.offset)
        row = row + 1; b = Q.offset(i);
        boundary(row) = "after_last"; trial(row) = b.trial;
        segmentId(row) = b.segment_id; eventNames(row) = strjoin(b.last_event_names, ' + ');
        quietDurationS(row) = b.quiet_after_s; eventGapS(row) = b.event_to_quiet_gap_s;
        nAnticipatoryUnits(row) = NaN;
    end
    T = table(datasetId, recordingId, condition, boundary, trial, segmentId, ...
        eventNames, quietDurationS, eventGapS, nAnticipatoryUnits, ...
        'VariableNames', {'dataset_id','recording_id','condition','boundary', ...
        'trial','segment_id','event_names','quiet_duration_s','event_gap_s', ...
        'n_anticipatory_units'});
end
