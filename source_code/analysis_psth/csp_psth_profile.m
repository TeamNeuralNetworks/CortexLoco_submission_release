%% CSP_PSTH_PROFILE Apply the complete PSTH estimation pipeline.
%
%   [psth, nEvents] = csp_psth_profile(...)
%
% Both observed and surrogate event trains call this function, guaranteeing
% identical binning and original-style Gaussian smoothing.
%
% Author: Charlotte Bichara

function [psth, nEvents] = csp_psth_profile(spiketimes, eventTimes, edges, params)
    arguments
        spiketimes cell
        eventTimes cell
        edges (1,:) double
        params struct
    end

    [psth, nEvents] = local_psth(spiketimes, eventTimes, edges);
    psth = local_smooth(psth, params);
end

%% LOCAL_PSTH Raw event-locked firing rate per neuron and event type, unsmoothed.
function [psth, nEvents] = local_psth(spiketimes, eventTimes, edges)
    nNeurons = numel(spiketimes);
    nEventTypes = numel(eventTimes);
    nBins = numel(edges) - 1;
    binWidth = mean(diff(edges));
    psth = nan(nNeurons, nEventTypes, nBins);
    nEvents = zeros(1, nEventTypes);

    for e = 1:nEventTypes
        onsets = eventTimes{e}(:);
        nEvents(e) = numel(onsets);
        if isempty(onsets); continue; end
        for n = 1:nNeurons
            counts = zeros(1, nBins);
            for k = 1:numel(onsets)
                relative = spiketimes{n} - onsets(k);
                inWindow = relative >= edges(1) & relative < edges(end);
                if any(inWindow)
                    counts = counts + histcounts(relative(inWindow), edges);
                end
            end
            psth(n, e, :) = counts / (numel(onsets) * binWidth);
        end
    end
end

%% LOCAL_SMOOTH Gaussian-smooth the PSTH along its time dimension.
% One call along the time dimension is numerically identical to smoothing
% every neuron/event trace separately, but avoids tens of thousands of MATLAB
% function calls during a publication null run.
function psth = local_smooth(psth, params)
    psth = smoothdata(psth, 3, 'gaussian', params.smooth_bins, 'omitnan');
end
