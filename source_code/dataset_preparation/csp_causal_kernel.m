%% CSP_CAUSAL_KERNEL Asymmetric causal smoothing kernel.
%
%   kernel = csp_causal_kernel(tauRise, tauDecay, kernelLength)
%   kernel = csp_causal_kernel(tauRise, tauDecay, kernelLength, 'peak')
%
%   kernel(t) = (1 - exp(-t/tauRise)) .* exp(-t/tauDecay)
%
% All taus and lengths are in SAMPLES of the analysis time base.
%
% The same kernel is applied to spike trains and to behaviour events, so the
% two are filtered identically and no directional bias is introduced into the
% lag estimates. Do not smooth one side only.
%
% normalization
%   'sum'  (default) sums to 1  -> preserves rate units
%   'peak'           peaks at 1 -> preserves delta units
%
% Author: Charlotte Bichara

function kernel = csp_causal_kernel(tauRise, tauDecay, kernelLength, normalization)
    arguments
        tauRise (1,1) double {mustBePositive}
        tauDecay (1,1) double {mustBePositive}
        kernelLength (1,1) double {mustBeInteger, mustBePositive}
        normalization (1,:) char {mustBeMember(normalization, {'sum', 'peak'})} = 'sum'
    end

    %% build the raw asymmetric shape
    t = (0:kernelLength - 1)';
    kernel = (1 - exp(-t / tauRise)) .* exp(-t / tauDecay);

    %% normalize as requested
    switch normalization
        case 'sum'
            kernel = kernel / sum(kernel);
        case 'peak'
            kernel = kernel / max(kernel);
    end
end
