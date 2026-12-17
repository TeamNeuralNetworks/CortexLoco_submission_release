%% CSP_SPIKE_RATE_MATRIX Aligned spike times -> smoothed rate matrix.
%
%   X = csp_spike_rate_matrix(ds.spiketimes, numel(ds.time), ds.sr, 1)
%   X = csp_spike_rate_matrix(ds.spiketimes, numel(ds.time), ds.sr, kernel)
%
% INPUTS
%   spiketimes   N x 1 cell of aligned spike times (s), e.g. ds.spiketimes
%   nTimepoints  number of bins on the shared time base, numel(ds.time)
%   sr           shared time base sampling rate (Hz), ds.sr
%   kernel       scalar 1 for an unsmoothed rate, or a kernel from
%                csp_causal_kernel for causal smoothing
%
% OUTPUT
%   X            nTimepoints x N rate matrix
%
% Derived on demand rather than stored on the Dataset: it is a deterministic
% function of the Dataset plus a kernel choice, and the kernel belongs to the
% analysis, not to the data.
%
% Author: Charlotte Bichara

function X = csp_spike_rate_matrix(spiketimes, nTimepoints, sr, kernel)
    arguments
        spiketimes cell
        nTimepoints (1,1) double {mustBeInteger, mustBePositive}
        sr (1,1) double {mustBePositive}
        kernel = 1
    end

    %% bin spikes into a rate per neuron, then causally smooth if a kernel was given
    nNeurons = numel(spiketimes);
    edges = (0:nTimepoints) / sr;
    X = zeros(nTimepoints, nNeurons);

    for ni = 1:nNeurons
        counts = histcounts(spiketimes{ni}, edges)';
        rate = counts * sr;
        if isscalar(kernel)
            X(:, ni) = rate;
        else
            smoothed = conv(rate, kernel(:), 'full');
            X(:, ni) = smoothed(1:nTimepoints);
        end
    end
end
