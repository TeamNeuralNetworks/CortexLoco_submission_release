function paths = project_paths()
%PROJECT_PATHS Central path configuration for this project.
projectRoot = fileparts(mfilename('fullpath'));
iniPath = fullfile(projectRoot, 'project_paths.ini');
iniValues = read_project_paths_ini(iniPath);

paths = struct();
paths.projectRoot = projectRoot;
paths.ephysDataRoot = get_ini_value(iniValues, 'ephys_data_root', 'G:\Data');
paths.mocapFilesRoot = get_ini_value(iniValues, 'mocap_files_root', 'G:\Mocap_files');
paths.projectDataRoot = get_ini_value(iniValues, 'project_data_root', fullfile(projectRoot, 'data'));
paths.externalDependenciesRoot = get_ini_value(iniValues, 'external_dependencies_root', fullfile(projectRoot, 'external'));
paths.intanPipelinePath = get_ini_value(iniValues, 'intan_pipeline_path', '');
paths.mocapAnalysisCodePath = get_ini_value(iniValues, 'mocap_analysis_code_path', '');
paths.probeFile = get_ini_value(iniValues, 'probe_file', '');
paths.kilosort3Path = get_ini_value(iniValues, 'kilosort3_path', 'C:\Kilosort-3.0.2');
paths.spikesRepoRoot = get_ini_value(iniValues, 'spikes_repo_root', fullfile(paths.externalDependenciesRoot, 'spikes'));
paths.npyMatlabRepoRoot = get_ini_value(iniValues, 'npy_matlab_repo_root', fullfile(paths.externalDependenciesRoot, 'npy-matlab'));
paths.histologyContourRoot = get_ini_value(iniValues, 'histology_contour_root', '');
paths.extraAnalysisRoot = get_ini_value(iniValues, 'extra_analysis_root', '');
paths.spikesortingResultsRoot = fullfile(paths.ephysDataRoot, 'spikesorting_results');
paths.concatenatedSignalsRoot = fullfile(paths.ephysDataRoot, 'concatenated_signals');
paths.plotsRoot = fullfile(paths.projectDataRoot, 'plots');

if ~isfolder(paths.projectDataRoot)
    mkdir(paths.projectDataRoot);
end
end

function iniValues = read_project_paths_ini(iniPath)
iniValues = struct();
if ~isfile(iniPath)
    return
end

iniText = fileread(iniPath);
iniLines = regexp(iniText, '\r\n|\n|\r', 'split');

for lineIndex = 1:numel(iniLines)
    currentLine = strtrim(iniLines{lineIndex});
    if isempty(currentLine) || startsWith(currentLine, '#') || startsWith(currentLine, ';')
        continue
    end
    if startsWith(currentLine, '[') && endsWith(currentLine, ']')
        continue
    end

    separatorIndex = strfind(currentLine, '=');
    if isempty(separatorIndex)
        continue
    end

    keyName = strtrim(currentLine(1:separatorIndex(1)-1));
    keyValue = strtrim(currentLine(separatorIndex(1)+1:end));
    keyValue = strip_optional_quotes(keyValue);
    if ~isempty(keyName)
        iniValues.(matlab.lang.makeValidName(keyName)) = keyValue;
    end
end
end

function keyValue = get_ini_value(iniValues, keyName, defaultValue)
fieldName = matlab.lang.makeValidName(keyName);
if isfield(iniValues, fieldName) && ~(isempty(iniValues.(fieldName)) && ~isempty(defaultValue))
    keyValue = iniValues.(fieldName);
else
    keyValue = defaultValue;
end
end

function keyValue = strip_optional_quotes(keyValue)
if numel(keyValue) >= 2
    firstChar = keyValue(1);
    lastChar = keyValue(end);
    if (firstChar == '''' && lastChar == '''') || (firstChar == '"' && lastChar == '"')
        keyValue = keyValue(2:end-1);
    end
end
end
