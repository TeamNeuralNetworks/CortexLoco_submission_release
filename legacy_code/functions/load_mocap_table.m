%% LOAD_MOCAP_TABLE
% Return the mocap Analysis table for a single trial.
%
% USAGE
%   tbl = load_mocap_table(mouse_str, session_str, trial_str)
%   tbl = load_mocap_table('0026', '01', '08')
%
% Checks the project mocap cache first (built by build_mocap_cache).
% Falls back to reading the xlsx directly if the cache is absent or the
% entry is missing. Returns an empty table if the data cannot be found
% from either source.
%
% Author: Antoine Valera

function tbl = load_mocap_table(mouse_str, session_str, trial_str)
    cache_file = project_data_file('mocap_table_cache.mat');

    %% Try cache first
    if exist(cache_file, 'file')
        c = load(cache_file, 'cache');
        hit = strcmp(c.cache.mouse, mouse_str) & ...
              strcmp(c.cache.session, session_str) & ...
              strcmp(c.cache.trial, trial_str);
        idx = find(hit, 1);
        if ~isempty(idx)
            tbl = c.cache.tables{idx};
            return
        end
    end

    %% Fall back to xlsx
    projectConfig = project_paths();
    xlsx_path = fullfile(projectConfig.mocapFilesRoot, 'Gapfilled', ...
        mouse_str, 'Analysis', ...
        ['Analysis_', mouse_str, '_', session_str, '_', trial_str, '.xlsx']);

    if ~exist(xlsx_path, 'file')
        tbl = table();
        return
    end

    tbl = readtable(xlsx_path);
end
