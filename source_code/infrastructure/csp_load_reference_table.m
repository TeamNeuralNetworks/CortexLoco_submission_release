%% CSP_LOAD_REFERENCE_TABLE Load a frozen reference table (No_SS_Cluster_ID_Table) from the results root.
%
%   T = csp_load_reference_table('eventlock_psth_table_4eventsPAPER2.mat')
%
% A name without folder is resolved against <data_root>/results; an existing
% absolute or relative path is used as given.
%
% Author: Charlotte Bichara

function T = csp_load_reference_table(file)
    arguments
        file (1,:) char
    end

    %% resolve the file
    if isempty(fileparts(file)) || ~isfolder(fileparts(file))
        p = csp_paths();
        file = fullfile(p.dataRoot, 'results', file);
    end
    if ~isfile(file)
        error('csp_load_reference_table:noFile', 'Reference table not found: %s', file);
    end

    %% read the table variable
    loaded = load(file, 'No_SS_Cluster_ID_Table');
    T = loaded.No_SS_Cluster_ID_Table;
end
