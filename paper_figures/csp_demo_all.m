%% CSP_DEMO_ALL The one entry point: edit nothing and it reproduces the typical full run, or override anything.
%
%   csp_demo_all()                                  % typical full run: onset + kinematics + both event-kernel models
%   csp_demo_all('n_shuffle', 2000)                 % the publication run
%   csp_demo_all('datasets', 'm0023_s01_runway')    % one dataset
%   csp_demo_all('datasets', 'runway')              % one condition
%   csp_demo_all('analyses', 'psth')                % one onset analysis, nothing else
%   csp_demo_all('legacy_psth', false)              % modern PSTH instead of the cleanup_v2-compatible default
%   csp_demo_all('render', false)                   % compute only
%
% Absorbs both the old csp_demo_all (a hand-rolled per-dataset loop
% duplicating csp_run_analysis_set) and csp_analysis_switchboard (a settings
% script with three booleans over that old csp_demo_all): this is now the one
% file to open, either to call bare for "my typical current run" or to
% override with name/value options for anything else. Every onset-behaviour
% analysis it runs goes through csp_run_analysis_set, every kinematics call
% through csp_run_kinematics_batch, so there is exactly one place that
% actually loops over datasets and writes artifacts. The group PSTH/PLS and
% group pie figures now come from the normal onset sweep itself, so there is no
% separate frozen-PSTH validation run in the default pipeline.
%
% OPTIONS
%   'datasets'   'all' (default), a condition name, or a cellstr of dataset_ids
%   'analyses'   'all' (default -- expands to every onset analysis PLUS
%                'kinematics', 'event_kernel' and 'kinematics_kernel': this is
%                "the typical full run"), or any cellstr subset of {'psth',
%                'psth_bouts', 'pls', 'phase_dtw', 'psth_pls_compare',
%                'kinematics', 'event_kernel', 'kinematics_kernel'}. Naming
%                any of the last three explicitly is enough to include it;
%                you do not need 'all' for that. 'event_kernel' is the onset
%                encoding model ("onset residuals"); 'kinematics_kernel' is
%                the same model fitted on the six joint angles ("kinematics
%                residuals"), with the same window span (both are capped by
%                the recording's own step cycle, see csp_event_kernel_span).
%   'kernel_window' 'positioned' (default) or 'fixed', for both kernel
%                models. Positioned places each neuron's window on its own two
%                leading PLS peaks -- from the ONSET PLS for the onset model,
%                from the KINEMATICS PLS for the kinematics model -- which is how
%                the published kernel runs were made. Fixed centres every
%                window on the event.
%   'kernel_positioning_root' results root of the onset PLS run that places
%                the onset kernel's windows (default: this call's own onset
%                run, which then must include 'pls')
%   'kinematics_positioning_root' results root of the kinematics PLS run that
%                places the kinematics kernel's windows (default: this call's
%                own kinematics run, which then must be included)
%   'n_shuffle'  permutation count for every analysis (default 200)
%   'legacy_psth' true (default) to route PSTH through the cleanup_v2-compatible
%                mode -- matching csp_analysis_switchboard's own former
%                default. Set false for the modern PSTH estimator.
%   'psth_mode'  explicit PSTH mode token instead of 'legacy_psth': 'modern' or
%                'legacy_cleanup_v2'
%   'segment_edge_crop_ms' symmetric crop inside each observed segment for
%                both PSTH event onsets and PLS target rows (default: derived
%                from psth_mode/legacy_psth -- 400 under legacy_cleanup_v2,
%                reproducing cleanup_v2's own interior crop, 0 otherwise, for
%                every one of onset/kinematics/event-kernel this call runs)
%   'export_summary_tables' write the joined PLS/PSTH per-dataset and
%                per-neuron summary tables (default true), whenever the onset
%                sweep ran both 'psth' and 'pls'
%   'rebuild_datasets' rebuild Dataset artifacts (default false)
%   'figure_output_subdir' optional subfolder under the onset run's figures/
%                for its manifest-driven exports
%   'keep_runs'  runs to retain per behaviour_set label (default Inf -- no
%                pruning; see CLAUDE.md's "Run hygiene" section)
%   'run_label'  optional short tag appended to every run folder this call creates
%   'render'     draw the figures afterwards (default true)
%   'frozen_psth_compare' deprecated/ignored compatibility option. Group Fig. 5B/C
%                and the Fig. 5E channel-preference summary are drawn from the normal onset sweep's own stored
%                PSTH/PLS results, not from the frozen legacy comparison run.
%
% Each behaviour_set/analysis group this call covers -- the onset analyses
% together, kinematics, onset event-kernel, kinematics event-kernel -- lands in its OWN timestamped
% runs/<timestamp>_<behaviour_set>/ folder (csp_begin_run, one per
% csp_run_analysis_set/csp_run_kinematics_batch call), not a single shared
% one: forcing them into one run previously meant each inner csp_begin_run
% call silently redirected the outer session's roots out from under the
% others, so the final figure step read/wrote under whichever run happened to
% start last. Separate runs sidesteps that rather than working around it.
%
% TIME. With n_shuffle = 0 the whole sweep is a couple of minutes. The null
% dominates everything else: PLS re-runs the full lag scan per shuffle, so 200
% shuffles is roughly 200x the PLS cost. Run one dataset first to calibrate.
%
% Group figures need every dataset in their condition, so a run restricted to
% a single dataset will draw the per-dataset panels and skip the group ones
% unless the others already have stored results (a warning names which).
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_demo_all(varargin)
    opts = local_parse(varargin{:});
    analyses = local_resolve_analyses(opts.analyses);
    psthMode = local_psth_mode(opts);
    plsCorrection = local_pls_correction(psthMode);
    % Legacy-mode PSTH already gates neurons on numSPK_allsteps (see
    % csp_run_psth_cleanup_v2_compat.m); the kinematics and event-kernel
    % calls need the same rule in the same sweep, or the analyses would be
    % comparing different neuron populations against each other. Same
    % reasoning for the interior crop and the shared causal kernel: cleanup_v2
    % used tau_decay=2/kernel_length=10/a 400 ms crop, not this codebase's
    % modern defaults, and csp_run_kinematics_batch never sees psth_mode (it
    % has no PSTH step) so it cannot derive these itself -- they have to be
    % resolved here and passed through explicitly.
    neuronSelectionSource = local_neuron_selection_source(psthMode);
    segmentEdgeCropMs = local_segment_edge_crop(psthMode);
    tauDecay = local_pls_tau_decay(psthMode);
    kernelLength = local_pls_kernel_length(psthMode);

    coreAnalyses = analyses(ismember(analyses, ...
        {'psth', 'psth_bouts', 'pls', 'phase_dtw', 'psth_pls_compare'}));

    %% positioned kernels need their PLS run, checked before anything is computed
    % Hours of onset/kinematics compute should not end in a kernel step that
    % cannot place its windows.
    validatestring(opts.kernel_window, {'fixed', 'positioned'}, 'csp_demo_all', 'kernel_window');
    positioned = strcmp(opts.kernel_window, 'positioned');
    if positioned && ismember('event_kernel', analyses) && isempty(opts.kernel_positioning_root) ...
            && ~ismember('pls', coreAnalyses)
        error('csp_demo_all:noOnsetPositioning', ...
            ['A positioned onset event kernel is placed from an onset PLS run: include ''pls'' in ' ...
             '''analyses'', pass ''kernel_positioning_root'', or use ''kernel_window'', ''fixed''.']);
    end
    if positioned && ismember('kinematics_kernel', analyses) && isempty(opts.kinematics_positioning_root) ...
            && ~ismember('kinematics', analyses)
        error('csp_demo_all:noKinematicsPositioning', ...
            ['A positioned kinematics event kernel is placed from a kinematics PLS run: include ' ...
             '''kinematics'' in ''analyses'', pass ''kinematics_positioning_root'', or use ' ...
             '''kernel_window'', ''fixed''.']);
    end

    fprintf('\n%s\n csp_demo_all -- %s, psth_mode = %s\n%s\n', ...
        repmat('=', 1, 70), strjoin(analyses, '+'), psthMode, repmat('=', 1, 70));

    report = struct();

    %% onset-behaviour analyses: one shared run folder for whichever of these were asked for
    if ~isempty(coreAnalyses)
        report.onset = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', coreAnalyses, ...
            'datasets', opts.datasets, 'n_shuffle', opts.n_shuffle, 'psth_mode', psthMode, ...
            'segment_edge_crop_ms', opts.segment_edge_crop_ms, ...
            'export_summary_tables', opts.export_summary_tables, ...
            'rebuild_datasets', opts.rebuild_datasets, 'render', opts.render, ...
            'figure_output_subdir', opts.figure_output_subdir, ...
            'keep_runs', opts.keep_runs, 'run_label', opts.run_label);
    end

    %% continuous-kinematics PLS: its own run folder
    % csp_run_kinematics_batch never sees psth_mode (kinematics has no PSTH
    % step), so every legacy-consistency knob csp_run_analysis_set would
    % otherwise auto-derive from it has to be resolved here and passed
    % through explicitly, or a legacy_psth sweep would silently run
    % kinematics on the modern neuron population/smoothing while onset ran
    % on the legacy one.
    if ismember('kinematics', analyses)
        onsetResultsRoot = '';
        if isfield(report, 'onset') && isfield(report.onset, 'results_root')
            onsetResultsRoot = report.onset.results_root;
        end
        report.kinematics = csp_run_kinematics_batch('datasets', opts.datasets, ...
            'n_shuffle', opts.n_shuffle, 'render', opts.render, ...
            'multiple_comparison', plsCorrection, ...
            'min_spikes_source', neuronSelectionSource, ...
            'segment_edge_crop_ms', segmentEdgeCropMs, ...
            'tau_decay', tauDecay, 'kernel_length', kernelLength, ...
            'onset_results_root', onsetResultsRoot, ...
            'rebuild_datasets', opts.rebuild_datasets, ...
            'keep_runs', opts.keep_runs, 'run_label', opts.run_label);
    end

    %% event-kernel ("onset_residuals") encoding model: also its own run folder
    % psth_mode alone is enough here: csp_run_analysis_set auto-derives
    % min_spikes_source/tau_decay/kernel_length from it exactly as the onset
    % call above does, so event-kernel's neuron population and causal kernel
    % stay consistent with whichever mode this sweep is running under.
    %
    % run_label gets 'residuals' folded in (behaviour_set is 'onset' here too,
    % same as the core onset call above) so this run's folder reads
    % <timestamp>_onset_residuals instead of colliding on plain _onset with
    % the actually-different core sweep's run folder.
    residualsLabel = 'residuals';
    if ~isempty(opts.run_label)
        residualsLabel = sprintf('residuals_%s', opts.run_label);
    end
    if ismember('event_kernel', analyses)
        % positioned windows come from this call's own onset PLS unless told otherwise
        positioningRoot = opts.kernel_positioning_root;
        if positioned && isempty(positioningRoot)
            positioningRoot = report.onset.results_root;
        end
        report.event_kernel = csp_run_analysis_set('behaviour_set', 'onset', ...
            'analyses', {'event_kernel'}, 'datasets', opts.datasets, 'n_shuffle', opts.n_shuffle, ...
            'render', opts.render, 'psth_mode', psthMode, ...
            'kernel_window', opts.kernel_window, 'kernel_positioning_root', positioningRoot, ...
            'rebuild_datasets', opts.rebuild_datasets, ...
            'keep_runs', opts.keep_runs, 'run_label', residualsLabel);
    end

    %% kinematics event-kernel ("kinematics_residuals"): its own run folder too
    % The same model on the six joint angles. Every legacy-consistency knob is
    % passed explicitly, exactly as for the kinematics PLS above, so both kernel
    % models share one neuron population, causal kernel and correction; the
    % window span needs no knob, since both are capped by the same measured
    % step cycle. Positioned windows come from this call's own kinematics PLS,
    % never from the onset one (csp_run_event_kernel refuses a mismatch).
    if ismember('kinematics_kernel', analyses)
        positioningRoot = opts.kinematics_positioning_root;
        if positioned && isempty(positioningRoot)
            positioningRoot = report.kinematics.results_root;
        end
        report.kinematics_kernel = csp_run_analysis_set('behaviour_set', 'kinematics', ...
            'analyses', {'event_kernel'}, 'datasets', opts.datasets, 'n_shuffle', opts.n_shuffle, ...
            'render', opts.render, ...
            'multiple_comparison', plsCorrection, ...
            'min_spikes_source', neuronSelectionSource, ...
            'tau_decay', tauDecay, 'kernel_length', kernelLength, ...
            'kernel_window', opts.kernel_window, 'kernel_positioning_root', positioningRoot, ...
            'rebuild_datasets', opts.rebuild_datasets, ...
            'keep_runs', opts.keep_runs, 'run_label', residualsLabel);
    end

    fprintf('\ncsp_demo_all: done -- %s.\n', strjoin(analyses, '+'));
end

%% LOCAL_PARSE Name/value options for the merged entry point.
function opts = local_parse(varargin)
    opts = csp_parse_options( ...
        struct('datasets', 'all', 'analyses', 'all', 'n_shuffle', 200, ...
               'legacy_psth', true, 'psth_mode', 'modern', ...
               'segment_edge_crop_ms', NaN, 'export_summary_tables', true, ...
               'rebuild_datasets', false, 'run_label', '', 'keep_runs', Inf, ...
             'figure_output_subdir', '', 'render', true, 'frozen_psth_compare', false, ...
             'kernel_window', 'positioned', 'kernel_positioning_root', '', ...
             'kinematics_positioning_root', ''), ...
        'csp_demo_all', varargin);
end

%% LOCAL_PSTH_MODE Normalize the PSTH mode options exposed by the merged entry point.
function mode = local_psth_mode(opts)
    mode = validatestring(opts.psth_mode, {'modern', 'legacy_cleanup_v2'});
    if opts.legacy_psth
        mode = 'legacy_cleanup_v2';
    end
end

%% LOCAL_PLS_CORRECTION Keep legacy-cleanup_v2 sweeps on the legacy raw PLS null.
function correction = local_pls_correction(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        correction = 'none';
    else
        correction = 'max_stat_fwer';
    end
end

%% LOCAL_SEGMENT_EDGE_CROP Keep legacy-cleanup_v2 sweeps on cleanup_v2's own interior crop.
function cropMs = local_segment_edge_crop(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        cropMs = 400;
    else
        cropMs = 0;
    end
end

%% LOCAL_PLS_TAU_DECAY Keep legacy-cleanup_v2 sweeps on cleanup_v2's own shared causal kernel.
function tauDecay = local_pls_tau_decay(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        tauDecay = 2;
    else
        tauDecay = 5;
    end
end

%% LOCAL_PLS_KERNEL_LENGTH Keep legacy-cleanup_v2 sweeps on cleanup_v2's own shared causal kernel.
function kernelLength = local_pls_kernel_length(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        kernelLength = 10;
    else
        kernelLength = 25;
    end
end

%% LOCAL_NEURON_SELECTION_SOURCE Keep legacy-cleanup_v2 sweeps on cleanup_v2's own neuron inclusion rule.
function source = local_neuron_selection_source(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        source = 'legacy_ref_table';
    else
        source = 'core';
    end
end

%% LOCAL_RESOLVE_ANALYSES Expand 'all' (now the full typical run) and analysis dependencies.
%
% 'all' used to deliberately exclude 'kinematics'/'event_kernel' (each wrote
% to its own tree, so they had to be named explicitly). Now that every
% behaviour_set/analysis group already gets its own run folder regardless,
% there is no such cost to bundling them into the default -- and bundling
% them is exactly "the typical current run" this file exists to make easy.
function analyses = local_resolve_analyses(spec)
    coreAll = {'psth', 'psth_bouts', 'pls', 'phase_dtw', 'psth_pls_compare'};
    known = [coreAll, {'kinematics', 'event_kernel', 'kinematics_kernel'}];
    if ischar(spec) || isstring(spec)
        spec = cellstr(spec);
    end
    spec = lower(cellstr(spec(:)'));
    if any(strcmp(spec, 'all'))
        analyses = known;
        return
    end
    unknown = setdiff(spec, known);
    if ~isempty(unknown)
        error('csp_demo_all:badAnalysis', ...
            'Unknown analysis %s. Valid: %s, or ''all''.', ...
            strjoin(unknown, ', '), strjoin(known, ', '));
    end
    % Keep the canonical order rather than the order they were typed, so the log
    % and the figure list read the same however the call was written.
    analyses = known(ismember(known, spec));
    if ismember('psth_pls_compare', analyses)
        analyses = known(ismember(known, [analyses, {'psth', 'pls'}]));
    end
    % Fig. 20 is a standard PSTH diagnostic. Selecting PSTH includes its lightweight
    % derived bout artifact; selecting the bout artifact directly includes the PSTH
    % it consumes.
    if any(ismember({'psth', 'psth_bouts'}, analyses))
        analyses = known(ismember(known, [analyses, {'psth', 'psth_bouts'}]));
    end
end
