%% CSP_PARAMS_PHASE_COMPARE Parameters for the runway-vs-ladder phase comparisons.
%
%   p = csp_params_phase_compare()
%   p = csp_params_phase_compare('stride_mod_threshold', 40)
%
% Defaults reproduce the manuscript's step-cycle comparisons (legacy_code
% Analysis_stride_mod and Analysis_phase_Lock6): stride modulation of the
% phase-binned firing rate, how many neurons are phase locked in each task, and
% whether the preferred phases and the locking amplitudes differ between tasks.
%
% Author: Charlotte Bichara

function p = csp_params_phase_compare(varargin)
    p = struct();

    %% frozen inputs (relative to <data_root>/results, or absolute)
    p.matrices_file = 'matrixes_FR_and_Null_iter1_onNOStepsSelection_DTW.mat';
    p.ref_table_file = 'eventlock_psth_table_4eventsPAPER2.mat';

    %% slot -> recording number of the frozen matrices (index = slot, 0 = no recording)
    % Same lists as the manuscript analysis; slot k of the matrices is recording
    % p.recordings_runway(k) in the table's Recording column.
    p.recordings_runway = [1, 8, 16, 18, 19, 21, 23];
    p.recordings_ladder = [0, 10, 16, 18, 20, 21, 23];

    %% stride modulation of the phase-binned firing rate
    p.peak_window_divisor = 12;     % the peak is averaged over +/- nBins/12 bins around the maximum
    p.baseline_fraction = 1/3;      % baseline = mean of the lowest third of the bins
    p.stride_mod_threshold = 50;    % modulation index (%) above which a neuron is stride modulated
    p.z_threshold = 1.96;           % |z| of the peak against the shuffled profile

    %% neuron inclusion and significance
    p.min_spikes = 20;              % numSPK_allsteps; stride modulation needs strictly more, the others at least this
    p.alpha = 0.05;                 % phase-locking significance (Phaselock_metricP)

    %% paired neurons (recorded in the same session in both tasks)
    p.shift_threshold_deg = 60;     % a runway-to-ladder preferred-phase shift above this counts as large

    %% apply caller overrides on top of the defaults
    p = local_apply_overrides(p, varargin{:});
end

%% LOCAL_APPLY_OVERRIDES Validate and apply name/value overrides in place.
function p = local_apply_overrides(p, varargin)
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_phase_compare:badOverrides', 'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_phase_compare:unknownParam', ...
                'Unknown phase_compare parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end
