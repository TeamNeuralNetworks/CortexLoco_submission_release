function source_file = resolve_eventlock_pls_source_file(source_file, data_dir)
%RESOLVE_EVENTLOCK_PLS_SOURCE_FILE Resolve the shared PSTH->PLS source file path.

if nargin < 1 || isempty(source_file)
    source_file = '';
end
if nargin < 2 || isempty(data_dir)
    data_dir = '';
end

source_file = char(source_file);
data_dir = char(data_dir);

%% Explicit file path wins
if ~isempty(source_file)
    return
end

%% Explicit directory path
if ~isempty(data_dir)
    source_file = fullfile(data_dir, 'eventlock_pls_source.mat');
    return
end

%% Central project data folder
if exist('project_data_file', 'file') == 2
    source_file = project_data_file('eventlock_pls_source.mat');
    if exist(source_file, 'file') == 2
        return
    end
elseif exist('project_paths', 'file') == 2
    project_config = project_paths();
    source_file = fullfile(project_config.projectDataRoot, 'eventlock_pls_source.mat');
    if exist(source_file, 'file') == 2
        return
    end
end

%% Multi-root workspace fallback
matlab_root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
source_file = fullfile(matlab_root, 'CortexLoco', 'data', 'eventlock_pls_source.mat');
if exist(source_file, 'file') == 2
    return
end

%% Local project fallback derived from functions/ location
project_root = fileparts(fileparts(mfilename('fullpath')));
source_file = fullfile(project_root, 'data', 'eventlock_pls_source.mat');
end