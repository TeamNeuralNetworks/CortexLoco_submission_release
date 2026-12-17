function [pval, psth, psth_shuf, zscore, z_thresh,full_psth_shuf] = EventLockedPSTH(aligned, edges, randomSeed, psthConfig)

% aligned : [nSteps × nBins] spike counts aligned to event
% edges   : time bin edges (seconds), length nBins
%
% pval    : shuffle-test p-value
% fig     : figure handle

% -------------------------------
% Parameters
% -------------------------------
narginchk(2, 4);
validateattributes(aligned, {'numeric'}, {'2d'}, mfilename, 'aligned', 1);
validateattributes(edges, {'numeric'}, {'vector'}, mfilename, 'edges', 2);
if nargin < 3
    randomSeed = [];
else
    validateattributes(randomSeed, {'numeric'}, {'scalar', 'real', 'finite', '>=', 0}, mfilename, 'randomSeed', 3);
end
if nargin < 4 || isempty(psthConfig)
    psthConfig = struct();
else
    validateattributes(psthConfig, {'struct'}, {'scalar'}, mfilename, 'psthConfig', 4);
end

nShuffle = local_get_config_value(psthConfig, 'shuffleCount', 200);
smoothWin = local_get_config_value(psthConfig, 'smoothBins', 3);
zThresholdPercentile = local_get_config_value(psthConfig, 'zThresholdPercentile', 95);

if ~isempty(randomSeed)
    previousRng = rng;
    cleanupObj = onCleanup(@() rng(previousRng));
    rng(randomSeed, 'twister');
else
    cleanupObj = [];
end

% -------------------------------
% PSTH
% -------------------------------

psth = mean(aligned, 1, 'omitnan');      % ignore NaNs
psth = smoothdata(psth, 'gaussian', smoothWin, 'omitnan');

M_obs = var(psth, 'omitnan');


if all(isnan(psth))
    pval = NaN;
    psth = NaN(size(psth));
    return
end

[nSteps, nBins] = size(aligned);
M_shuf = zeros(nShuffle, 1);
full_psth_shuf = [];
% -------------------------------
% Circular-shift shuffle
% -------------------------------
for s = 1:nShuffle
    Xshuf = zeros(size(aligned));

    for i = 1:nSteps
        shift = randi(nBins);
        Xshuf(i, :) = circshift(aligned(i, :), shift);
    end

    psth_shuf = mean(Xshuf, 1, 'omitnan');
    psth_shuf = smoothdata(psth_shuf, 'gaussian', smoothWin, 'omitnan');
    M_shuf(s) = var(psth_shuf, 'omitnan');
    full_psth_shuf(s,:) = psth_shuf;
end

% -------------------------------
% p-value
% -------------------------------
pval = (1 + sum(M_shuf >= M_obs)) / (1 + nShuffle);


% -------------------------------
% z-score
% -------------------------------
zscore = (psth - mean(full_psth_shuf,1))./std(full_psth_shuf,1);

% Build null distribution of max |z| across all bins
shuf_z = (full_psth_shuf - mean(full_psth_shuf,1)) ...
       ./ max(std(full_psth_shuf,1), 1e-6);          % [nShuffle × nBins]

max_z_shuf = max(abs(shuf_z), [], 2);                % [nShuffle × 1]
z_thresh = prctile(max_z_shuf, zThresholdPercentile); % single FWE-corrected threshold

if ~isempty(cleanupObj)
    clear cleanupObj
end

function value = local_get_config_value(psthConfig, fieldName, defaultValue)
if isfield(psthConfig, fieldName) && ~isempty(psthConfig.(fieldName))
    value = psthConfig.(fieldName);
else
    value = defaultValue;
end
end

end
