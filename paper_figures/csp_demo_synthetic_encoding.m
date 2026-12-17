%% CSP_DEMO_SYNTHETIC_ENCODING Ground truth you can check: what the analyses can and cannot conclude.
%
%   csp_demo_synthetic_encoding()                   % simulate, analyse, draw, print
%   out = csp_demo_synthetic_encoding('render', false)
%   csp_demo_synthetic_encoding('cycle_cv', 0)      % kill the only source of evidence
%
% On real data neither analysis can be checked, because the answer is what we
% are trying to find out. So this simulates a gait and a set of neurons whose
% answers are fixed in advance, runs the pipeline's own functions on it
% unmodified, and prints what each concluded beside what was true.
%
% THE SIMULATED GAIT
% Bouts of cycles whose duration varies (cycle_cv), with the four step channels
% at fixed PHASES of each cycle and an independent timing jitter on every event.
% Cycle-duration variability is the only thing that makes a fixed latency
% distinguishable from a fixed phase, and close to the only thing that makes the
% four channels distinguishable from each other. Set cycle_cv to zero and the
% recording becomes a metronome in which nothing is identifiable -- which is the
% control worth running, because a method that cannot fail visibly there cannot
% be trusted to have succeeded elsewhere.
%
% THE SIMULATED NEURONS, and the honest answer for each
%   1. R swing +40ms    fixed latency, short         -> "R swing", time-locked
%   2. R swing +200ms   fixed latency, long          -> "R swing", time-locked
%   3. phase 0.67       fixed PHASE, and at the      -> NO channel is correct;
%                       median cycle that is the        phase-locked, and its
%                       SAME 200 ms as neuron 2         mean latency is a tie
%                                                       with neuron 2
%   4. L swing +40ms    fixed latency, other channel -> "L swing", time-locked
%   5. phase 0.42       fixed phase, second example  -> NO channel; phase-locked
%   6. unrelated        background only              -> nothing
%
% Neurons 2 and 3 are the pair the whole design turns on. They have the same
% mean latency from R swing and are indistinguishable in any lag-based analysis.
% Only the short-against-long-cycle test separates them, and only once they are
% separated does a channel attribution mean anything -- so that test gates the
% kernel model rather than confirming it.
%
% WHAT IS RUN, UNMODIFIED
%   csp_pls2_analysis      the canonical per-neuron PLS analysis
%   csp_event_kernel_fit   the joint kernel model and its variance partition
% plus a short-against-long-cycle stretch test built here. It is self-contained:
% the real-data version of this test went with the former linear-phase analysis,
% which the manuscript does not use.
%
% OPTIONS
%   'n_trials', 'n_cycles', 'cycle_ms'  the gait
%   'cycle_cv'      cycle-duration variability, as a fraction (default 0.18)
%   'jitter_ms'     per-event timing jitter, SD in ms (default 15)
%   'orphan_prob'   chance a channel misses a cycle (default 0.04)
%   'control'       also run a rigid copy (cv = 0, jitter = 0) and print both
%                   verdicts (default true)
%   'render'        draw the three explanatory figures (default true)
%   'rng_seed'      default 7
%   'style'         csp_figure_style struct
%
% OUT carries .truth (the simulation and its ground truth), .raw, .kernel,
% .gate, .verdict and, when a control was run, .control with the same fields.
%
% Author: Charlotte Bichara, Antoine Valera

function out = csp_demo_synthetic_encoding(varargin)
    opts = local_parse(varargin{:});

    fprintf('\n%s\n csp_demo_synthetic_encoding\n%s\n', ...
        repmat('=', 1, 78), repmat('=', 1, 78));

    %% the gait we can check answers against
    out = struct();
    out.opts = opts;
    out.truth = local_simulate(opts, opts.rng_seed);
    out = local_analyse(out, out.truth);
    out.verdict = local_verdict(out.truth, out.raw, out.kernel, out.gate);

    fprintf('\n--- variable gait: cycle %d ms +/- %.0f%%, jitter %g ms SD ---\n', ...
        opts.cycle_ms, 100 * opts.cycle_cv, opts.jitter_ms);
    disp(out.verdict);
    local_narrate(out.verdict, out.gate);

    %% the rigid control, where nothing is identifiable and every method must say so
    if opts.control
        rigid = opts;
        rigid.cycle_cv = 0;
        rigid.jitter_ms = 0;
        rigid.orphan_prob = 0;

        control = struct();
        control.opts = rigid;
        control.truth = local_simulate(rigid, opts.rng_seed);
        control = local_analyse(control, control.truth);
        control.verdict = local_verdict(control.truth, control.raw, ...
            control.kernel, control.gate);
        out.control = control;

        fprintf(['\n--- rigid control: identical cycles, no jitter, no orphans ---\n' ...
                 'Nothing here distinguishes the four channels, or a fixed latency ' ...
                 'from a fixed\nphase. Both questions SHOULD be unanswerable, and ' ...
                 'the useful thing to watch is\nwhether each method admits it.\n']);
        disp(control.verdict);
        fprintf(['\n  Kernel model: median shared fraction %.2f, against %.2f in the ' ...
                 'variable gait.\n  The partition reports the collapse directly. A ' ...
                 'preferred channel still appears\n  in every row -- an argmax always ' ...
                 'returns something -- which is why the shared\n  term, not the label, ' ...
                 'is the number to read.\n'], ...
            median(control.kernel.shared_fraction, 'omitnan'), ...
            median(out.kernel.shared_fraction, 'omitnan'));
        fprintf(['\n  The gate collapses at the same moment and for the same reason: ' ...
                 'with every\n  cycle the same length there is no short-against-long ' ...
                 'contrast to measure, so\n  the stretch index is undefined. The gate ' ...
                 'and the partition draw their power\n  from one source -- ' ...
                 'cycle-duration variability -- so their agreement on real\n  data is ' ...
                 'not independent confirmation. Report the duration spread beside ' ...
                 'both.\n']);
    end

    %% the figures
    if opts.render
        out.figures = [ ...
            csp_plot_synthetic_trap(out, opts.style), ...
            csp_plot_synthetic_gate(out, opts.style), ...
            csp_plot_synthetic_verdict(out, opts.style)];
    end
end

%% LOCAL_PARSE Name/value options for the gait, the control and the drawing.
function opts = local_parse(varargin)
    opts = struct('n_trials', 8, 'n_cycles', 22, 'cycle_ms', 300, ...
        'cycle_cv', 0.18, 'jitter_ms', 15, 'orphan_prob', 0.04, ...
        'baseline_hz', 8, 'peak_hz', 55, ...
        'control', true, 'render', true, 'rng_seed', 7, ...
        'style', csp_figure_style());
    opts = csp_parse_options(opts, 'csp_demo_synthetic_encoding', varargin);
end

%% LOCAL_NEURON_SPEC The six simulated neurons, as data rather than as a run of if-statements.
%
% kind 'event' fires at a fixed latency after one channel's onset; kind 'phase'
% fires at a fixed fraction of the cycle, so its latency from any event stretches
% with duration. Neuron 3's phase is chosen so that at the median cycle its
% latency equals neuron 2's fixed 200 ms: the two are a deliberate tie.
function spec = local_neuron_spec(cycleMs)
    phaseOfTwo = 200 / cycleMs;

    spec = struct( ...
        'name',   {'R swing +40ms', 'R swing +200ms', sprintf('phase %.2f', phaseOfTwo), ...
                   'L swing +40ms', 'phase 0.42', 'unrelated'}, ...
        'answer', {'R swing', 'R swing', 'none (phase-locked)', ...
                   'L swing', 'none (phase-locked)', 'none'}, ...
        'locking', {'time', 'time', 'phase', 'time', 'phase', 'none'}, ...
        'kind',   {'event', 'event', 'phase', 'event', 'phase', 'silent'}, ...
        'channel', {1, 1, NaN, 3, NaN, NaN}, ...
        'latency_s', {0.040, 0.200, NaN, 0.040, NaN, NaN}, ...
        'phase',  {NaN, NaN, phaseOfTwo, NaN, 0.42, NaN});
end

%% LOCAL_SIMULATE A gait, six neurons with known answers, and the bookkeeping to check them.
function truth = local_simulate(opts, seed)
    stream = RandStream('twister', 'Seed', seed);
    sr = 100;
    dt = 1 / sr;

    %% where in the cycle each channel sits, and what each neuron responds to
    phases = [0, 0.35, 0.50, 0.85];
    names = {'R swing', 'R stance', 'L swing', 'L stance'};
    spec = local_neuron_spec(opts.cycle_ms);

    B = numel(phases);
    N = numel(spec);
    padSamples = round(0.6 * sr);
    responseKernel = local_response_kernel(sr);

    events = zeros(0, B);
    rate = zeros(0, N);
    segmentId = zeros(0, 1);
    trialId = zeros(0, 1);
    cycleOnsets = zeros(0, B);
    cycleStarts = zeros(0, 1);
    cycleLengths = zeros(0, 1);

    for trial = 1:opts.n_trials
        %% cycle durations for this bout
        factor = 1 + opts.cycle_cv * randn(stream, opts.n_cycles, 1);
        durations = max(round(0.5 * opts.cycle_ms / 1000 * sr), ...
            round(opts.cycle_ms / 1000 * sr * factor));
        starts = padSamples + [0; cumsum(durations(1:end-1))] + 1;
        nSamples = padSamples + sum(durations) + padSamples;

        %% place each channel at its phase of each cycle, plus its own jitter
        blockEvents = zeros(nSamples, B);
        onsets = nan(opts.n_cycles, B);
        for k = 1:opts.n_cycles
            for b = 1:B
                % An orphan step is a channel that simply misses this cycle.
                if b > 1 && rand(stream) < opts.orphan_prob
                    continue
                end
                shift = round(opts.jitter_ms / 1000 * sr * randn(stream));
                sample = starts(k) + round(phases(b) * durations(k)) + shift;
                if sample < 1 || sample > nSamples; continue; end
                blockEvents(sample, b) = blockEvents(sample, b) + 1;
                onsets(k, b) = sample;
            end
        end

        %% each neuron's rate, from its own rule
        blockRate = opts.baseline_hz * ones(nSamples, N);
        for n = 1:N
            for k = 1:opts.n_cycles
                centre = local_response_time(spec(n), onsets(k, :), starts(k), ...
                    durations(k), sr);
                blockRate(:, n) = local_add_bump(blockRate(:, n), centre, ...
                    responseKernel, opts.peak_hz);
            end
        end

        events = [events; blockEvents];                       %#ok<AGROW>
        rate = [rate; blockRate];                             %#ok<AGROW>
        segmentId = [segmentId; repmat(trial, nSamples, 1)];  %#ok<AGROW>
        trialId = [trialId; repmat(trial, nSamples, 1)];      %#ok<AGROW>

        offset = size(events, 1) - nSamples;
        cycleOnsets = [cycleOnsets; onsets + offset];         %#ok<AGROW>
        cycleStarts = [cycleStarts; starts + offset];         %#ok<AGROW>
        cycleLengths = [cycleLengths; durations];             %#ok<AGROW>
    end

    %% Poisson spiking, so the analyses see counts and not the rate that made them
    % poissrnd draws from the global stream, so it is swapped for the seeded one
    % and put back: the whole demo has to be reproducible from rng_seed alone.
    previous = RandStream.setGlobalStream(stream);
    restore = onCleanup(@() RandStream.setGlobalStream(previous));
    counts = poissrnd(rate * dt);
    clear restore

    truth = struct();
    truth.sr = sr;
    truth.time = (0:size(events, 1) - 1)' / sr;
    truth.events = events;
    truth.behaviours = names;
    truth.rate = rate;
    truth.counts = counts;
    truth.spec = spec;
    truth.neuron_names = {spec.name};
    truth.neuron_answer = {spec.answer};
    truth.neuron_locking = {spec.locking};
    truth.segment_id = segmentId;
    truth.trial_id = trialId;
    truth.cycle_onsets = cycleOnsets;
    truth.cycle_starts = cycleStarts;
    truth.cycle_lengths = cycleLengths;
    truth.phases = phases;
end

%% LOCAL_RESPONSE_TIME When one neuron fires in one cycle, from its rule.
function centre = local_response_time(spec, onsets, cycleStart, duration, sr)
    switch spec.kind
        case 'event'
            centre = onsets(spec.channel) + round(spec.latency_s * sr);
        case 'phase'
            % Latency measured from the cycle start, so it stretches with duration.
            centre = cycleStart + round(spec.phase * duration);
        otherwise
            centre = NaN;
    end
end

%% LOCAL_RESPONSE_KERNEL The bump a simulated neuron adds to its rate, 30 ms SD.
%
% Deliberately Gaussian and symmetric, where the analysis kernel is causal and
% asymmetric: the recovered kernel should look like the truth convolved with the
% analysis filter, not like the filter itself.
function kernel = local_response_kernel(sr)
    sd = 0.030 * sr;
    t = (-round(3 * sd):round(3 * sd))';
    kernel = exp(-0.5 * (t / sd).^2);
end

%% LOCAL_ADD_BUMP Add a scaled response kernel centred on one sample.
function trace = local_add_bump(trace, centre, kernel, amplitude)
    if ~isfinite(centre) || amplitude <= 0
        return
    end
    half = (numel(kernel) - 1) / 2;
    idx = round(centre - half) + (0:numel(kernel) - 1);
    inside = idx >= 1 & idx <= numel(trace);
    trace(idx(inside)) = trace(idx(inside)) + amplitude * kernel(inside);
end

%% LOCAL_ANALYSE Run the lag scan, the kernel partition and the phase/time gate.
%
% Deliberately calls the production functions rather than reimplementing them: a
% demo that agreed with the pipeline only because it repeated the pipeline's
% arithmetic would prove nothing about the pipeline.
function out = local_analyse(out, truth)
    plsParams = csp_params_pls('n_shuffle', 0);
    kernelParams = csp_params_event_kernel('n_shuffle', 0);

    %% shared smoothing, identical to the production pipeline
    kernel = csp_causal_kernel(plsParams.tau_rise, plsParams.tau_decay, ...
        plsParams.kernel_length, 'sum');
    X = csp_segment_filter(truth.counts, kernel, truth.segment_id);
    Y = csp_segment_filter(truth.events, kernel, truth.segment_id);

    %% 1. the canonical per-neuron PLS analysis
    lagSamples = round(plsParams.lag_range_ms(1) * truth.sr / 1000) : ...
        max(1, round(plsParams.lag_step_ms * truth.sr / 1000)) : ...
        round(plsParams.lag_range_ms(2) * truth.sr / 1000);
    rows = find(csp_segment_interior_mask(truth.segment_id, ...
        max(abs(lagSamples)) + plsParams.kernel_length));
    foldIndex = csp_group_cv(truth.trial_id(rows), plsParams.n_folds);

    design = struct('X', X, 'Y', Y, 'analysis_rows', rows, ...
        'lags_samples', lagSamples, 'lags_ms', lagSamples / truth.sr * 1000, ...
        'ephys_segment_id', truth.segment_id, 'segment_id', truth.segment_id, ...
        'sr', truth.sr);
    raw = csp_pls2_analysis(design, foldIndex, plsParams);
    out.raw = struct( ...
        'ev', raw.per_neuron.lag_effect, ...
        'best_lag_idx', raw.per_neuron.best_lag_idx, ...
        'best_lag_ms', raw.per_neuron.best_lag_ms, ...
        'best_ev', raw.per_neuron.ev, ...
        'preferred', raw.per_neuron.preferred, ...
        'lags_ms', design.lags_ms);
    out.X = X;
    out.Y = Y;

    %% 2. the joint kernel model
    taps = round(kernelParams.kernel_range_ms(1) * truth.sr / 1000) : ...
        max(1, round(kernelParams.kernel_step_ms * truth.sr / 1000)) : ...
        round(kernelParams.kernel_range_ms(2) * truth.sr / 1000);
    kernelRows = find(csp_segment_interior_mask(truth.segment_id, ...
        max(abs(taps)) + kernelParams.kernel_length));
    Z = csp_event_kernel_predictors(truth.events, taps, truth.segment_id);
    kernelFolds = csp_group_cv(truth.trial_id(kernelRows), kernelParams.n_folds);

    out.kernel = csp_event_kernel_fit(Z(kernelRows, :), X(kernelRows, :), ...
        repelem(1:size(truth.events, 2), numel(taps)), kernelFolds, ...
        truth.trial_id(kernelRows), kernelParams);
    out.kernel.taps_ms = taps / truth.sr * 1000;

    denominator = out.kernel.ev_full;
    denominator(denominator <= 0) = NaN;
    out.kernel.shared_fraction = out.kernel.shared_ev ./ denominator;
    [~, preferred] = max(out.kernel.unique_ev, [], 2, 'omitnan');
    out.kernel.preferred = preferred;

    %% 3. the gate that has to come first
    out.gate = local_phase_time_gate(truth, X, out.kernel.ev_full);
end

%% LOCAL_PHASE_TIME_GATE Fixed latency or fixed phase? Decided on short against long cycles.
%
% Align every cycle to one channel's onset and average the rate over a cycle's
% worth of samples, separately for cycles shorter and longer than the median. A
% response at a fixed latency from that channel peaks at the same delay in both
% groups. A phase-locked one peaks later in long cycles, in proportion to how
% much longer they are. The stretch index expresses the observed shift as a
% fraction of the shift a purely phase-locked response would have shown:
%
%   0 -> fixed latency from this channel     1 -> fixed phase of the cycle
%
% EVERY CHANNEL IS TRIED, AND THE SMALLEST INDEX WINS. Testing against a single
% reference event is not enough, and getting this wrong inverts the answer: a
% neuron firing 40 ms after L SWING has, measured from R swing, a latency of
% about half a cycle -- which stretches with cycle duration exactly as a
% phase-locked response would. Against one reference it is indistinguishable
% from phase locking; against its own it is obviously time-locked. So a neuron
% counts as phase-locked only when NO channel gives it a fixed latency.
%
% The reference that wins is a channel attribution in its own right, arrived at
% independently of the kernel model's variance partition.
%
% The index is undefined when the two duration groups coincide, which is exactly
% the rigid case, and NaN is the right output there rather than a number.
function gate = local_phase_time_gate(truth, X, evFull)
    [N, B] = deal(size(X, 2), size(truth.cycle_onsets, 2));
    durations = truth.cycle_lengths;

    gate = struct('index', nan(N, 1), 'index_per_channel', nan(N, B), ...
        'reference', nan(N, 1), 'peak_ms', nan(2, N), ...
        'mean_duration_ms', nan(1, 2), 'label', {repmat({'undecided'}, N, 1)}, ...
        'decided', false(N, 1), 'behaviours', {truth.behaviours});

    %% split cycles by duration, once, so every channel is judged on one contrast
    split = median(durations);
    groups = {durations <= split, durations > split};
    if ~any(groups{1}) || ~any(groups{2}); return; end
    for g = 1:2
        gate.mean_duration_ms(g) = mean(durations(groups{g})) / truth.sr * 1000;
    end
    stretch = gate.mean_duration_ms(2) / gate.mean_duration_ms(1) - 1;
    if ~isfinite(stretch) || stretch <= 0.02; return; end

    %% one stretch test per candidate reference channel
    peaks = nan(2, N, B);
    for b = 1:B
        peaks(:, :, b) = local_aligned_peaks(truth, X, b, groups, durations);
        expected = peaks(1, :, b) * stretch;
        observed = peaks(2, :, b) - peaks(1, :, b);
        % Below about 15 ms of expected displacement the two hypotheses predict
        % the same thing to within the sampling resolution, so the ratio is noise.
        usable = abs(expected) > 15;
        gate.index_per_channel(usable, b) = observed(usable) ./ expected(usable);
    end

    %% the reference that makes the response look most fixed-latency
    % Selected on the DISTANCE from zero, not on the signed value. A large
    % negative index means the peak moved the wrong way, which is an estimate
    % falling apart rather than a response more fixed than fixed; picking the
    % minimum signed value would reward exactly that.
    [~, bestChannel] = min(abs(gate.index_per_channel), [], 2, 'omitnan');
    best = nan(N, 1);
    for n = 1:N
        if isfinite(gate.index_per_channel(n, bestChannel(n)))
            best(n) = gate.index_per_channel(n, bestChannel(n));
        end
    end
    decided = isfinite(best) & evFull(:) > 0.01;
    gate.index(decided) = best(decided);
    gate.reference(decided) = bestChannel(decided);
    gate.decided = decided;

    for n = 1:N
        if ~decided(n); continue; end
        gate.peak_ms(:, n) = peaks(:, n, bestChannel(n));
        if gate.index(n) < 0.5
            gate.label{n} = 'time-locked';
        else
            gate.label{n} = 'phase-locked';
        end
    end
end

%% LOCAL_ALIGNED_PEAKS Peak latency of the mean response to one channel, per duration group.
%
% The peak is refined by fitting a parabola to the three samples around the
% maximum. Without it the estimate is quantised to the 10 ms bin, and since the
% displacement being measured can itself be only a few tens of milliseconds, a
% one-bin error would swing the index by half its range.
function peakMs = local_aligned_peaks(truth, X, channel, groups, durations)
    N = size(X, 2);
    peakMs = nan(2, N);

    onsets = truth.cycle_onsets(:, channel);
    lagAxis = (0:max(durations))';

    for g = 1:2
        selected = find(groups{g} & isfinite(onsets));
        accumulated = zeros(numel(lagAxis), N);
        used = 0;
        for k = selected(:)'
            idx = onsets(k) + lagAxis;
            if idx(end) > size(X, 1); continue; end
            % Never average across a segment boundary: the tail would come from a
            % different bout and would look like a late response.
            if any(truth.segment_id(idx) ~= truth.segment_id(onsets(k))); continue; end
            accumulated = accumulated + X(idx, :);
            used = used + 1;
        end
        if used == 0; continue; end

        % Search only within THIS group's own cycle. The window has to be long
        % enough for a phase-locked peak to move into it, but a fixed window would
        % then reach past one short cycle into the next, where the following
        % cycle's response sits -- and the argmax would jump between the two
        % groups for reasons that have nothing to do with locking.
        limit = min(numel(lagAxis), round(0.95 * mean(durations(groups{g}))));
        window = accumulated(1:limit, :) / used;

        [~, at] = max(window, [], 1);
        for n = 1:N
            peakMs(g, n) = local_refine_peak(window(:, n), at(n)) / truth.sr * 1000;
        end
    end
end

%% LOCAL_REFINE_PEAK Sub-sample peak position by parabolic interpolation, in samples from the onset.
function position = local_refine_peak(curve, at)
    position = at - 1;
    if at <= 1 || at >= numel(curve); return; end
    left = curve(at - 1);
    centre = curve(at);
    right = curve(at + 1);
    denominator = left - 2 * centre + right;
    if abs(denominator) < eps; return; end
    position = position + 0.5 * (left - right) / denominator;
end

%% LOCAL_VERDICT One row per simulated neuron: the truth, the gate, then the two analyses.
function T = local_verdict(truth, raw, kernelFit, gate)
    N = numel(truth.neuron_names);
    behaviours = truth.behaviours;

    neuron = truth.neuron_names(:);
    trueAnswer = truth.neuron_answer(:);
    trueLocking = truth.neuron_locking(:);
    gateLabel = gate.label(:);
    gateIndex = gate.index(:);
    % Which channel the neuron turned out to have a fixed latency from. This is a
    % channel attribution reached without the kernel model, so the two can be
    % compared rather than assumed to agree.
    gateReference = repmat({''}, N, 1);
    for n = 1:N
        if isfinite(gate.reference(n))
            gateReference{n} = behaviours{gate.reference(n)};
        end
    end
    rawChannel = cell(N, 1);
    rawEv = nan(N, 1);
    rawNChannels = nan(N, 1);
    kernelChannel = cell(N, 1);
    kernelUnique = nan(N, 1);
    kernelShared = nan(N, 1);

    for n = 1:N
        b = raw.preferred(n);
        rawChannel{n} = behaviours{b};
        rawEv(n) = raw.best_ev(n, b);
        % How many channels the lag scan would call a hit at a tenth of the best
        % one. This is the trap made into a number: a neuron driven by ONE event
        % routinely reaches all four.
        rawNChannels(n) = nnz(raw.best_ev(n, :) > 0.1 * max(raw.best_ev(n, :), [], 'omitnan') ...
            & raw.best_ev(n, :) > 0.01);

        b = kernelFit.preferred(n);
        kernelChannel{n} = behaviours{b};
        kernelUnique(n) = kernelFit.unique_ev(n, b);
        kernelShared(n) = kernelFit.shared_fraction(n);
    end

    T = table(neuron, trueAnswer, trueLocking, gateLabel, gateIndex, gateReference, ...
        rawChannel, rawEv, rawNChannels, kernelChannel, kernelUnique, kernelShared, ...
        'VariableNames', {'neuron', 'truth', 'trueLocking', 'gateSays', ...
                          'stretchIndex', 'gateReference', 'lagScanChannel', ...
                          'lagScanEV', 'lagScanNHit', 'kernelChannel', ...
                          'kernelUniqueR2', 'kernelSharedFrac'});
end

%% LOCAL_NARRATE Say out loud what the verdict shows, so the demo teaches rather than tabulates.
function local_narrate(T, gate)
    correct = nnz(strcmp(T.gateSays, 'time-locked') & strcmp(T.trueLocking, 'time')) + ...
        nnz(strcmp(T.gateSays, 'phase-locked') & strcmp(T.trueLocking, 'phase'));
    decided = nnz(gate.decided);

    fprintf('\nReading the table, in the order the analysis should be read:\n');
    fprintf(['  gateSays / stretchIndex   short-against-long-cycle test on cycles ' ...
        'of %.0f ms\n                            against %.0f ms. 0 means the ' ...
        'response kept its latency\n                            (time-locked), 1 ' ...
        'that the latency stretched with the cycle\n                            ' ...
        '(phase-locked). It got %d of %d decided neurons right.\n'], ...
        gate.mean_duration_ms(1), gate.mean_duration_ms(2), correct, decided);
    fprintf(['  gateReference             the channel the neuron turned out to ' ...
        'have a fixed latency\n                            from. Every channel is ' ...
        'tried and the most fixed-latency one\n                            wins, ' ...
        'because measured from the WRONG channel a time-locked\n                  ' ...
        '          neuron looks phase-locked. This column is a channel\n           ' ...
        '                 attribution reached without the kernel model.\n']);
    fprintf(['  lagScanNHit               how many of the four channels the lag ' ...
        'scan would call a\n                            hit. Above 1 for every ' ...
        'driven neuron: one simulated event,\n                            four ' ...
        'apparent associations at shifted lags.\n']);
    fprintf(['  kernelUniqueR2            variance only that channel explains. ' ...
        'kernelSharedFrac is\n                            what the four explain ' ...
        'jointly and none owns.\n']);

    fprintf('\nThe two conclusions worth taking away:\n');
    fprintf(['  Neurons 2 and 3 have the SAME mean latency and the lag scan cannot ' ...
        'tell them\n  apart -- it gives both a confident preferred channel. Only the ' ...
        'gate separates\n  them, and neuron 3 has no correct channel at all, so any ' ...
        'label it receives\n  downstream is an artefact of taking an argmax.\n']);
    fprintf(['  Read the gate FIRST, then the partition, and only for neurons the ' ...
        'gate calls\n  time-locked. For a phase-locked neuron the kernel model is ' ...
        'misspecified, and its\n  large shared term is the right answer reached for ' ...
        'the wrong reason.\n']);
    fprintf(['  The negative control gets a channel from every method and a ' ...
        'non-trivial score\n  from none. That contrast is what a null row should ' ...
        'look like.\n']);
    local_narrate_misses(T, gate);
end

%% LOCAL_NARRATE_MISSES Name every neuron the gate got wrong, and say why it happens.
%
% The failure mode is worth more than the score. A reference event and the
% response it is measured against can straddle a cycle boundary, and the cycle
% AFTER the reference has a duration drawn independently of the one used to sort
% short from long. Only the part of the latency lying before the boundary
% stretches with the sorted duration, so the index is diluted toward zero and a
% phase-locked neuron can read as time-locked. It shows up on real data as an
% attribution to a channel late in the cycle.
function local_narrate_misses(T, gate)
    wrong = gate.decided & ~( ...
        (strcmp(T.gateSays, 'time-locked') & strcmp(T.trueLocking, 'time')) | ...
        (strcmp(T.gateSays, 'phase-locked') & strcmp(T.trueLocking, 'phase')));

    if ~any(wrong)
        fprintf('\n  The gate classified every decided neuron correctly.\n');
        return
    end

    fprintf('\n  The gate got these wrong, and the reason matters:\n');
    for n = find(wrong)'
        fprintf('    %-16s truth %s-locked, called %s (index %.2f, against %s)\n', ...
            T.neuron{n}, T.trueLocking{n}, T.gateSays{n}, T.stretchIndex(n), ...
            T.gateReference{n});
    end
    fprintf(['  When the reference event and the response straddle a cycle ' ...
        'boundary, only the\n  part of the latency before the boundary stretches ' ...
        'with the sorted duration --\n  the next cycle''s length is drawn ' ...
        'independently. The index is diluted toward\n  zero and a phase-locked ' ...
        'neuron can read as time-locked. Treat a gate call whose\n  reference sits ' ...
        'late in the cycle as the weakest kind.\n']);
end
