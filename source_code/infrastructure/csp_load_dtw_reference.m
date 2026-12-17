%% CSP_LOAD_DTW_REFERENCE Load the frozen DTW warping reference step of one task.
%
%   refStep = csp_load_dtw_reference(params, taskIndex)
%
% PARAMS is csp_params_phase_dtw(); TASKINDEX is 1 for runway, 2 for ladder. The
% reference (mean right-foot X trace of a step, one per task) was built by the
% manuscript pipeline and is kept as a frozen input under the results root. A
% relative params.reference_file is resolved against <data_root>/results.
%
% The reference was averaged from an earlier step selection than the one the
% locking analysis uses (pause and recording-edge steps were re-selected
% afterwards). It is deliberately used as frozen; see csp_params_phase_dtw.
%
% Author: Charlotte Bichara

function refStep = csp_load_dtw_reference(params, taskIndex)
    arguments
        params struct
        taskIndex (1,1) double {mustBeMember(taskIndex, [1 2])}
    end

    %% resolve the file
    file = params.reference_file;
    if isempty(fileparts(file)) || ~isfolder(fileparts(file))
        p = csp_paths();
        file = fullfile(p.dataRoot, 'results', file);
    end
    if ~isfile(file)
        error('csp_load_dtw_reference:noReference', ...
            'Warping reference not found: %s (params.reference_file).', file);
    end

    %% read the task's reference as a column
    loaded = load(file, params.reference_variable);
    refStep = loaded.(params.reference_variable){taskIndex}(:);
end
