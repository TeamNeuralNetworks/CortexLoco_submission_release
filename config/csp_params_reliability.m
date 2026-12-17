%% CSP_PARAMS_RELIABILITY cleanup_v2's trial-by-trial response-reliability settings.
%
%   p = csp_params_reliability()
%   p = csp_params_reliability('window_ms', 40)
%
% These reproduce the hard-coded constants in cleanup_v2's reliability block
% (Analysis_kinematic_vs_ephys_v5_eventLockPSTH2.m). window_duration_s is kept
% as its own parameter rather than derived as 2 * window_ms / 1000 because
% cleanup_v2 divides by a literal 0.1 s regardless of the window: at the
% default 50 ms half-width the two agree, and anyone changing window_ms has to
% decide deliberately whether the rate divisor moves with it.
%
% Author: Charlotte Bichara

function p = csp_params_reliability(varargin)
    p = struct();
    p.window_ms = 50;
    p.window_duration_s = 0.1;
    p.adjacent_window_multiplier = 3;
    p.min_adjacent_rate_hz = 1e-6;

    % true: compute reliability on the legacy axis WITHOUT segments that hold no
    % step event (the manuscript's corrected axis). false: the Dataset's legacy
    % axis as stored, which keeps them and shifts later events by up to half a bin.
    p.drop_segments_without_events = true;
    p.compatibility_target = ...
        'cleanup_v2/analysis/kinematic_ephys/Analysis_kinematic_vs_ephys_v5_eventLockPSTH2.m';

    if mod(numel(varargin), 2) ~= 0
        error('csp_params_reliability:badOverrides', ...
            'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_reliability:unknownParam', ...
                'Unknown parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end
