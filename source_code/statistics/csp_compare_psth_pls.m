%% CSP_COMPARE_PSTH_PLS Match PLS and PSTH results on the same neurons and events.
%
%   comparison = csp_compare_psth_pls(plsResults, psthResults)
%   [comparison, longTable] = csp_compare_psth_pls(pls, psth, 'alpha', 0.05)
%
% The two analyses answer related questions about the same recording -- the PLS
% lag scan asks at what delay a neuron predicts each behaviour, the PSTH asks
% when it fires relative to each event onset. This lines them up per neuron and
% per behaviour so the two lag estimates and the two effect sizes can be
% compared directly. It computes; it draws nothing (csp_fig_psth_pls_compare
% draws the result).
%
% Neurons are matched by cluster_id and behaviours by name, so it is robust to
% either analysis having dropped a low-spike neuron or having been run on a
% different subset of channels. Only the intersection is compared.
%
% CONVENTIONS
%   PLS lag       results.best_lag_ms(neuron, behaviour); negative = the neuron
%                 leads the movement, positive = it follows.
%   PSTH lag      the time of the largest |z| in the event-locked profile;
%                 positive = the neural peak is after event onset (follows).
%   Both are positive when the neuron follows the event, so a faithful neuron
%   sits on the identity line of a PSTH-lag vs PLS-lag scatter.
%
% SIGNIFICANCE (only when the respective null was computed)
%   PLS   p_value(neuron, behaviour) < alpha (max-statistic FWER corrected)
%   PSTH  peak |z| > null.threshold_z(neuron, event)
%
% OPTIONS
%   'alpha'           PLS significance threshold (default 0.05)
%   'pls_correction'  which PLS null p-value decides pls_sig: 'fwer' (default,
%                     max-statistic corrected) or 'raw' (uncorrected per-cell).
%                     PSTH significance is unaffected -- it comes from
%                     psthResults.significant either way, which for the legacy
%                     cleanup_v2 path already carries its own (uncorrected,
%                     peak-vs-percentile) definition. See
%                     csp_run_psth_cleanup_v2_compat.m.
%
% OUTPUT
%   comparison  struct of N x B matrices (N matched neurons, B matched
%               behaviours) plus per-behaviour correlation summaries
%   longTable   one row per (neuron, behaviour)
%
% Author: Charlotte Bichara, Antoine Valera

function [comparison, longTable] = csp_compare_psth_pls(plsResults, psthResults, varargin)
    arguments
        plsResults struct
        psthResults struct
    end
    arguments (Repeating)
        varargin
    end

    opts = local_parse(varargin{:});
    local_check_schema(plsResults, csp_results_schema('pls'));
    local_check_schema(psthResults, csp_results_schema('psth'));
    local_warn_incomparable(plsResults, psthResults);
    if ~strcmp(plsResults.dataset_id, psthResults.dataset_id)
        warning('csp_compare_psth_pls:datasetMismatch', ...
            'Comparing PLS dataset ''%s'' with PSTH dataset ''%s''.', ...
            plsResults.dataset_id, psthResults.dataset_id);
    end

    %% match neurons by cluster_id and behaviours by name
    [clusterIds, iPls, iPsth] = intersect( ...
        plsResults.cluster_ids(:), psthResults.cluster_ids(:), 'stable');
    if isempty(clusterIds)
        error('csp_compare_psth_pls:noSharedNeurons', ...
            'The PLS and PSTH results share no cluster_id.');
    end

    [behaviours, bPls, bPsth] = intersect( ...
        plsResults.behaviours(:)', psthResults.events(:)', 'stable');
    if isempty(behaviours)
        error('csp_compare_psth_pls:noSharedBehaviours', ...
            ['The PLS behaviours (%s) and PSTH events (%s) share no name.'], ...
            strjoin(plsResults.behaviours, ', '), strjoin(psthResults.events, ', '));
    end

    nN = numel(clusterIds);
    nB = numel(behaviours);

    %% PLS side
    plsLag = plsResults.best_lag_ms(iPls, bPls);
    plsEv  = plsResults.best_ev(iPls, bPls);
    plsSig = false(nN, nB);
    plsHasNull = isfield(plsResults, 'null') && plsResults.null.computed;
    if plsHasNull
        if strcmp(opts.pls_correction, 'raw')
            plsPValue = plsResults.null.p_value_raw(iPls, bPls);
        else
            % Read the FWER field explicitly rather than plsResults.null.p_value:
            % that "primary" field only equals p_value_fwer when the run itself
            % was computed with multiple_comparison='max_stat_fwer'. A run
            % computed with 'none' (e.g. a legacy_cleanup_v2 sweep) stores its
            % raw p-value there instead, which would silently mislabel raw
            % significance as 'fwer' here.
            plsPValue = plsResults.null.p_value_fwer(iPls, bPls);
        end
        plsSig = plsPValue < opts.alpha;
    end

    %% PSTH side
    [psthLag, psthPeakZ] = local_psth_peak(psthResults, iPsth, bPsth);
    psthSig = false(nN, nB);
    psthHasNull = isfield(psthResults, 'null') && psthResults.null.computed;
    if psthHasNull
        if ~isfield(psthResults, 'significant')
            error('csp_compare_psth_pls:missingPsthDecision', ...
                'PSTH significance must be produced by csp_run_psth.');
        end
        psthSig = psthResults.significant(iPsth, bPsth);
    end

    %% preferred channel each way
    [~, plsPreferred]  = max(plsEv, [], 2);
    [~, psthPreferred] = max(psthPeakZ, [], 2);

    %% assemble the comparison struct
    comparison = struct();
    comparison.schema       = csp_results_schema('psth_pls_compare');
    comparison.dataset_id   = plsResults.dataset_id;
    comparison.recording_id = local_field(plsResults, 'recording_id', '');
    comparison.condition    = plsResults.condition;
    comparison.mouse_id     = local_field(plsResults, 'mouse_id', '');
    comparison.session_id   = local_field(plsResults, 'session_id', '');
    comparison.cluster_ids  = clusterIds;
    comparison.behaviours   = behaviours;
    comparison.pls_lag_ms   = plsLag;
    comparison.pls_ev       = plsEv;
    comparison.pls_sig      = plsSig;
    comparison.pls_correction = opts.pls_correction;
    comparison.pls_preferred = plsPreferred;
    comparison.pls_has_null = plsHasNull;
    comparison.psth_lag_ms  = psthLag;
    comparison.psth_peak_z  = psthPeakZ;
    comparison.psth_sig     = psthSig;
    comparison.psth_preferred = psthPreferred;
    comparison.psth_has_null = psthHasNull;
    comparison.alpha        = opts.alpha;
    comparison.pls_normalization  = 'ev';
    comparison.psth_normalization = 'null';

    %% per-behaviour agreement summaries
    comparison.lag_corr = local_corr_by_behaviour(psthLag, plsLag, behaviours);
    comparison.ev_z_corr = local_corr_by_behaviour(plsEv, psthPeakZ, behaviours);
    comparison.agreement = local_agreement(plsSig, psthSig, plsHasNull && psthHasNull);
    comparison.preferred_agreement = mean(plsPreferred == psthPreferred);

    longTable = local_long_table(comparison);
end

%% LOCAL_PARSE Name/value options: 'alpha', 'pls_correction'.
function opts = local_parse(varargin)
    opts = struct('alpha', 0.05, 'pls_correction', 'fwer');
    opts = csp_parse_options(opts, 'csp_compare_psth_pls', varargin);
    opts.pls_correction = validatestring(opts.pls_correction, {'fwer', 'raw'});
end

%% LOCAL_WARN_INCOMPARABLE The two ways this comparison quietly becomes meaningless.
%
% Both were found the hard way: a scatter that looked like the two analyses
% disagreed, when in fact one of them had nothing to say and the other was being
% asked a question outside its range.
function local_warn_incomparable(plsResults, psthResults)
    % 1. The PSTH latency is the argmax of |z| over the whole window. If that window
    %    is wider than the lag grid the PLS searched, some PSTH latencies name a
    %    delay the PLS was never allowed to find, and those pairs can never agree.
    % Both checks are advisory, so a missing field skips the check rather than
    % failing the comparison it exists to explain.
    hasReach = isfield(psthResults, 'time_ms') && isfield(plsResults, 'lags_ms') && ...
        ~isempty(psthResults.time_ms) && ~isempty(plsResults.lags_ms);
    psthReach = 0; plsReach = 0;
    if hasReach
        psthReach = max(abs(psthResults.time_ms));
        plsReach = max(abs(plsResults.lags_ms));
    end
    if hasReach && psthReach > plsReach + eps
        warning('csp_compare_psth_pls:windowMismatch', ...
            ['The PSTH window reaches +/-%g ms but the PLS lag grid only reaches ' ...
             '+/-%g ms, so a PSTH latency outside that range has no lag the PLS ' ...
             'could have matched. Set csp_params_psth(''window_ms'', [-%g %g]) or ' ...
             'widen csp_params_pls(''lag_range_ms'').'], ...
            psthReach, plsReach, plsReach, plsReach);
    end

    % 2. A null that never fires. Circularly shifting event trains inside a segment
    %    leaves them locked to the gait rhythm, so surrogate PSTHs are modulated
    %    nearly as strongly as the real one and the baseline z-score rarely clears
    %    its own threshold. The legacy pipeline scored against the surrogate mean and
    %    SD per bin instead, which divides that shared rhythm out.
    if isfield(psthResults, 'null') && psthResults.null.computed && ...
            isfield(psthResults, 'psth_null_z') && ~isempty(psthResults.null.p_value)
        if ~any(psthResults.null.p_value(:) < 0.05)
            warning('csp_compare_psth_pls:noPsthSignificant', ...
                ['No neuron x event pair clears the PSTH threshold, so every pair ' ...
                 'is non-significant after dataset-wide max-statistic correction.']);
        end
    end
end

%% LOCAL_CHECK_SCHEMA Error unless results declares the expected schema.
function local_check_schema(results, expected)
    if ~isfield(results, 'schema') || ~strcmp(results.schema, expected)
        got = '<none>';
        if isfield(results, 'schema'); got = results.schema; end
        error('csp_compare_psth_pls:badSchema', ...
            'Expected a %s struct, got schema ''%s''.', expected, got);
    end
end

%% LOCAL_PSTH_PEAK Latency and magnitude of the largest |z| per neuron/event.
function [lagMs, peakZ] = local_psth_peak(psthResults, rows, cols)
    if ~isfield(psthResults, 'null') || ~psthResults.null.computed
        error('csp_compare_psth_pls:missingPsthNull', ...
            'PSTH/PLS comparison requires null-normalized PSTH results.');
    end
    z = psthResults.psth_null_z(rows, cols, :);
    t = psthResults.time_ms(:)';
    [peakZ, peakIdx] = max(abs(z), [], 3, 'omitnan');
    % The stored peak |z| is the one that goes with the stored lag: under the
    % legacy joint amplitude+width null it is the accepted peak, which can be
    % lower than the trace's tallest (too narrow) bin.
    if isfield(psthResults, 'peak_abs_z') && isequal(size(psthResults.peak_abs_z), size(psthResults.psth_null_z, [1 2]))
        peakZ = psthResults.peak_abs_z(rows, cols);
    end
    if isfield(psthResults, 'peak_lag_ms')
        lagMs = psthResults.peak_lag_ms(rows, cols);
    else
        lagMs = t(peakIdx);
        lagMs = reshape(lagMs, size(peakIdx));
    end
    % A neuron/event with no finite z (too few spikes) has no defined latency.
    allNan = all(~isfinite(z), 3);
    lagMs(allNan) = NaN;
    peakZ(allNan) = NaN;
end

%% LOCAL_CORR_BY_BEHAVIOUR Pearson correlation of paired columns, per behaviour.
function summary = local_corr_by_behaviour(x, y, behaviours)
    nB = numel(behaviours);
    summary = repmat(struct('behaviour', '', 'r', NaN, 'p', NaN, 'n', 0), nB, 1);
    for b = 1:nB
        xb = x(:, b);
        yb = y(:, b);
        v = isfinite(xb) & isfinite(yb);
        summary(b).behaviour = behaviours{b};
        summary(b).n = nnz(v);
        if nnz(v) >= 3
            [r, p] = corr(xb(v), yb(v), 'Type', 'Pearson');
            summary(b).r = r;
            summary(b).p = p;
        end
    end
end

%% LOCAL_AGREEMENT Fraction of neuron/behaviour pairs in each of the four significance quadrants.
function agreement = local_agreement(plsSig, psthSig, hasBothNulls)
    agreement = struct('computed', hasBothNulls, 'both', NaN, ...
        'pls_only', NaN, 'psth_only', NaN, 'neither', NaN);
    if ~hasBothNulls
        return
    end
    total = numel(plsSig);
    agreement.both     = nnz(plsSig & psthSig) / total;
    agreement.pls_only = nnz(plsSig & ~psthSig) / total;
    agreement.psth_only = nnz(~plsSig & psthSig) / total;
    agreement.neither  = nnz(~plsSig & ~psthSig) / total;
end

%% LOCAL_LONG_TABLE Tidy long form: one row per matched (neuron, behaviour).
function T = local_long_table(c)
    nN = numel(c.cluster_ids);
    nB = numel(c.behaviours);
    nRows = nN * nB;

    clusterId = zeros(nRows, 1);
    behaviour = cell(nRows, 1);
    plsLag = zeros(nRows, 1);
    plsEv = zeros(nRows, 1);
    plsSig = false(nRows, 1);
    psthLag = zeros(nRows, 1);
    psthPeakZ = zeros(nRows, 1);
    psthSig = false(nRows, 1);
    isPlsPreferred = false(nRows, 1);
    isPsthPreferred = false(nRows, 1);

    row = 0;
    for n = 1:nN
        for b = 1:nB
            row = row + 1;
            clusterId(row) = c.cluster_ids(n);
            behaviour{row} = c.behaviours{b};
            plsLag(row) = c.pls_lag_ms(n, b);
            plsEv(row) = c.pls_ev(n, b);
            plsSig(row) = c.pls_sig(n, b);
            psthLag(row) = c.psth_lag_ms(n, b);
            psthPeakZ(row) = c.psth_peak_z(n, b);
            psthSig(row) = c.psth_sig(n, b);
            isPlsPreferred(row) = (b == c.pls_preferred(n));
            isPsthPreferred(row) = (b == c.psth_preferred(n));
        end
    end

    datasetId = repmat({c.dataset_id}, nRows, 1);
    condition = repmat({c.condition}, nRows, 1);
    T = table(datasetId, condition, clusterId, behaviour, ...
        plsLag, plsEv, plsSig, psthLag, psthPeakZ, psthSig, ...
        isPlsPreferred, isPsthPreferred, ...
        'VariableNames', {'dataset_id', 'condition', 'cluster_id', 'behaviour', ...
            'pls_lag_ms', 'pls_ev', 'pls_sig', 'psth_lag_ms', 'psth_peak_z', ...
            'psth_sig', 'is_pls_preferred', 'is_psth_preferred'});
end

%% LOCAL_FIELD A struct field's value, or a default if the field is absent/empty.
function value = local_field(s, name, default)
    if isstruct(s) && isfield(s, name) && ~isempty(s.(name))
        value = s.(name);
    else
        value = default;
    end
end
