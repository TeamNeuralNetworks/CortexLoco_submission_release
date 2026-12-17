%% CSP_LOAD_PHASE_MATRICES Load the frozen phase-binned firing-rate maps and their shuffled nulls.
%
%   matrices = csp_load_phase_matrices(params)
%
% PARAMS is csp_params_phase_compare(). The file holds, per task, one cell per
% recording slot of [neurons x phase bins] firing-rate maps and the matching
% shuffled profiles ([shuffles x bins] per neuron), one entry per iteration.
% A relative params.matrices_file is resolved against <data_root>/results.
%
% OUTPUT  struct with fields maps_runway, maps_ladder, null_runway, null_ladder,
%         each a {iteration}{slot} cell (runway = the manuscript's catwalk).
%
% Author: Charlotte Bichara

function matrices = csp_load_phase_matrices(params)
    arguments
        params struct
    end

    %% resolve the file
    file = params.matrices_file;
    if isempty(fileparts(file)) || ~isfolder(fileparts(file))
        p = csp_paths();
        file = fullfile(p.dataRoot, 'results', file);
    end
    if ~isfile(file)
        error('csp_load_phase_matrices:noFile', ...
            'Phase matrices not found: %s (params.matrices_file).', file);
    end

    %% read and rename the four variables
    loaded = load(file, 'Maps_all_rec_catwalk_iter', 'Maps_all_rec_ladder_iter', ...
        'nullDistributions_cat_iter', 'nullDistributions_lad_iter');
    matrices = struct( ...
        'maps_runway', {loaded.Maps_all_rec_catwalk_iter}, ...
        'maps_ladder', {loaded.Maps_all_rec_ladder_iter}, ...
        'null_runway', {loaded.nullDistributions_cat_iter}, ...
        'null_ladder', {loaded.nullDistributions_lad_iter});
end
