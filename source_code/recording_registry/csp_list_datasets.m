%% CSP_LIST_DATASETS Every (recording x condition) unit of analysis.
%
%   T = csp_list_datasets()            % all
%   T = csp_list_datasets('runway')    % one condition
%   T = csp_list_datasets({'runway','ladder'})
%
% A "dataset" is the unit an analysis runs on: one recording under one
% condition. This replaces the old (recording_indices, condition_indices)
% cross-product, where a slot could silently have no recording for a condition
% (recording_ladder(1) == 0).
%
% COLUMNS
%   dataset_id, recording_id, mouse_id, session_id, condition,
%   n_trials, n_trials_known_missing, source_folder
%
% Example -- run one analysis over every runway dataset:
%   for d = csp_list_datasets('runway').dataset_id'
%       csp_build_dataset(d{1});
%   end
%
% Author: Charlotte Bichara

function T = csp_list_datasets(conditionFilter)
    arguments
        conditionFilter = {}
    end

    %% normalize the condition filter to a lowercase cellstr
    if ischar(conditionFilter) || isstring(conditionFilter)
        conditionFilter = cellstr(conditionFilter);
    end
    conditionFilter = lower(conditionFilter);

    R = csp_recordings();

    %% walk every recording x condition pair, keeping only the filtered ones
    datasetId = {};
    recordingId = {};
    mouseId = {};
    sessionId = {};
    conditionName = {};
    nTrials = [];
    nMissing = [];
    sourceFolder = {};

    for i = 1:height(R)
        conds = R.conditions{i};
        for c = 1:numel(conds)
            cond = conds{c};
            if ~isempty(conditionFilter) && ~ismember(cond, conditionFilter)
                continue
            end
            spec = R.condition_spec{i}.(cond);
            datasetId{end+1}    = sprintf('%s_%s', R.recording_id{i}, cond); %#ok<AGROW>
            recordingId{end+1}  = R.recording_id{i};   %#ok<AGROW>
            mouseId{end+1}      = R.mouse_id{i};       %#ok<AGROW>
            sessionId{end+1}    = R.session_id{i};     %#ok<AGROW>
            conditionName{end+1} = cond;               %#ok<AGROW>
            nTrials(end+1)      = numel(spec.trials);  %#ok<AGROW>
            nMissing(end+1)     = numel(spec.trials_known_missing); %#ok<AGROW>
            sourceFolder{end+1} = R.source_folder{i};  %#ok<AGROW>
        end
    end

    if isempty(datasetId)
        error('csp_list_datasets:noMatch', ...
            'No datasets match condition filter %s.', strjoin(conditionFilter, ', '));
    end

    %% assemble and sort the output table, keyed by dataset_id
    T = table(datasetId', recordingId', mouseId', sessionId', conditionName', ...
        nTrials', nMissing', sourceFolder', ...
        'VariableNames', {'dataset_id', 'recording_id', 'mouse_id', 'session_id', ...
                          'condition', 'n_trials', 'n_trials_known_missing', ...
                          'source_folder'});
    T = sortrows(T, {'condition', 'recording_id'});
    T.Properties.RowNames = T.dataset_id;
end
