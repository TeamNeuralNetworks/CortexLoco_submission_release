%% CSP_PHASE_DTW_LOCK Phase locking of one neuron to the DTW-warped step cycle.
%
%   out = csp_phase_dtw_lock(stepX, stepTime, spikes, refStep, nShuffle, minSpikes, seed)
%
% Pure computation, no I/O. Port of legacy_code/functions/PhaseLock_DTW.m,
% same arithmetic and the same random draws.
%
% Every step's X foot trace is normalised to [0, 1] and warped onto the reference
% step by dynamic time warping, which turns each time sample into a phase of the
% reference cycle. A spike takes the phase of the sample nearest to it. The
% resultant length of the spike phases is the locking strength; the p-value is the
% share of shuffles whose resultant reaches it. Each shuffle shifts every step's
% spikes circularly by a random fraction of that step's duration, so the spike
% count per step is kept and only their alignment to the movement is destroyed.
%
% RANDOM DRAWS. One rand per step per shuffle, in the order the steps are given,
% including steps without spikes -- which is what keeps the stream aligned with
% the manuscript analysis. The caller must therefore pass the steps in the
% manuscript's order (ascending length, stable).
%
% INPUT
%   stepX      cell (nSteps x 1), X foot trace of each step
%   stepTime   cell (nSteps x 1), time of each sample, on the same clock as spikes
%   spikes     cell (nSteps x 1), the neuron's spike times inside each step
%   refStep    reference step, already in the form PhaseLock_DTW receives
%   nShuffle   number of shuffles
%   minSpikes  minimum number of spikes inside steps for the neuron to be scored
%   seed       scalar seed of the Mersenne twister stream
%
% OUTPUT (struct)
%   .locking .p_value .preferred_phase .zscore .n_spikes .shuffle_locking
%   all NaN when the neuron has fewer than minSpikes spikes inside steps.
%
% Author: Charlotte Bichara

function out = csp_phase_dtw_lock(stepX, stepTime, spikes, refStep, nShuffle, minSpikes, seed)
    arguments
        stepX cell
        stepTime cell
        spikes cell
        refStep (:,1) double
        nShuffle (1,1) double
        minSpikes (1,1) double
        seed (1,1) double
    end

    %% normalise the reference step and downsample it by 2, as the manuscript did
    refStep = refStep - min(refStep);
    refStep = refStep ./ max(refStep);
    refStep = resample(refStep, 1, 2);
    refLen = length(refStep);
    nSteps = numel(stepX);

    %% warp every step onto the reference: one phase per time sample
    phaseOfSample = cell(nSteps, 1);
    sampleEdges = cell(nSteps, 1);
    for i = 1:nSteps
        x = stepX{i} - min(stepX{i});
        x = x ./ max(x);
        [~, ix, iy] = dtw(x, refStep);

        % phase of sample k = reference index of the FIRST path entry on k
        phaseOfSample{i} = nan(numel(x), 1);
        [firstK, firstRow] = unique(ix, 'first');
        phaseOfSample{i}(firstK) = iy(firstRow) / refLen;

        % a spike takes the nearest sample. A spike exactly halfway between two
        % samples (common: 30 kHz spike times, 200 Hz samples) goes to the later
        % one; the manuscript's min() broke such ties by floating-point noise, so
        % a handful of spikes can land one sample away from the frozen table.
        t = stepTime{i}(:);
        sampleEdges{i} = [-Inf; (t(1:end-1) + t(2:end)) / 2; Inf];
    end

    %% real spikes -> phases
    allPhases = [];
    for i = 1:nSteps
        allPhases = [allPhases; local_phase(spikes{i}, sampleEdges{i}, phaseOfSample{i})]; %#ok<AGROW>
    end
    out = struct('locking', NaN, 'p_value', NaN, 'preferred_phase', NaN, ...
        'zscore', NaN, 'n_spikes', numel(allPhases), 'shuffle_locking', nan(nShuffle, 1));
    if numel(allPhases) < minSpikes
        return
    end
    theta = 2 * pi * allPhases;
    out.locking = abs(mean(exp(1i * theta)));
    mu = angle(mean(exp(1i * theta)));
    if mu < 0; mu = mu + 2 * pi; end
    out.preferred_phase = mu;

    %% time-preserving shuffle
    stream = RandStream('twister', 'Seed', seed);
    t0 = cellfun(@(t) t(1), stepTime);
    duration = cellfun(@(t) t(end), stepTime) - t0;
    shuffled = nan(nShuffle, 1);
    for k = 1:nShuffle
        phases = cell(nSteps, 1);
        for i = 1:nSteps
            shift = rand(stream) * duration(i);    % drawn for every step, spikes or not
            shiftedSpikes = mod(spikes{i} - t0(i) + shift, duration(i)) + t0(i);
            phases{i} = local_phase(shiftedSpikes, sampleEdges{i}, phaseOfSample{i});
        end
        th = 2 * pi * vertcat(phases{:});
        shuffled(k) = abs(mean(exp(1i * th)));
    end
    out.shuffle_locking = shuffled;
    out.p_value = mean(shuffled >= out.locking, 'omitnan');
    out.zscore = (out.locking - mean(shuffled)) / std(shuffled);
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
