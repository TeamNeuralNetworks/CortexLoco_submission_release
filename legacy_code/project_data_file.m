function filePath = project_data_file(varargin)
%PROJECT_DATA_FILE Build an absolute path inside the project data folder.
paths = project_paths();
filePath = fullfile(paths.projectDataRoot, varargin{:});
end
