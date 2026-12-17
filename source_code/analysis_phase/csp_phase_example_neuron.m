%% CSP_PHASE_EXAMPLE_NEURON Step-cycle raster, firing-rate profile and phase vectors of one neuron.
%
%   ex = csp_phase_example_neuron(stepX, stepTime, spikes, refStep, seed)
%   ex = csp_phase_example_neuron(..., 'n_bins', 50)
%
% Pure computation, no I/O. The data behind the "warped raster / firing-rate /
% polar" example panels of one neuron. The steps are warped onto the reference
% step exactly as csp_phase_dtw_lock does (same normalisation, same DTW, same
% nearest-sample rule for a spike), so the example agrees with the neuron's
% locking statistics.
%
% INPUT
%   stepX      cell (nSteps x 1), X foot trace of each step
%   stepTime   cell (nSteps x 1), time of each sample, on the clock of the spikes
%   spikes     cell (nSteps x 1), the neuron's spike times inside each step
%   refStep    reference step, in the form csp_load_dtw_reference returns
%   seed       scalar seed of the one shuffle drawn for the polar panel
%
% OUTPUT (struct)
%   .step_phases     cell (nSteps x 1), phase (0-1) of every spike of each step
%   .phases          all spike phases pooled
%   .bin_edges       1 x (n_bins + 1) phase bin edges
%   .rate_hz         1 x n_bins firing rate by phase: spikes / time spent in the bin
%   .real_vector     [mean angle (rad, 0-2pi), resultant length] of the real spikes
%   .shuffle_phases  phases of the one shuffle (each step's spikes shifted
%                    circularly by a random fraction of its duration)
%   .shuffle_vector  the same two numbers for the shuffle
%   .n_steps, .n_spikes
%
% Author: Charlotte Bichara

function ex = csp_phase_example_neuron(stepX, stepTime, spikes, refStep, seed, opts)
    arguments
        stepX cell
        stepTime cell
        spikes cell
        refStep (:,1) double
        seed (1,1) double
        opts.n_bins (1,1) double = 50
    end

    %% normalise the reference step and downsample it by 2, as csp_phase_dtw_lock does
    refStep = refStep - min(refStep);
    refStep = refStep ./ max(refStep);
    refStep = resample(refStep, 1, 2);
    refLen = length(refStep);
    nSteps = numel(stepX);

    %% warp every step onto the reference: one phase per time sample
    phaseOfSample = cell(nSteps, 1);
    sampleEdges = cell(nSteps, 1);
    sampleDt = cell(nSteps, 1);
    for i = 1:nSteps
        x = stepX{i} - min(stepX{i});
        x = x ./ max(x);
        [~, ix, iy] = dtw(x, refStep);
        % phase of sample k = reference index of the first path entry on k
        phaseOfSample{i} = nan(numel(x), 1);
        [firstK, firstRow] = unique(ix, 'first');
        phaseOfSample{i}(firstK) = iy(firstRow) / refLen;
        t = stepTime{i}(:);
        sampleEdges{i} = [-Inf; (t(1:end-1) + t(2:end)) / 2; Inf];
        sampleDt{i} = [diff(t); median(diff(t))];
    end

    %% real spikes -> phases, step by step
    stepPhases = cell(nSteps, 1);
    for i = 1:nSteps
        stepPhases{i} = local_phase(spikes{i}, sampleEdges{i}, phaseOfSample{i});
    end
    phases = vertcat(stepPhases{:});

    %% firing rate by phase: spikes per bin over the time the steps spend in that bin
    binEdges = linspace(0, 1, opts.n_bins + 1);
    spikeCounts = histcounts(phases, binEdges);
    occupancy = zeros(1, opts.n_bins);
    for i = 1:nSteps
        valid = ~isnan(phaseOfSample{i});
        occupancy = occupancy + accumarray(min(opts.n_bins, 1 + floor(phaseOfSample{i}(valid) * opts.n_bins)), ...
            sampleDt{i}(valid), [opts.n_bins, 1])';
    end
    rateHz = spikeCounts ./ occupancy;

    %% one time-preserving shuffle, as in csp_phase_dtw_lock
    stream = RandStream('twister', 'Seed', seed);
    t0 = cellfun(@(t) t(1), stepTime);
    duration = cellfun(@(t) t(end), stepTime) - t0;
    shufflePhases = cell(nSteps, 1);
    for i = 1:nSteps
        shift = rand(stream) * duration(i);
        shiftedSpikes = mod(spikes{i} - t0(i) + shift, duration(i)) + t0(i);
        shufflePhases{i} = local_phase(shiftedSpikes, sampleEdges{i}, phaseOfSample{i});
    end
    shuffled = vertcat(shufflePhases{:});

    %% assemble
    ex = struct('step_phases', {stepPhases}, 'phases', phases, 'bin_edges', binEdges, ...
        'rate_hz', rateHz, 'real_vector', local_vector(phases), ...
        'shuffle_phases', shuffled, 'shuffle_vector', local_vector(shuffled), ...
        'n_steps', nSteps, 'n_spikes', numel(phases));
end

%% LOCAL_PHASE Phase of each spike: that of the nearest time sample of its step.
function phase = local_phase(spikeTimes, edges, phaseOfSample)
    if isempty(spikeTimes)
        phase = zeros(0, 1);
        return
    end
    idx = discretize(spikeTimes(:), edges);
    phase = phaseOfSample(idx);
    phase = phase(~isnan(phase));
end

%% LOCAL_VECTOR Mean angle (0 to 2pi) and resultant length of a set of phases.
function v = local_vector(phases)
    if isempty(phases)
        v = [NaN, NaN];
        return
    end
    m = mean(exp(1i * 2 * pi * phases));
    mu = angle(m);
    if mu < 0
        mu = mu + 2 * pi;
    end
    v = [mu, abs(m)];
end
