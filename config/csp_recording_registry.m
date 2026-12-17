%% CSP_RECORDING_REGISTRY Authoritative recording registry, hand-edited.
%
%   R = csp_recording_registry()  returns a struct array, one element per
%   unique sorted-spike recording root.
%
% This file is CONFIG, not code: it is the one place where a recording, its
% trials, and its per-recording quirks are declared. Read it through
% csp_recordings(), which validates it and adds derived fields.
%
% ---------------------------------------------------------------------------
% IDENTIFIERS
% ---------------------------------------------------------------------------
% There is exactly ONE canonical identifier for a recording:
%
%   recording_id = 'm<mouse>_s<session>'      e.g. 'm0023_s01'
%
% and exactly ONE canonical identifier for a unit of analysis:
%
%   dataset_id   = '<recording_id>_<condition>'   e.g. 'm0023_s01_runway'
%
% Both are stable strings. They do not depend on position in any list, so
% adding or removing a recording never renames another one.
%
% ---------------------------------------------------------------------------
% FIELDS
% ---------------------------------------------------------------------------
%   recording_id   canonical id, 'm<mouse>_s<session>'
%   mouse_id       char, zero-padded, leading zeros are significant ('0022')
%   session_id     char, zero-padded ('01')
%   source_folder  folder name under <data_root>/source/recordings/
%   conditions     struct; one field per condition present for this recording
%       .trials              trials to include, in acquisition numbering
%       .trials_known_missing  trials absent from source/ (see manifests/
%                              missing_files.tsv). Declared so the Dataset
%                              builder can distinguish an expected absence from
%                              a silently lost file.
%       .ttl_trial_offset    subtracted from the trial number when indexing
%                            ttl_mocap onsets.
%   trial_windows  struct, field 't<trial>' -> [start end] seconds. Trial
%                  numbers are unique within a recording, so this needs no
%                  condition key.
%   step_peak_overrides  struct array; per-trial step-detection overrides.
%   depth_column   metadata column holding this recording's depth value.
%
% Author: Charlotte Bichara

function R = csp_recording_registry()
    %% start from an empty 0x1 struct array of the canonical shape
    R = repmat(local_blank(), 0, 1);

    %% m0022_s01 -- runway only
    r = local_blank();
    r.mouse_id      = '0022';
    r.session_id    = '01';
    r.source_folder = 'rec001_mouse0022_session01';
    r.conditions.runway = local_condition(4:13);
    R(end+1) = r;

    %% m0026_s01 -- runway, with per-trial window and step-peak overrides
    r = local_blank();
    r.mouse_id      = '0026';
    r.session_id    = '01';
    r.source_folder = 'rec008_mouse0026_session01';
    r.conditions.runway = local_condition([2, 3, 6, 7, 8, 10]);
    r.trial_windows.t2  = [30, 32];
    r.trial_windows.t3  = [35.3, 39];
    r.trial_windows.t6  = [53.9, 57];
    r.trial_windows.t7  = [45.5, 50];
    r.trial_windows.t8  = [41.3, 42.5];
    r.trial_windows.t10 = [20.7, 26];
    r.step_peak_overrides = local_step_peak_override('runway', 7, 10, 5);
    R(end+1) = r;

    %% m0026_s03 -- ladder only
    r = local_blank();
    r.mouse_id      = '0026';
    r.session_id    = '03';
    r.source_folder = 'rec010_mouse0026_session03';
    r.conditions.ladder = local_condition([4, 7, 10, 13, 14, 15, 16]);
    r.trial_windows.t7  = [59.4, 65];
    r.trial_windows.t16 = [9.6, 14];
    R(end+1) = r;

    %% m0031_s02 -- runway and ladder, ladder has a known-missing trial and TTL offset
    r = local_blank();
    r.mouse_id      = '0031';
    r.session_id    = '02';
    r.source_folder = 'rec016_mouse0031_session02';
    r.conditions.runway = local_condition([1:6, 9:13]);
    r.conditions.ladder  = local_condition([21:25, 30:31], [23, 24], 11);
    r.trial_windows.t3  = [11.6, 13.5];
    r.trial_windows.t4  = [0.005, 5];
    R(end+1) = r;

    %% m0041_s02 -- runway and ladder, runway has a known-missing trial
    r = local_blank();
    r.mouse_id      = '0041';
    r.session_id    = '02';
    r.source_folder = 'rec018_mouse0041_session02';
    r.conditions.runway = local_condition([4:11, 13, 15:18, 20], 7);
    r.conditions.ladder  = local_condition([24, 25, 27:29, 31:34]);
    R(end+1) = r;

    %% m0023_s01 -- runway only
    r = local_blank();
    r.mouse_id      = '0023';
    r.session_id    = '01';
    r.source_folder = 'rec019_mouse0023_session01';
    r.conditions.runway = local_condition([1:7, 10]);
    r.trial_windows.t4 = [16, 20];
    r.trial_windows.t5 = [10.8, 19];
    r.trial_windows.t7 = [11.6, 13.5];
    R(end+1) = r;

    %% m0023_s03 -- ladder only, with a known-missing trial
    r = local_blank();
    r.mouse_id      = '0023';
    r.session_id    = '03';
    r.source_folder = 'rec020_mouse0023_session03';
    r.conditions.ladder = local_condition(1:16, 6);
    r.trial_windows.t1  = [8, 23];
    r.trial_windows.t2  = [25.5, 30];
    r.trial_windows.t3  = [6, 15];
    r.trial_windows.t5  = [44, 51];
    r.trial_windows.t7  = [28, 34];
    r.trial_windows.t8  = [5, 15];
    r.trial_windows.t10 = [18, 23];
    r.trial_windows.t12 = [7, 11];
    r.trial_windows.t13 = [6, 13];
    r.trial_windows.t15 = [11, 14];
    R(end+1) = r;

    %% m0040_s02 -- runway and ladder, runway has a known-missing trial
    r = local_blank();
    r.mouse_id      = '0040';
    r.session_id    = '02';
    r.source_folder = 'rec021_mouse0040_session02';
    r.conditions.runway = local_condition(1:12, 5);
    r.conditions.ladder  = local_condition(13:21);
    r.trial_windows.t4  = [6.4, 7.5];
    r.trial_windows.t14 = [5, 7];
    R(end+1) = r;

    %% m8518_s03 -- runway and ladder, ladder has known-missing trials and its own depth column
    r = local_blank();
    r.mouse_id      = '8518';
    r.session_id    = '03';
    r.source_folder = 'rec023_mouse8518_session03';
    r.conditions.runway = local_condition([1:5, 7:10]);
    r.conditions.ladder  = local_condition(21:26, [24, 25]);
    r.depth_column  = 7;
    R(end+1) = r;

    %% derive recording_id for every row from mouse_id + session_id
    for i = 1:numel(R)
        R(i).recording_id = sprintf('m%s_s%s', R(i).mouse_id, R(i).session_id);
    end
end

%% LOCAL_BLANK One recording row with every field at its default/empty value.
function r = local_blank()
    r = struct( ...
        'recording_id',       '', ...
        'mouse_id',           '', ...
        'session_id',         '', ...
        'source_folder',      '', ...
        'conditions',         struct(), ...
        'trial_windows',      struct(), ...
        'step_peak_overrides', local_empty_override(), ...
        'depth_column',       5);
end

%% LOCAL_CONDITION One condition's trial list, known-missing trials, and TTL offset.
function c = local_condition(trials, known_missing, ttl_trial_offset)
    if nargin < 2; known_missing = []; end
    if nargin < 3; ttl_trial_offset = 0; end
    c = struct( ...
        'trials',              trials(:)', ...
        'trials_known_missing', known_missing(:)', ...
        'ttl_trial_offset',    ttl_trial_offset);
end

%% LOCAL_EMPTY_OVERRIDE A 0x0 step_peak_overrides struct array of the right shape.
function s = local_empty_override()
    s = struct('condition', {}, 'trial', {}, 'prominence', {}, 'min_distance', {});
end

%% LOCAL_STEP_PEAK_OVERRIDE One per-trial step-detection override row.
function s = local_step_peak_override(condition, trial, prominence, min_distance)
    s = local_empty_override();
    s(1) = struct('condition', condition, 'trial', trial, ...
        'prominence', prominence, 'min_distance', min_distance);
end
