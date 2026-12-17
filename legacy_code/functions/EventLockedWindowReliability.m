function [zWindow, spikeRate, shuffleMean, shuffleStd, shuffleSpikeRate] = ...
    EventLockedWindowReliability(aligned, edges, window, randomSeed, psthConfig)

% aligned : [nSteps x nBins] spike counts aligned to event
% edges   : time bin centers or edges corresponding to columns of aligned
% window  : [tStart tEnd] response window (same units as edges)
%
% zWindow         : [nSteps x 1] reliability Z-score
% spikeRate       : observed spike rate in window for each step
% shuffleMean     : mean shuffled spike rate for each step
% shuffleStd      : std shuffled spike rate for each step
% shuffleSpikeRate: [nSteps x nShuffle] shuffled spike rates

% -------------------------------------------------------
% Input checks
% -------------------------------------------------------
narginchk(3,5);

validateattributes(aligned,{'numeric'},{'2d'},mfilename,'aligned',1);
validateattributes(edges,{'numeric'},{'vector'},mfilename,'edges',2);
validateattributes(window,{'numeric'},{'numel',2},mfilename,'window',3);

if nargin < 4
    randomSeed = [];
else
    validateattributes(randomSeed,{'numeric'},...
        {'scalar','real','finite','>=',0},mfilename,'randomSeed',4);
end

if nargin < 5 || isempty(psthConfig)
    psthConfig = struct();
else
    validateattributes(psthConfig,{'struct'},{'scalar'},...
        mfilename,'psthConfig',5);
end

nShuffle = local_get_config_value(psthConfig,'shuffleCount',200);

% -------------------------------------------------------
% RNG
% -------------------------------------------------------
if ~isempty(randomSeed)
    previousRng = rng;
    cleanupObj = onCleanup(@() rng(previousRng));
    rng(randomSeed,'twister');
else
    cleanupObj = [];
end

% -------------------------------------------------------
% Window bins
% -------------------------------------------------------
windowBins = edges >= window(1) & edges <= window(2);

if ~any(windowBins)
    error('Selected window does not overlap any bins.');
end

[nSteps,nBins] = size(aligned);

windowDuration = diff(window);   % duration in seconds

% -------------------------------------------------------
% Observed spike rate
% -------------------------------------------------------
spikeRate = sum(aligned(:,windowBins),2,'omitnan') ./ windowDuration;

% -------------------------------------------------------
% Shuffle distribution
% -------------------------------------------------------
shuffleSpikeRate = nan(nSteps,nShuffle);

for step = 1:nSteps

    x = aligned(step,:);

    for s = 1:nShuffle

        shift = randi(nBins);

        xShuf = circshift(x,shift);

        shuffleSpikeRate(step,s) = ...
            sum(xShuf(windowBins),'omitnan') ./ windowDuration;

    end

end

shuffleMean = mean(shuffleSpikeRate,2,'omitnan');
shuffleStd  = std(shuffleSpikeRate,0,2,'omitnan');

shuffleStd(shuffleStd < 1e-6) = 1e-6;

% -------------------------------------------------------
% Z-score
% -------------------------------------------------------
zWindow = (spikeRate - shuffleMean) ./ shuffleStd;

if ~isempty(cleanupObj)
    clear cleanupObj
end

end

function value = local_get_config_value(psthConfig,fieldName,defaultValue)

if isfield(psthConfig,fieldName) && ~isempty(psthConfig.(fieldName))
    value = psthConfig.(fieldName);
else
    value = defaultValue;
end

end