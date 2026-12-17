%% CSP_RESOLVE_DATASETS Turn a 'datasets' option into a list of dataset_ids.
%
%   csp_resolve_datasets('all')                  % every dataset
%   csp_resolve_datasets('runway')                % every dataset in a condition
%   csp_resolve_datasets('m0023_s01_runway')      % one
%   csp_resolve_datasets({'m0023_s01_runway', 'm0026_s01_runway'})
%
% Every entry point that takes a 'datasets' option resolves it here, so the
% option means the same thing in all of them. It previously did not: one demo
% took 'datasets' and accepted a condition name, another took 'dataset' and
% accepted only a single id, and the difference was invisible until a call
% failed.
%
% Author: Charlotte Bichara

function datasetIds = csp_resolve_datasets(spec)
    arguments
        spec
    end

    %% a cell array is already a list of ids; just validate it
    if iscell(spec)
        datasetIds = cellstr(spec(:)');
        local_check_known(datasetIds);
        return
    end

    token = lower(strtrim(char(spec)));
    if isempty(token)
        error('csp_resolve_datasets:empty', ...
            '''datasets'' is empty. Use ''all'', a condition, or a dataset_id.');
    end

    %% 'all' -> every dataset in the registry
    if strcmp(token, 'all')
        datasetIds = csp_list_datasets().dataset_id';
        return
    end

    %% a known condition name -> every dataset under that condition
    conditions = unique(csp_list_datasets().condition);
    if any(strcmp(token, conditions))
        datasetIds = csp_list_datasets(token).dataset_id';
        return
    end

    %% otherwise treat it as a single dataset_id
    datasetIds = {char(spec)};
    local_check_known(datasetIds);
end

%% LOCAL_CHECK_KNOWN Fail here, with the alternatives, rather than deep in a load.
function local_check_known(datasetIds)
    known = csp_list_datasets().dataset_id';
    unknown = datasetIds(~ismember(datasetIds, known));
    if isempty(unknown)
        return
    end
    error('csp_resolve_datasets:unknown', ...
        ['Unknown dataset_id: %s.\nValid ids: %s\nOr pass ''all'' or a ' ...
         'condition name (%s).'], strjoin(unknown, ', '), strjoin(known, ', '), ...
        strjoin(unique(csp_list_datasets().condition)', ', '));
end
