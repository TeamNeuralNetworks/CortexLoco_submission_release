%% CSP_LEGACY_CONCAT_SPIKES Concatenate one neuron's spikes onto the legacy time axis.
%
%   spikes = csp_legacy_concat_spikes(datasetSpikes, segmentMap)
%
% Dataset spiketimes live on the analysis grid, which pads every segment with
% pre/post context rows. cleanup_v2 had no such padding: it butt-joined the
% segments' core windows end to end. This strips the context and rebuilds that
% axis, so event times from ds.cleanup_v2_legacy and these spike times refer to
% the same clock.
%
% Author: Charlotte Bichara

function spikes = csp_legacy_concat_spikes(datasetSpikes, segmentMap)
    spikes = zeros(0, 1);
    legacyOffset = 0;
    for i = 1:numel(segmentMap)
        map = segmentMap(i);
        coreStart = map.offset;
        coreStop = coreStart + map.source_duration;
        inCore = datasetSpikes >= coreStart & datasetSpikes <= coreStop;
        spikes = [spikes; datasetSpikes(inCore) - coreStart + legacyOffset]; %#ok<AGROW>
        legacyOffset = legacyOffset + map.source_duration;
    end
    spikes = sort(spikes);
end
