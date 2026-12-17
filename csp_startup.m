%% CSP_STARTUP Put the restructured codebase on the MATLAB path.
%
%   run('csp_startup')   from the project root, once per session.
%
% Adds ONLY what the locomotor pipeline needs:
%   config/                 registry + parameter presets
%   source_code/*/          the layered pipeline
%   paper_figures/          figure entry points
%   tests/
%   external/{spikes,npy-matlab}   third-party readers
%
% It deliberately does NOT genpath the whole repo, and every function carries the
% csp_ prefix, so nothing in this project can collide with a toolbox or with
% leftover code on a user's path.
%
% Author: Charlotte Bichara, Antoine Valera

function csp_startup()
    %% locate the project root
    % mfilename('fullpath') resolves relative to this file regardless of the
    % caller's current directory.
    root = fileparts(mfilename('fullpath'));

    %% list the project's own layered folders, in no particular order
    folders = { ...
        fullfile(root, 'config'), ...
        fullfile(root, 'source_code', 'infrastructure'), ...
        fullfile(root, 'source_code', 'recording_registry'), ...
        fullfile(root, 'source_code', 'source_data_ingestion'), ...
        fullfile(root, 'source_code', 'dataset_preparation'), ...
        fullfile(root, 'source_code', 'analysis_pls'), ...
        fullfile(root, 'source_code', 'analysis_psth'), ...
        fullfile(root, 'source_code', 'analysis_phase'), ...
        fullfile(root, 'source_code', 'analysis_opto'), ...
        fullfile(root, 'source_code', 'statistics'), ...
        fullfile(root, 'source_code', 'figure_generation'), ...
        fullfile(root, 'paper_figures'), ...
        fullfile(root, 'tests')};

    %% add each folder that actually exists
    for i = 1:numel(folders)
        if isfolder(folders{i})
            addpath(folders{i});
        end
    end

    %% add vendored third-party readers with genpath
    % These are vendored as-is, so their own internal subfolder layout is
    % added wholesale rather than picked apart like the project's own layers.
    external = fullfile(root, 'external');
    for name = {'spikes', 'npy-matlab'}
        dep = fullfile(external, name{1});
        if isfolder(dep)
            addpath(genpath(dep));
        end
    end

    fprintf('csp_startup: path configured from %s\n', root);
end
