function pls_source = build_eventlock_pls_source(params, analysis_config, bin_size, event_labels, ...
    event_list_catwalk, event_list_ladder, spiketimes_catwalk, spiketimes_ladder, ...
    cluster_ids_catwalk, cluster_ids_ladder, valid_segments_catwalk, valid_segments_ladder, ...
    recording_id_catwalk, recording_id_ladder, mouse_id_catwalk, mouse_id_ladder, ...
    session_id_catwalk, session_id_ladder)
%BUILD_EVENTLOCK_PLS_SOURCE Build the shared PSTH export consumed by PLS analyses.

conditions = {'catwalk', 'ladder'};
n_animals = max([numel(event_list_catwalk), numel(event_list_ladder), 1]);
empty_entry = local_empty_pls_entry();
data = repmat(empty_entry, numel(conditions), n_animals);

for animal_idx = 1:n_animals
    data(1, animal_idx) = local_make_pls_entry('catwalk', animal_idx, event_list_catwalk, spiketimes_catwalk, ...
        cluster_ids_catwalk, valid_segments_catwalk, recording_id_catwalk, mouse_id_catwalk, session_id_catwalk);
    data(2, animal_idx) = local_make_pls_entry('ladder', animal_idx, event_list_ladder, spiketimes_ladder, ...
        cluster_ids_ladder, valid_segments_ladder, recording_id_ladder, mouse_id_ladder, session_id_ladder);
end

pls_source = struct();
pls_source.created_by = 'Analysis_kinematic_vs_ephys_v5_eventLockPSTH2';
pls_source.created_on = char(datetime('now'));
pls_source.source_script = 'Analysis_kinematic_vs_ephys_v5_eventLockPSTH2.m';
pls_source.conditions = conditions;
pls_source.behaviour_names = event_labels;
pls_source.behaviour_indices = analysis_config.behaviourIndices;
pls_source.all_behaviour_names = analysis_config.allOnsetLabels;
pls_source.observation_names = analysis_config.observationLabels;
pls_source.sr = 1 / bin_size;
pls_source.binSize = bin_size;
pls_source.n_animals = n_animals;
pls_source.data = data;
pls_source.config = struct( ...
    'params', params, ...
    'psthRuntime', analysis_config, ...
    'randomSeed', analysis_config.randomSeed, ...
    'recordingIndices', analysis_config.recordingIndices, ...
    'conditionIndices', analysis_config.conditionIndices, ...
    'behaviourIndices', analysis_config.behaviourIndices, ...
    'pauseExclusionEnabled', analysis_config.pauseExclusionEnabled, ...
    'pauseSpeedThreshold', analysis_config.pauseSpeedThreshold, ...
    'pauseMinDurationSeconds', analysis_config.pauseMinDurationSeconds, ...
    'spikeCountBinSize', analysis_config.spikeCountBinSize);
end

function entry = local_make_pls_entry(condition_name, animal_idx, event_list_cell, spiketimes_cell, ...
    cluster_ids_cell, valid_segments_cell, recording_id_cell, mouse_id_cell, session_id_cell)

entry = local_empty_pls_entry();
entry.condition = condition_name;
entry.animal_idx = animal_idx;

if animal_idx <= numel(event_list_cell) && ~isempty(event_list_cell{animal_idx})
    entry.eventList = event_list_cell{animal_idx};
end
if animal_idx <= numel(spiketimes_cell) && ~isempty(spiketimes_cell{animal_idx})
    entry.spiketimes = spiketimes_cell{animal_idx};
end
if animal_idx <= numel(cluster_ids_cell) && ~isempty(cluster_ids_cell{animal_idx})
    entry.cluster_ids = cluster_ids_cell{animal_idx};
end
if animal_idx <= numel(valid_segments_cell) && ~isempty(valid_segments_cell{animal_idx})
    entry.validTimeSegments = valid_segments_cell{animal_idx};
end
if animal_idx <= numel(recording_id_cell) && ~isempty(recording_id_cell{animal_idx})
    entry.recording_id = recording_id_cell{animal_idx};
end
if animal_idx <= numel(mouse_id_cell) && ~isempty(mouse_id_cell{animal_idx})
    entry.mouse_id = mouse_id_cell{animal_idx};
end
if animal_idx <= numel(session_id_cell) && ~isempty(session_id_cell{animal_idx})
    entry.session_id = session_id_cell{animal_idx};
end
end

function entry = local_empty_pls_entry()
entry = struct('eventList', [], 'spiketimes', {{}}, 'cluster_ids', [], ...
    'validTimeSegments', [], 'recording_id', NaN, 'mouse_id', NaN, ...
    'session_id', NaN, 'condition', '', 'animal_idx', NaN);
end