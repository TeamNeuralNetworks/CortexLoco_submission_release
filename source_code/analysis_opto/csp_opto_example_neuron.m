%% CSP_OPTO_EXAMPLE_NEURON Laser-aligned raster and smoothed PSTH of one unit.
%
%   ex = csp_opto_example_neuron(spikeTimes, laserOnsets)
%   ex = csp_opto_example_neuron(spikeTimes, laserOnsets, 'window_s', [-0.1 0.3])
%
% SPIKETIMES (s) and LASER_ONSETS (s) are on the recording's ephys clock. The
% spikes are binned at 0.1 ms around every laser onset (psthAndBA of the cortex-lab
% spikes toolbox), and the PSTH is the trial mean of the binned counts smoothed
% with a Gaussian (gausswin of round(6 * smooth_ms) points, alpha 3, sum 1), in
% Hz. These are the settings of the manuscript's raster/PSTH panel
% (Analysis_optotagging.m), a wider window than the one used for tagging.
%
% OUTPUT (struct)
%   bins_s          bin centres (s)
%   psth_hz         smoothed mean rate across pulses (1 x nBins)
%   spike_time_s    spike time relative to its pulse, one entry per spike
%   spike_trial     pulse number of each spike
%   n_pulses        number of laser pulses
%   window_s        analysis window used
%
% Author: Charlotte Bichara

function ex = csp_opto_example_neuron(spikeTimes, laserOnsets, opts)
    arguments
        spikeTimes double
        laserOnsets double
        opts.window_s (1,2) double = [-0.1 0.3]   % seconds around the onset
        opts.bin_s (1,1) double = 0.0001           % 0.1 ms bins
        opts.smooth_ms (1,1) double = 5            % Gaussian width of the PSTH
        opts.smooth_alpha (1,1) double = 3
    end

    %% bin the spikes around every laser onset
    [~, bins, ~, ~, ~, binned] = psthAndBA(spikeTimes(:), laserOnsets(:), ...
        opts.window_s, opts.bin_s);

    %% spike-by-spike raster coordinates (trial and time from the onset)
    [trial, bin] = find(binned);
    spikeTime = bins(bin);

    %% smooth each pulse and average, in Hz
    kernel = gausswin(round(opts.smooth_ms * 6), opts.smooth_alpha);
    kernel = kernel ./ sum(kernel);
    smoothed = conv2(kernel, 1, binned', 'same')' ./ 0.001;

    ex = struct('bins_s', bins(:)', 'psth_hz', mean(smoothed, 1), ...
        'spike_time_s', spikeTime(:), 'spike_trial', trial(:), ...
        'n_pulses', size(binned, 1), 'window_s', opts.window_s);
end
