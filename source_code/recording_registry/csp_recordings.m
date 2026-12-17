%% CSP_RECORDINGS Validated recording registry as a table.
%
%   T = csp_recordings()
%
% Loads config/csp_recording_registry.m, validates it, and returns one row per
% recording keyed by the canonical `recording_id` ('m0023_s01').
%
% VALIDATION performed here, so a bad registry fails at load rather than
% halfway through a Dataset build:
%   1. recording_id is unique.
%   2. every recording declares at least one condition.
%   3. trial lists are non-empty and free of duplicates.
%   4. trial numbers are unique WITHIN a recording across conditions. The
%      trial_windows and step_peak_overrides tables are keyed by trial number
%      alone, so an overlap between runway and ladder trials would make them
%      ambiguous.
%   5. every trial_windows / step_peak_overrides key refers to a declared trial.
%
% Author: Charlotte Bichara

function T = csp_recordings()
    %% return the cached table on every call after the first
    persistent cached
    if ~isempty(cached)
        T = cached;
        return
    end

    R = csp_recording_registry();
    n = numel(R);
    if n == 0
        error('csp_recordings:empty', 'The recording registry is empty.');
    end

    %% rule 1 -- recording_id is unique
    ids = {R.recording_id}';
    [uniqueIds, ~, group] = unique(ids);
    if numel(uniqueIds) ~= n
        dupCounts = accumarray(group, 1);
        dups = uniqueIds(dupCounts > 1);
        error('csp_recordings:duplicateId', ...
            'Duplicate recording_id in the registry: %s', strjoin(dups, ', '));
    end

    %% rules 2-4 -- conditions and trials are well-formed and non-overlapping
    conditions = cell(n, 1);
    allTrials = cell(n, 1);
    for i = 1:n
        r = R(i);
        condNames = fieldnames(r.conditions);
        if isempty(condNames)
            error('csp_recordings:noConditions', ...
                'Recording %s declares no conditions.', r.recording_id);
        end
        conditions{i} = condNames(:)';

        trialsHere = [];
        for c = 1:numel(condNames)
            cond = r.conditions.(condNames{c});
            trials = cond.trials;
            if isempty(trials)
                error('csp_recordings:noTrials', ...
                    'Recording %s condition %s declares no trials.', ...
                    r.recording_id, condNames{c});
            end
            if numel(unique(trials)) ~= numel(trials)
                error('csp_recordings:duplicateTrials', ...
                    'Recording %s condition %s repeats a trial number.', ...
                    r.recording_id, condNames{c});
            end
            overlap = intersect(trialsHere, trials);
            if ~isempty(overlap)
                error('csp_recordings:trialOverlap', ...
                    ['Recording %s reuses trial number(s) %s across conditions.\n' ...
                     'trial_windows is keyed by trial number alone, so this is ambiguous.'], ...
                    r.recording_id, mat2str(overlap));
            end
            trialsHere = [trialsHere, trials]; %#ok<AGROW>

            unknownMissing = setdiff(cond.trials_known_missing, trials);
            if ~isempty(unknownMissing)
                error('csp_recordings:badKnownMissing', ...
                    ['Recording %s condition %s lists trial(s) %s as known-missing, ' ...
                     'but they are not in its trial selection.'], ...
                    r.recording_id, condNames{c}, mat2str(unknownMissing));
            end
        end
        allTrials{i} = sort(trialsHere);

        % rule 5 -- trial_windows / step_peak_overrides point at real trials
        local_check_trial_keys(r, allTrials{i});
    end

    %% assemble the validated table, keyed by recording_id
    T = table( ...
        ids, ...
        {R.mouse_id}', ...
        {R.session_id}', ...
        {R.source_folder}', ...
        conditions, ...
        allTrials, ...
        {R.conditions}', ...
        {R.trial_windows}', ...
        {R.step_peak_overrides}', ...
        [R.depth_column]', ...
        'VariableNames', {'recording_id', 'mouse_id', 'session_id', 'source_folder', ...
                          'conditions', 'trials', 'condition_spec', 'trial_windows', ...
                          'step_peak_overrides', 'depth_column'});
    T.Properties.RowNames = ids;

    cached = T;
end

%% LOCAL_CHECK_TRIAL_KEYS trial_windows / overrides must point at real trials.
function local_check_trial_keys(r, declaredTrials)
    windowFields = fieldnames(r.trial_windows);
    for i = 1:numel(windowFields)
        f = windowFields{i};
        trial = str2double(f(2:end));
        if isnan(trial) || f(1) ~= 't'
            error('csp_recordings:badWindowKey', ...
                'Recording %s has trial_windows field ''%s''; expected ''t<trial>''.', ...
                r.recording_id, f);
        end
        if ~ismember(trial, declaredTrials)
            error('csp_recordings:orphanWindow', ...
                ['Recording %s defines a trial window for trial %d, which is not in ' ...
                 'any of its trial selections.'], r.recording_id, trial);
        end
        w = r.trial_windows.(f);
        if numel(w) ~= 2 || ~(w(2) > w(1))
            error('csp_recordings:badWindow', ...
                'Recording %s trial %d has an invalid window %s.', ...
                r.recording_id, trial, mat2str(w));
        end
    end

    for i = 1:numel(r.step_peak_overrides)
        o = r.step_peak_overrides(i);
        if ~isfield(r.conditions, o.condition)
            error('csp_recordings:orphanOverrideCondition', ...
                'Recording %s has a step-peak override for undeclared condition ''%s''.', ...
                r.recording_id, o.condition);
        end
        if ~ismember(o.trial, r.conditions.(o.condition).trials)
            error('csp_recordings:orphanOverrideTrial', ...
                ['Recording %s has a step-peak override for %s trial %d, which is not ' ...
                 'in that condition''s trial selection.'], ...
                r.recording_id, o.condition, o.trial);
        end
    end
end
