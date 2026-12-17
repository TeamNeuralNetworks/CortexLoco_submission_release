%% CSP_TEST_CORRELOGRAM csp_correlogram against the manuscript script's loop, on synthetic trains.
%
%   report = csp_test_correlogram()
%
% The reference is the all-against-all loop of Auto_Cross_correlogram.m, written
% out here as local_reference. Counts must be identical, including for a
% follower train built to peak at +3 ms and for spikes sitting exactly on a bin
% edge.
%
% Author: Charlotte Bichara

function report = csp_test_correlogram()
    checks = {};
    stream = RandStream('twister', 'Seed', 11);

    %% synthetic trains: a driver, a follower 3 ms behind it, and an unrelated train
    driver = sort(rand(stream, 400, 1) * 20);
    follower = sort([driver(rand(stream, 400, 1) < 0.5) + 0.003; rand(stream, 150, 1) * 20]);
    unrelated = sort(rand(stream, 500, 1) * 20);

    %% autocorrelogram equals the script's, zero-lag bin blanked and divided by spike count
    [counts, lags] = csp_correlogram(driver);
    checks{end+1} = local_check('autocorrelogram equals the all-against-all loop', ...
        isequal(counts, local_reference(driver, driver, true)));
    checks{end+1} = local_check('lags run from -50 to +50 ms in 1 ms steps', ...
        numel(lags) == 101 && abs(lags(1) + 0.05) < 1e-12 && abs(lags(end) - 0.05) < 1e-12);
    checks{end+1} = local_check('autocorrelogram zero-lag bin is blanked', counts(51) == 0);

    %% cross-correlogram equals the script's, normalised by the product of spike counts
    crossCounts = csp_correlogram(driver, follower);
    checks{end+1} = local_check('cross-correlogram equals the all-against-all loop', ...
        isequal(crossCounts, local_reference(driver, follower, false)));

    %% the follower peaks 3 ms after the driver
    [~, at] = max(crossCounts);
    checks{end+1} = local_check('a follower 3 ms behind peaks in the 3 ms bin', ...
        abs(lags(at) - 0.003) < 1e-9);
    flat = csp_correlogram(driver, unrelated);
    checks{end+1} = local_check('an unrelated train has no peak above 3x its median', ...
        max(flat) < 3 * median(flat(flat > 0)));

    %% a pair a hair from a bin edge falls where the loop puts it
    % 1.001 - 1 is 1 ms up to floating-point rounding, so which neighbouring bin it
    % lands in is decided by the last digit; the loop and the function must agree
    edgeA = [1; 2];
    edgeB = [1.001; 2.0305];
    edgeCounts = csp_correlogram(edgeA, edgeB, 'normalise', false);
    edgeReference = local_reference(edgeA, edgeB, false) * (numel(edgeA) * numel(edgeB));
    checks{end+1} = local_check('raw counts agree with the loop on a bin-edge pair', ...
        isequal(edgeCounts, edgeReference) && sum(edgeCounts) == 2);

    %% report
    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_correlogram ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_correlogram:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_REFERENCE The manuscript script's correlogram, spike by spike against the whole other train.
function counts = local_reference(spikes1, spikes2, isAuto)
    binSize = 0.001;
    maxLag = 0.05;
    lags = -maxLag:binSize:maxLag;
    counts = zeros(1, length(lags));
    for i = 1:length(spikes1)
        differences = spikes2' - spikes1(i)';
        counts = counts + histcounts(differences, [lags, lags(end) + binSize]);
    end
    if isAuto
        counts(ceil(length(lags) / 2)) = 0;
        counts = counts / length(spikes1);
    else
        counts = counts / (length(spikes1) * length(spikes2));
    end
end

%% LOCAL_CHECK One named pass/fail row.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end
