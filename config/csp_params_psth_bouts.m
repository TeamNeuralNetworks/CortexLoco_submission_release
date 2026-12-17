%% CSP_PARAMS_PSTH_BOUTS Quiet-boundary diagnostic parameters.
%
% Separate from csp_params_psth so changing a display/selection threshold does
% not invalidate or rerun the inferential PSTH surrogates.
%
% Author: Charlotte Bichara

function p = csp_params_psth_bouts(varargin)
    %% defaults
    p = struct('quiet_min_s', 1.0, 'quiet_max_event_gap_s', 0.5, ...
        'quiet_speed_threshold', 50, 'quiet_view_pre_s', 2.0, ...
        'quiet_view_post_s', 0.6);

    %% apply caller overrides on top of the defaults
    if mod(numel(varargin), 2) ~= 0
        error('csp_params_psth_bouts:badOverrides', ...
            'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_psth_bouts:unknownParam', ...
                'Unknown parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end
