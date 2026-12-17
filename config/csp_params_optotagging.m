%% CSP_PARAMS_OPTOTAGGING check_optotagging.m's fixed settings and tagging criteria.
%
%   p = csp_params_optotagging()
%   p = csp_params_optotagging('max_latency_s', 0.006)
%
% These are the literal constants of the manuscript's check_optotagging.m. The
% response and baseline windows are given in seconds around the laser onset; the
% script indexed the 0.1 ms-bin PSTH directly (bins 1:150 and 500:650), which
% these windows reproduce: the PSTH runs from -50 ms, so bin 1 is -50 ms and
% bin 501 is the onset.
%
% A neuron is tagged when it responds within max_latency_s with a latency that
% barely varies from trial to trial: mean first-spike latency below
% max_latency_s, a response above baseline + responsive_sd baseline SDs, a spike
% in the first-spike window on more than min_reliability of the trials, and a
% latency SD below max_latency_sd_s. A responsive neuron that fails those tests
% is "indirect" (driven, not directly light-activated).
%
% Author: Charlotte Bichara

function p = csp_params_optotagging(varargin)
    p = struct();

    %% PSTH around each laser onset
    p.window_s = [-0.05 0.1];        % seconds around the onset
    p.bin_s = 0.0001;                % 0.1 ms bins
    p.smooth_ms = 5;                 % Gaussian smoothing width (gausswin of round(6*ms) points, alpha 3)
    p.smooth_alpha = 3;

    %% first-spike latency
    p.artifact_s = 0.002;            % ignore everything before this after the onset
    p.first_spike_window_s = [0.002 0.01];

    %% responsiveness against the pre-stimulus baseline
    p.baseline_bins = [1 150];       % first 15 ms of the PSTH (-50 to -35 ms)
    p.response_bins = [500 650];     % from the onset to about 15 ms after it
    p.responsive_sd = 2;             % response mean above baseline mean + this many SDs
    p.inhibited_sd = 1;              % response mean below baseline mean - this many SDs

    %% tagging criteria
    p.max_latency_s = 0.007;
    p.min_reliability = 0.2;
    p.max_latency_sd_s = 0.003;

    p.cluster_quality = 'good';      % curated good units, as cgs == 2
    p.compatibility_target = 'legacy_code/functions/check_optotagging.m';

    if mod(numel(varargin), 2) ~= 0
        error('csp_params_optotagging:badOverrides', ...
            'Overrides must be name/value pairs.');
    end
    for i = 1:2:numel(varargin)
        name = char(varargin{i});
        if ~isfield(p, name)
            error('csp_params_optotagging:unknownParam', ...
                'Unknown parameter ''%s''.', name);
        end
        p.(name) = varargin{i+1};
    end
end
