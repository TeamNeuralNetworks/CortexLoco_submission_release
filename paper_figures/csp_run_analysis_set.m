%% CSP_RUN_ANALYSIS_SET Run a chosen set of analyses over one behaviour set, into one timestamped run folder.
%
%   report = csp_run_analysis_set('behaviour_set', 'onset', 'analyses', {'psth', 'pls'})
%   report = csp_run_analysis_set('behaviour_set', 'kinematics', 'analyses', {'pls'})
%
% The shared engine behind csp_run_onset_batch, csp_run_kinematics_batch and
% csp_demo_all, all of which are thin presets/dispatchers over this. Replaces
% the near-duplicate batch scripts this project used to have
% (csp_run_restructured_batch, csp_run_joint_angles_mouse_x_batch,
% csp_run_event_kernel_batch, and csp_demo_all's own hand-rolled loop), each
% of which redirected into its own subtree or reimplemented the same
% compute-loop-then-report skeleton.
%
% Instead, every call is one csp_begin_run session: everything this call
% writes -- Results artifacts, figures, summary tables, the reference-table
% snapshot, the global-model-table snapshot -- lands under one
% runs/<timestamp>_<behaviour_set>[_<run_label>]/ folder, self-contained and
% shareable ("here's the run from yesterday with the new settings"). Runs are
% never auto-pruned (keep = Inf); see CLAUDE.md's "Run hygiene" section for
% the cleanup expectation this implies for scratch/test invocations.
%
% BEHAVIOUR_SET fixes which behaviour_spec every analysis uses:
%   'onset'       R/L swing/stance (the 4 default step events). Every
%                 analysis is valid: psth, psth_bouts, pls, phase_dtw, event_kernel,
%                 psth_pls_compare (needs both psth and pls in the same call).
%   'kinematics'  the 6 continuous bilateral hindlimb joint-angle targets. 'pls'
%                 and 'event_kernel' are both valid -- psth, phase_dtw and
%                 psth_pls_compare still need discrete events. event_kernel's
%                 own cycle-period guard is measured from ds.event_matrix (the
%                 dataset's onset channels), never from the fitted continuous
%                 channels, so it stays meaningful here too.
%
% Feeds every analysis it ran into csp_augment_reference_table (columns
% PLS2_<set>_*, PSTH_onset_*, onset_residuals_*/kinematics_residuals_*) and,
% for pls, into csp_export_global_model_table -- both write their snapshot
% into this run's own tables/ folder (see those functions' own docs for why).
%
% OPTIONS
%   'behaviour_set'      'onset' or 'kinematics' (required)
%   'analyses'           cellstr subset of {'psth', 'psth_bouts', 'pls',
%                        'phase_dtw', 'psth_pls_compare', 'event_kernel',
%                        'reliability'} (required). 'reliability' needs 'psth'
%                        in the same call and psth_mode 'legacy_cleanup_v2' --
%                        it re-aligns cleanup_v2's own trial-by-trial response
%                        reliability (see csp_run_reliability.m), which is
%                        only defined against cleanup_v2's legacy PSTH.
%   'datasets'           'all' or any csp_resolve_datasets specification
%   'n_shuffle'          segment-circular surrogate count (default 200)
%   'rebuild_datasets'   rebuild Dataset artifacts (default false)
%   'render'             export the relevant manifest figures (default true)
%   'psth_mode'          'modern' (default) or 'legacy_cleanup_v2' -- routes
%                        psth through csp_run_psth_cleanup_v2_compat. Unless
%                        given explicitly, 'multiple_comparison' defaults to
%                        'none' and 'min_spikes_source' to 'legacy_ref_table'
%                        under legacy mode (matching cleanup_v2's own raw
%                        null and neuron-inclusion rule), 'max_stat_fwer' /
%                        'core' otherwise.
%   'segment_edge_crop_ms' symmetric crop inside each observed segment for
%                        both PSTH event onsets and PLS target rows (default:
%                        derived from psth_mode -- 400 under legacy_cleanup_v2,
%                        reproducing cleanup_v2's interior crop, 0 otherwise)
%   'multiple_comparison' PLS null correction (default: derived from psth_mode)
%   'min_spikes_source'  'core' or 'legacy_ref_table'; see csp_params_pls.m's
%                        min_spikes_source (default: derived from psth_mode)
%   'tau_decay'          PLS/event-kernel causal-kernel decay tau, samples
%                        (default: derived from psth_mode -- 2 under
%                        legacy_cleanup_v2, matching cleanup_v2's shared
%                        causal kernel, 5 otherwise)
%   'kernel_length'      PLS/event-kernel causal-kernel support length,
%                        samples (default: derived from psth_mode -- 10 under
%                        legacy_cleanup_v2, 25 otherwise)
%   'export_summary_tables' write the joined PLS/PSTH per-dataset and
%                        per-neuron summary tables (default true), whenever
%                        this call ran both 'psth' and 'pls'
%   'figure_output_subdir' optional subfolder under this run's figures/ for
%                        the manifest-driven exports
%   'kernel_window'      event-kernel window placement: 'fixed' (default,
%                        params.kernel_range_ms for every neuron) or 'positioned'
%                        (each neuron's window placed on its two leading onset
%                        peaks; see csp_event_kernel_positions). A positioned run
%                        writes reference-table columns under its own prefix,
%                        <set>_residuals_positioned[_psth], beside the fixed ones.
%   'kernel_window_source' which onset analysis supplies those two leading
%                        peaks for a positioned run: 'pls' (default, the onset
%                        lag scan) or 'psth' (the onset PSTH's own peak-z lag
%                        per event). See csp_params_event_kernel.m's
%                        window_source. Ignored when 'kernel_window' is 'fixed'.
%   'kernel_positioning_root' results root holding the onset PLS or PSTH
%                        results that place the windows
%                        (<root>/pls/<dataset_id>/pls_*/results.mat or
%                        <root>/psth/<dataset_id>/psth_*/results.mat, matching
%                        'kernel_window_source'; e.g. an onset run's data/
%                        folder). Required when 'kernel_window' is 'positioned'.
%   'keep_runs'          runs to retain for this behaviour_set's label,
%                        passed to csp_begin_run (default Inf -- no pruning)
%   'run_label'          optional extra tag appended after the behaviour_set
%                        in the run folder name
%
% After any call that ran 'event_kernel', csp_run_kernel_pls_agreement compares
% each neuron's most specifically encoded channel (event kernel) with its
% preferred channel (onset PLS) from this call's reference-table snapshot:
% tables always, figure when 'render' is true, skipped with a message when the
% snapshot holds no onset PLS columns yet.
%
% Author: Charlotte Bichara, Antoine Valera

function report = csp_run_analysis_set(varargin)
    defaults = struct( ...
        'behaviour_set', '', ...
        'analyses', {{}}, ...
        'datasets', 'all', ...
        'n_shuffle', 200, ...
        'rebuild_datasets', false, ...
        'render', true, ...
        'psth_mode', 'modern', ...
        'segment_edge_crop_ms', NaN, ...
        'multiple_comparison', '', ...
        'min_spikes_source', '', ...
        'tau_decay', NaN, ...
        'kernel_length', NaN, ...
        'export_summary_tables', true, ...
        'figure_output_subdir', '', ...
        'kernel_window', 'fixed', ...
        'kernel_window_source', 'pls', ...
        'kernel_positioning_root', '', ...
        'keep_runs', Inf, ...
        'run_label', '');
    opts = csp_parse_options(defaults, 'csp_run_analysis_set', varargin);
    [behaviourSet, analyses] = local_validate(opts);
    psthMode = validatestring(opts.psth_mode, {'modern', 'legacy_cleanup_v2'}, ...
        'csp_run_analysis_set', 'psth_mode');

    % Legacy-mode PSTH already gates neurons on numSPK_allsteps (see
    % csp_run_psth_cleanup_v2_compat.m); modern PSTH, PLS, phase and the
    % event-kernel need the same rule in the same call, or the analyses would
    % be comparing different neuron
    % populations against each other -- unless the caller explicitly asked
    % for something else.
    multipleComparison = opts.multiple_comparison;
    if isempty(multipleComparison)
        multipleComparison = local_pls_correction(psthMode);
    end
    minSpikesSource = opts.min_spikes_source;
    if isempty(minSpikesSource)
        minSpikesSource = local_neuron_selection_source(psthMode);
    end
    % Same reasoning for the crop and the shared causal kernel: cleanup_v2's
    % own PLS/event-kernel smoothing used tau_decay=2, kernel_length=10 and a
    % 400 ms interior crop, not this codebase's modern defaults, so a legacy
    % sweep needs those constants too or "same Z-scores/smoothing/filters as
    % cleanup_v2" silently stops being true past the PSTH step.
    segmentEdgeCropMs = opts.segment_edge_crop_ms;
    if isnan(segmentEdgeCropMs)
        segmentEdgeCropMs = local_segment_edge_crop(psthMode);
    end
    tauDecay = opts.tau_decay;
    if isnan(tauDecay)
        tauDecay = local_pls_tau_decay(psthMode);
    end
    kernelLength = opts.kernel_length;
    if isnan(kernelLength)
        kernelLength = local_pls_kernel_length(psthMode);
    end

    %% one timestamped, self-contained run folder for everything this call writes
    label = behaviourSet;
    if ~isempty(opts.run_label)
        label = sprintf('%s_%s', behaviourSet, opts.run_label);
    end
    % struct(...) treats a cell-array VALUE as a request to build a struct
    % ARRAY (one element per cell), not a scalar struct whose field holds
    % that cell -- wrap opts.datasets so an explicit cellstr dataset list
    % doesn't silently turn meta into a multi-element struct array (which
    % then makes meta.(field) a comma-separated list wherever a cellstr
    % dataset list is passed explicitly).
    % The manifest records the settings every analysis actually receives, not
    % just psth_mode: a kinematics or kernel-only run has no PSTH step, and its
    % legacy-consistent settings arrive as explicit options (csp_demo_all
    % passes them), so psth_mode alone would read 'modern' for a run that used
    % the legacy settings throughout.
    runMeta = struct( ...
        'behaviour_set', behaviourSet, 'analyses', strjoin(analyses, '+'), ...
        'datasets', {opts.datasets}, 'n_shuffle', opts.n_shuffle, ...
        'settings_profile', local_settings_profile(analyses, minSpikesSource, ...
            multipleComparison, tauDecay, kernelLength, segmentEdgeCropMs), ...
        'psth_mode', local_manifest_psth_mode(analyses, psthMode), ...
        'min_spikes_source', minSpikesSource, 'multiple_comparison', multipleComparison, ...
        'tau_decay', tauDecay, 'kernel_length', kernelLength, ...
        'segment_edge_crop_ms', local_manifest_crop(analyses, segmentEdgeCropMs));
    if ismember('event_kernel', analyses)
        runMeta.kernel_window = opts.kernel_window;
        if strcmp(opts.kernel_window, 'positioned')
            runMeta.kernel_window_source = opts.kernel_window_source;
            runMeta.kernel_positioning_root = char(opts.kernel_positioning_root);
        end
    end
    runInfo = csp_begin_run('label', label, 'keep', opts.keep_runs, 'meta', runMeta);

    datasetIds = csp_resolve_datasets(opts.datasets);
    datasetParams = csp_params_dataset();
    [psthParams, plsParams, phaseParams, kernelParams] = local_analysis_params( ...
        behaviourSet, opts, psthMode, multipleComparison, minSpikesSource, ...
        segmentEdgeCropMs, tauDecay, kernelLength);

    fprintf('\n%s\n', repmat('=', 1, 76));
    fprintf(' %s: %d datasets, %s, %d shuffles, psth_mode = %s\n', runInfo.run_id, ...
        numel(datasetIds), strjoin(analyses, '+'), opts.n_shuffle, psthMode);
    fprintf(' data: %s\n figures: %s\n tables: %s\n%s\n', ...
        runInfo.results_root, runInfo.figures_root, runInfo.tables_root, repmat('=', 1, 76));

    %% run every requested analysis, in dependency order, for every dataset
    runTimer = tic;
    psthResultCells = cell(numel(datasetIds), 1);
    plsResultCells = cell(numel(datasetIds), 1);
    kernelResultCells = cell(numel(datasetIds), 1);
    plsPeakTables = cell(numel(datasetIds), 1);
    boutParamsId = '';
    compareParamsId = '';
    % Legacy PSTH mode rebuilds its own params object (and hashes it under a
    % different label) inside csp_run_psth, so the id it actually wrote
    % results under can differ from csp_params_id(psthParams, 'psth'). Read
    % the id back off the artifact rather than re-deriving it; same idea for
    % pls even though it never rehashes today, for symmetry and safety.
    psthParamsIdActual = '';
    plsParamsIdActual = '';

    %% event-kernel window placement, checked before any dataset is processed
    validatestring(opts.kernel_window, {'fixed', 'positioned'}, 'csp_run_analysis_set', 'kernel_window');
    windowSource = validatestring(opts.kernel_window_source, {'pls', 'psth'}, ...
        'csp_run_analysis_set', 'kernel_window_source');
    positionedKernel = ismember('event_kernel', analyses) && strcmp(opts.kernel_window, 'positioned');
    if positionedKernel && isempty(opts.kernel_positioning_root)
        error('csp_run_analysis_set:noPositioningRoot', ...
            ['kernel_window ''positioned'' needs ''kernel_positioning_root'': the results root ' ...
             'holding the PLS or PSTH results (matching kernel_window_source) that place each ' ...
             'neuron''s window.']);
    end
    if positionedKernel && strcmp(behaviourSet, 'kinematics') && strcmp(windowSource, 'psth')
        error('csp_run_analysis_set:kinematicsPsthPositioning', ...
            ['kernel_window_source ''psth'' positions from the onset PSTH''s discrete-event ' ...
             'peaks, which do not correspond to this kernel''s continuous kinematic channels. ' ...
             'Use kernel_window_source ''pls'' (with a kinematics PLS run under ' ...
             'kernel_positioning_root) or kernel_window ''fixed''.']);
    end
    % A positioned kernel writes its own columns, so the fixed-window columns
    % inherited from earlier runs stay intact beside it. Onset and kinematics
    % kernels write under different prefixes too, since they are different
    % models over different channels.
    if strcmp(behaviourSet, 'onset')
        kernelPrefix = 'onset_residuals';
    else
        kernelPrefix = 'kinematics_residuals';
    end
    if positionedKernel
        kernelPrefix = [kernelPrefix, '_positioned'];
        if strcmp(windowSource, 'psth')
            kernelPrefix = [kernelPrefix, '_psth'];
        end
    end

    for i = 1:numel(datasetIds)
        id = datasetIds{i};
        fprintf('\n[%d/%d] %s -- Dataset\n', i, numel(datasetIds), id);
        csp_build_dataset(id, 'params', datasetParams, ...
            'rebuild', opts.rebuild_datasets, 'save', true);

        psth = [];
        if ismember('psth', analyses)
            fprintf('[%d/%d] %s -- PSTH\n', i, numel(datasetIds), id);
            psth = csp_run_psth(id, 'dataset_params', datasetParams, 'params', psthParams, 'save', true);
            psthResultCells{i} = psth;
            psthParamsIdActual = psth.provenance.params_id;
        end
        if ismember('psth_bouts', analyses)
            bouts = csp_run_psth_bouts(id, psth, 'dataset_params', datasetParams, 'save', true);
            boutParamsId = bouts.provenance.params_id;
        end
        if ismember('reliability', analyses)
            fprintf('[%d/%d] %s -- reliability\n', i, numel(datasetIds), id);
            csp_run_reliability(id, psth, 'dataset_params', datasetParams, 'save', true);
        end

        pls = [];
        if ismember('pls', analyses)
            fprintf('[%d/%d] %s -- PLS (%s)\n', i, numel(datasetIds), id, behaviourSet);
            [pls, plsLongTable] = csp_run_pls(id, 'dataset_params', datasetParams, ...
                'params', plsParams, 'save', true);
            plsResultCells{i} = pls;
            plsParamsIdActual = pls.provenance.params_id;
            plsPeakTables{i} = local_pls_peak_rows(plsLongTable);
        end
        if ismember('phase_dtw', analyses)
            csp_run_phase_dtw(id, 'dataset_params', datasetParams, 'params', phaseParams, 'save', true);
        end
        if ismember('event_kernel', analyses)
            fprintf('[%d/%d] %s -- event kernel (%s)\n', i, numel(datasetIds), id, behaviourSet);
            positioningPls = [];
            positioningPsth = [];
            if positionedKernel && strcmp(windowSource, 'pls')
                positioningPls = local_load_positioning_pls(opts.kernel_positioning_root, id);
            elseif positionedKernel
                positioningPsth = local_load_positioning_psth(opts.kernel_positioning_root, id);
            end
            kernelResultCells{i} = csp_run_event_kernel(id, 'params', kernelParams, ...
                'positioning_pls', positioningPls, 'positioning_psth', positioningPsth, ...
                'save', true, 'render', false);
        end
        if ismember('psth_pls_compare', analyses)
            if strcmp(multipleComparison, 'none')
                comparison = csp_run_psth_pls_compare(pls, psth, 'save', true, 'pls_correction', 'raw');
            else
                comparison = csp_run_psth_pls_compare(pls, psth, 'save', true);
            end
            compareParamsId = comparison.provenance.params_id;
        end
    end

    %% summary tables, only meaningful when this call ran both psth and pls
    summaryDir = '';
    if opts.export_summary_tables && ismember('psth', analyses) && ismember('pls', analyses)
        fprintf('\n--- summary tables ---\n');
        [~, ~, summaryDir] = csp_export_summary_tables('datasets', datasetIds, ...
            'pls_params_id', plsParamsIdActual, 'psth_params_id', psthParamsIdActual, 'save', true);
    end

    %% augment the reference table with every per-neuron model this call ran
    refTable = []; refTablePath = '';
    entries = local_augmentation_entries(behaviourSet, analyses, plsPeakTables, ...
        psthResultCells, kernelResultCells, runInfo.results_root, kernelPrefix);
    if ~isempty(entries)
        [refTable, refTablePath] = csp_augment_reference_table(entries);
    end

    %% event kernel against PLS: is the most specific channel the preferred one?
    % Reads this call's own snapshot, which inherits the newest PLS columns
    % from earlier runs. No PLS in that history is not an error for a
    % kernel-only sweep, just nothing to compare yet. Each kernel is compared
    % with the PLS over its own channels: the onset kernel with PLS2_onset,
    % the kinematics kernel with PLS2_kin.
    kernelAgreement = [];
    if ismember('event_kernel', analyses) && ~isempty(refTablePath)
        if strcmp(behaviourSet, 'onset')
            preferredPrefix = 'PLS2_onset';
        else
            preferredPrefix = 'PLS2_kin';
        end
        try
            kernelAgreement = csp_run_kernel_pls_agreement('ref_table_path', refTablePath, ...
                'kernel_prefix', kernelPrefix, 'preferred_prefix', preferredPrefix, ...
                'render', opts.render);
        catch ME
            if ~strcmp(ME.identifier, 'csp_kernel_pls_agreement:missingColumns')
                rethrow(ME);
            end
            fprintf('csp_run_analysis_set: kernel/PLS agreement skipped -- %s\n', ME.message);
        end
    end

    %% the population/global PLS numbers get their own table, not the per-neuron one
    globalModelTable = []; globalModelPath = '';
    if ismember('pls', analyses)
        [globalModelTable, globalModelPath] = csp_export_global_model_table( ...
            plsResultCells, behaviourSet);
    end

    %% optionally draw every manifest figure for the analyses this call ran
    figurePaths = {};
    if opts.render
        fprintf('\n--- figure export ---\n');
        paramsIds = local_params_ids(analyses, psthParams, plsParams, phaseParams, kernelParams, ...
            boutParamsId, compareParamsId, psthParamsIdActual, plsParamsIdActual);
        figureRows = local_drawable(datasetIds, analyses);
        if isempty(figureRows)
            fprintf('csp_run_analysis_set: nothing in the manifest to draw for %s.\n', ...
                strjoin(analyses, '+'));
        else
            figurePaths = csp_make_all_figures('rows', figureRows, 'datasets', datasetIds, ...
                'params_id', paramsIds, 'output_subdir', opts.figure_output_subdir, 'close', true);
        end
    end

    %% assemble the summary report
    report = struct( ...
        'run_id', runInfo.run_id, ...
        'behaviour_set', behaviourSet, ...
        'analyses', {analyses}, ...
        'datasets', {datasetIds}, ...
        'n_shuffle', opts.n_shuffle, ...
        'psth_mode', psthMode, ...
        'dataset_params_id', csp_params_id(datasetParams, 'dataset'), ...
        'results_root', runInfo.results_root, ...
        'figures_root', runInfo.figures_root, ...
        'tables_root', runInfo.tables_root, ...
        'summary_dir', summaryDir, ...
        'reference_table', refTable, ...
        'reference_table_path', refTablePath, ...
        'global_model_table', globalModelTable, ...
        'global_model_table_path', globalModelPath, ...
        'kernel_pls_agreement', kernelAgreement, ...
        'figure_paths', {figurePaths}, ...
        'elapsed_s', toc(runTimer), ...
        'completed_at', char(datetime('now')));
    save(fullfile(runInfo.results_root, 'batch_report.mat'), 'report', '-v7.3');
    fprintf('\n%s complete in %.0f s.\n', runInfo.run_id, report.elapsed_s);
end

%% LOCAL_VALIDATE Check behaviour_set/analyses and their dependencies, return them normalized.
function [behaviourSet, analyses] = local_validate(opts)
    behaviourSet = validatestring(opts.behaviour_set, {'onset', 'kinematics'}, ...
        'csp_run_analysis_set', 'behaviour_set');
    known = {'psth', 'psth_bouts', 'pls', 'phase_dtw', 'psth_pls_compare', 'event_kernel', ...
        'reliability'};
    analyses = cellstr(opts.analyses);
    if isempty(analyses)
        error('csp_run_analysis_set:noAnalyses', 'analyses must name at least one of: %s.', ...
            strjoin(known, ', '));
    end
    unknown = analyses(~ismember(analyses, known));
    if ~isempty(unknown)
        error('csp_run_analysis_set:unknownAnalysis', 'Unknown analysis: %s. Known: %s.', ...
            strjoin(unknown, ', '), strjoin(known, ', '));
    end
    if strcmp(behaviourSet, 'kinematics')
        % pls and event_kernel both fit continuous behaviour_spec channels
        % directly; psth/phase_dtw/psth_pls_compare need discrete events, which the
        % continuous kinematic targets do not have.
        kinematicsAllowed = {'pls', 'event_kernel'};
        kinematicsUnknown = analyses(~ismember(analyses, kinematicsAllowed));
        if ~isempty(kinematicsUnknown)
            error('csp_run_analysis_set:kinematicsAnalysesUnsupported', ...
                ['behaviour_set ''kinematics'' only supports analyses from {''pls'', ' ...
                 '''event_kernel''} -- got %s. The continuous targets have no discrete ' ...
                 'events for psth/phase_dtw/psth_pls_compare.'], strjoin(kinematicsUnknown, ', '));
        end
    end
    if ismember('psth_bouts', analyses) && ~ismember('psth', analyses)
        error('csp_run_analysis_set:boutsNeedPsth', 'psth_bouts requires psth in the same call.');
    end
    if ismember('psth_pls_compare', analyses) && ~(ismember('psth', analyses) && ismember('pls', analyses))
        error('csp_run_analysis_set:compareNeedsBoth', ...
            'psth_pls_compare requires both psth and pls in the same call.');
    end
    if ismember('reliability', analyses) && ~ismember('psth', analyses)
        error('csp_run_analysis_set:reliabilityNeedsPsth', ...
            'reliability requires psth in the same call.');
    end
    if ismember('reliability', analyses) && ~strcmp(opts.psth_mode, 'legacy_cleanup_v2')
        error('csp_run_analysis_set:reliabilityNeedsLegacyPsth', ...
            ['reliability re-aligns cleanup_v2''s own aligned rows, so it only ' ...
             'makes sense under psth_mode ''legacy_cleanup_v2''.']);
    end
end

%% LOCAL_PLS_CORRECTION Keep legacy-cleanup_v2 calls on the legacy raw PLS null, unless told otherwise.
function correction = local_pls_correction(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        correction = 'none';
    else
        correction = 'max_stat_fwer';
    end
end

%% LOCAL_SETTINGS_PROFILE 'legacy_cleanup_v2' or 'modern' when every resolved setting matches that profile, else 'custom'.
%
% Compared against the same local_* defaults each profile derives from, so the
% label can never drift from what the profiles actually are. The crop is only
% compared when an analysis in this call uses it (PSTH, PLS).
function profile = local_settings_profile(analyses, minSpikesSource, multipleComparison, ...
        tauDecay, kernelLength, segmentEdgeCropMs)
    usesCrop = any(ismember(analyses, {'psth', 'psth_bouts', 'pls', 'psth_pls_compare'}));
    profile = 'custom';
    for candidate = {'legacy_cleanup_v2', 'modern'}
        mode = candidate{1};
        matches = strcmp(minSpikesSource, local_neuron_selection_source(mode)) && ...
            strcmp(multipleComparison, local_pls_correction(mode)) && ...
            tauDecay == local_pls_tau_decay(mode) && ...
            kernelLength == local_pls_kernel_length(mode) && ...
            (~usesCrop || segmentEdgeCropMs == local_segment_edge_crop(mode));
        if matches
            profile = mode;
            return
        end
    end
end

%% LOCAL_MANIFEST_PSTH_MODE The PSTH mode, or 'n/a' when this call runs no PSTH step.
function value = local_manifest_psth_mode(analyses, psthMode)
    if any(ismember(analyses, {'psth', 'psth_bouts', 'psth_pls_compare'}))
        value = psthMode;
    else
        value = 'n/a (no PSTH step in this run)';
    end
end

%% LOCAL_MANIFEST_CROP The segment-edge crop, or 'n/a' when no analysis in this call uses it.
function value = local_manifest_crop(analyses, segmentEdgeCropMs)
    if any(ismember(analyses, {'psth', 'psth_bouts', 'pls', 'psth_pls_compare'}))
        value = segmentEdgeCropMs;
    else
        value = 'n/a (not used by these analyses)';
    end
end

%% LOCAL_NEURON_SELECTION_SOURCE Keep legacy-cleanup_v2 calls on cleanup_v2's own neuron inclusion rule.
function source = local_neuron_selection_source(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        source = 'legacy_ref_table';
    else
        source = 'core';
    end
end

%% LOCAL_SEGMENT_EDGE_CROP Keep legacy-cleanup_v2 calls on cleanup_v2's own interior crop.
function cropMs = local_segment_edge_crop(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        cropMs = 400;
    else
        cropMs = 0;
    end
end

%% LOCAL_PLS_TAU_DECAY Keep legacy-cleanup_v2 calls on cleanup_v2's own shared causal kernel.
function tauDecay = local_pls_tau_decay(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        tauDecay = 2;
    else
        tauDecay = 5;
    end
end

%% LOCAL_PLS_KERNEL_LENGTH Keep legacy-cleanup_v2 calls on cleanup_v2's own shared causal kernel.
function kernelLength = local_pls_kernel_length(psthMode)
    if strcmp(psthMode, 'legacy_cleanup_v2')
        kernelLength = 10;
    else
        kernelLength = 25;
    end
end

%% LOCAL_ANALYSIS_PARAMS Build this behaviour_set's params for whichever analyses were requested.
function [psthParams, plsParams, phaseParams, kernelParams] = local_analysis_params( ...
        behaviourSet, opts, psthMode, multipleComparison, minSpikesSource, ...
        segmentEdgeCropMs, tauDecay, kernelLength)
    psthParams = []; plsParams = []; phaseParams = []; kernelParams = [];
    switch behaviourSet
        case 'onset'
            psthParams = csp_params_psth('n_shuffle', opts.n_shuffle, ...
                'segment_edge_crop_ms', segmentEdgeCropMs, ...
                'psth_mode', psthMode, 'min_spikes_source', minSpikesSource);
            plsParams = csp_params_pls('n_shuffle', opts.n_shuffle, ...
                'segment_edge_crop_ms', segmentEdgeCropMs, ...
                'multiple_comparison', multipleComparison, ...
                'min_spikes_source', minSpikesSource, ...
                'tau_decay', tauDecay, 'kernel_length', kernelLength);
            phaseParams = csp_params_phase_dtw('n_shuffle', opts.n_shuffle, ...
                'min_spikes_source', minSpikesSource);
            % Same causal kernel as the PLS side, so held-out EV there and
            % held-out R2 here stay comparably filtered (see
            % csp_params_event_kernel.m's own docstring on this). Also needs
            % the same multiple_comparison as the PLS side, for the same
            % reason: a legacy_cleanup_v2 sweep's PSTH/PLS both run with no
            % cross-neuron correction, and the event-kernel model has to match
            % or its significance decisions would be held to a stricter
            % standard than the other two analyses in the same sweep.
            kernelParams = csp_params_event_kernel('n_shuffle', opts.n_shuffle, ...
                'multiple_comparison', multipleComparison, ...
                'min_spikes_source', minSpikesSource, ...
                'tau_decay', tauDecay, 'kernel_length', kernelLength, ...
                'window_mode', opts.kernel_window, 'window_source', opts.kernel_window_source);
        case 'kinematics'
            plsParams = csp_params_pls( ...
                'behaviour_spec', local_kinematics_behaviour_spec(), ...
                'smooth_behaviour', false, ...
                'n_shuffle', opts.n_shuffle, ...
                'multiple_comparison', multipleComparison, ...
                'segment_edge_crop_ms', segmentEdgeCropMs, ...
                'min_spikes_source', minSpikesSource, ...
                'tau_decay', tauDecay, 'kernel_length', kernelLength);
            % Same continuous channels as the kinematics PLS above; unlike the
            % PLS side the predictors here stay unsmoothed regardless (see
            % csp_params_event_kernel.m), which is the model's own convention,
            % not something behaviour_set changes.
            kernelParams = csp_params_event_kernel( ...
                'behaviour_spec', local_kinematics_behaviour_spec(), ...
                'n_shuffle', opts.n_shuffle, ...
                'multiple_comparison', multipleComparison, ...
                'min_spikes_source', minSpikesSource, ...
                'tau_decay', tauDecay, 'kernel_length', kernelLength, ...
                'window_mode', opts.kernel_window, 'window_source', opts.kernel_window_source);
    end
end

%% LOCAL_PLS_PEAK_ROWS One row per (dataset, cluster, behaviour) for the canonical PLS2 reference-table export.
%
% plsLongTable.pls2_is_peak marks a neuron x behaviour's peak lag only when
% csp_pls2_analysis.m found real lag-dependent structure to attribute (see its
% own comment on leaving best_lag_idx NaN for a flat/zero lag_effect profile
% rather than reporting a meaningless tie-broken lag). Filtering straight on
% pls2_is_peak therefore drops the row for ANY neuron x behaviour with no such
% structure -- and a neuron with no real per-lag attribution on every
% behaviour vanishes from the PLS2 export entirely, even though
% pls2_full_ev/pls2_p_value/pls2_ev_threshold (the actual score, significance
% and threshold) don't vary by lag and are perfectly well-defined for it. That
% silently excluded exactly the low/no-effect neurons a significance-rate
% figure most needs in its denominator -- confirmed against dataset_summary's
% true neuron counts: the peak-only export matched only ~50-60% of the full
% analysed neuron population.
%
% Fix: keep every pls2_is_peak row (real attribution), and for whichever
% (dataset, cluster, behaviour) triples that leaves uncovered, fall back to
% that triple's nearest-to-zero-lag row -- the closest thing to the
% codebase's own canonical baseline lag elsewhere (e.g. the population
% zero/optimal/all-lag comparison). Nearest-to-zero rather than an exact
% lag_ms == 0 match because the lag grid is built from rounded SAMPLE offsets
% (csp_pls_design.m), so a non-round sampling rate can leave no row at
% exactly 0 ms. The fallback row's score/significance are identical to every
% other lag row for that neuron x behaviour (pls2_full_ev/pls2_p_value don't
% vary by lag); only lag_ms/pls2_lag_effect are attribution-specific, and
% reading that lag off a fallback row should be understood as "no real lag
% preference", not a genuine peak there.
function T = local_pls_peak_rows(plsLongTable)
    peak = plsLongTable(plsLongTable.pls2_is_peak, :);
    keyCols = {'dataset_id', 'cluster_id', 'behaviour'};

    [~, nearestZeroOrder] = sort(abs(plsLongTable.lag_ms));
    sortedByAbsLag = plsLongTable(nearestZeroOrder, :);
    [~, firstPerKey] = unique(sortedByAbsLag(:, keyCols), 'rows', 'stable');
    nearestZero = sortedByAbsLag(firstPerKey, :);

    isCovered = ismember(nearestZero(:, keyCols), peak(:, keyCols));
    T = [peak; nearestZero(~isCovered, :)];
end

%% LOCAL_KINEMATICS_BEHAVIOUR_SPEC The bilateral hindlimb joint-angle continuous-target preset.
%
% back1_x[position]/[speed]/[acceleration] used to be predicted targets here
% too; dropped -- back1_x is still read as raw marker data (it's the
% normalization reference the joint angles and X-coordinates are computed
% against, see csp_segment_behaviour.m), just no longer a PLS target itself.
function spec = local_kinematics_behaviour_spec()
    spec = { ...
        'right_ankle_*[angle]', ...
        'right_knee_*[angle]', ...
        'right_hip_*[angle]', ...
        'left_ankle_*[angle]', ...
        'left_knee_*[angle]', ...
        'left_hip_*[angle]'};
end

%% LOCAL_AUGMENTATION_ENTRIES Reference-table entries for whichever per-neuron models this call ran.
function entries = local_augmentation_entries(behaviourSet, analyses, plsPeakTables, ...
        psthResultCells, kernelResultCells, sourceFile, kernelPrefix)
    if strcmp(behaviourSet, 'onset'); tag = 'onset'; else; tag = 'kin'; end

    prefixes = {}; records = {};
    if ismember('pls', analyses)
        prefixes{end+1} = sprintf('PLS2_%s', tag);
        records{end+1} = csp_pls_peak_table_to_records(vertcat(plsPeakTables{:}));
    end
    if ismember('psth', analyses)
        prefixes{end+1} = 'PSTH_onset';
        records{end+1} = csp_psth_results_to_records(psthResultCells(~cellfun(@isempty, psthResultCells)));
    end
    if ismember('event_kernel', analyses)
        % "event_kernel" is this analysis's internal/API name (the token
        % csp_demo_all('analyses', {'event_kernel'}) and csp_run_analysis_set
        % accept); "onset_residuals"/"kinematics_residuals" is the export-facing
        % name for the same analysis -- what it's actually called day to day,
        % one per behaviour_set since they fit different channels. A positioned
        % run appends _positioned (and _psth for a PSTH-positioned one) so every
        % combination coexists in one table.
        prefixes{end+1} = kernelPrefix;
        records{end+1} = csp_event_kernel_results_to_records( ...
            kernelResultCells(~cellfun(@isempty, kernelResultCells)));
    end

    if isempty(prefixes)
        entries = struct([]);
        return
    end
    entries = struct('prefix', prefixes, 'records', records, ...
        'source_file', repmat({sourceFile}, 1, numel(prefixes)));
end

%% LOCAL_LOAD_POSITIONING_PLS The newest onset PLS results for one dataset under a results root.
function pls = local_load_positioning_pls(resultsRoot, datasetId)
    matches = dir(fullfile(char(resultsRoot), 'pls', datasetId, 'pls_*', 'results.mat'));
    if isempty(matches)
        error('csp_run_analysis_set:noPositioningPls', ...
            'No PLS results for %s under %s, so its kernel windows cannot be placed.', ...
            datasetId, fullfile(char(resultsRoot), 'pls'));
    end
    [~, newest] = max([matches.datenum]);
    pls = csp_load_artifact(fullfile(matches(newest).folder, matches(newest).name), ...
        csp_results_schema('pls'));
end

%% LOCAL_LOAD_POSITIONING_PSTH The newest onset PSTH results for one dataset under a results root.
function psth = local_load_positioning_psth(resultsRoot, datasetId)
    matches = dir(fullfile(char(resultsRoot), 'psth', datasetId, 'psth_*', 'results.mat'));
    if isempty(matches)
        error('csp_run_analysis_set:noPositioningPsth', ...
            'No onset PSTH results for %s under %s, so its kernel windows cannot be placed.', ...
            datasetId, fullfile(char(resultsRoot), 'psth'));
    end
    [~, newest] = max([matches.datenum]);
    psth = csp_load_artifact(fullfile(matches(newest).folder, matches(newest).name), ...
        csp_results_schema('psth'));
end

%% LOCAL_PARAMS_IDS The params_id struct csp_make_all_figures expects, one field per analysis this call ran.
%
% Prefers the id an analysis actually wrote its artifact under (captured
% during the loop) over re-hashing its params object here -- legacy-mode PSTH
% in particular rebuilds its own params internally under a different label,
% so the re-hashed id would otherwise point at a directory nothing wrote.
function paramsIds = local_params_ids(analyses, psthParams, plsParams, phaseParams, ...
        kernelParams, boutParamsId, compareParamsId, psthParamsIdActual, plsParamsIdActual)
    paramsIds = struct();
    if ismember('psth', analyses)
        paramsIds.psth = psthParamsIdActual;
        if isempty(paramsIds.psth); paramsIds.psth = csp_params_id(psthParams, 'psth'); end
    end
    if ismember('pls', analyses)
        paramsIds.pls = plsParamsIdActual;
        if isempty(paramsIds.pls); paramsIds.pls = csp_params_id(plsParams, 'pls'); end
    end
    if ismember('phase_dtw', analyses)
        paramsIds.phase_dtw = csp_params_id(phaseParams, 'phase_dtw');
    end
    if ismember('event_kernel', analyses)
        paramsIds.event_kernel = csp_params_id(kernelParams, 'event_kernel');
    end
    if ~isempty(boutParamsId)
        paramsIds.psth_bouts = boutParamsId;
    end
    if ~isempty(compareParamsId)
        paramsIds.psth_pls_compare = compareParamsId;
    end
end

%% LOCAL_DRAWABLE Rows whose analysis ran; group rows also need every dataset they pool.
%
% A group row declares which datasets it pools -- usually one condition -- so
% it is drawable exactly when this call covered that set, not only when it
% covered everything. A sweep of one condition should still produce that
% condition's group figures, not silently drop every group row.
%
% Returns ROW INDICES into csp_paper_manifest()'s own row order, not
% figure_id strings: several figures (e.g. fig05d_pls_preferred_lag_map) reuse
% the same figure_id for both their 'per_dataset' row and their per-condition
% 'group' rows, and csp_make_all_figures's name-based 'only' filter cannot
% tell those apart -- it would re-admit a specific group row this function
% just decided to skip, as soon as ANY other row sharing that name survives.
% Passing 'rows' (see csp_make_all_figures.m) selects the exact rows this
% function kept, nothing reused by name.
function figureRows = local_drawable(datasetIds, analyses)
    M = csp_paper_manifest();
    keep = false(1, numel(M));
    skipped = {};

    for i = 1:numel(M)
        if ~ismember(M(i).analysis, analyses)
            continue
        end
        % A row can join in a secondary analysis (e.g. the group pie also
        % wants psth_pls_compare, not just pls, to show the intersection).
        % Kinematics-only sweeps (analyses = {'pls'}) never run
        % psth_pls_compare, so a row needing it has to be skipped here too,
        % not just rows whose PRIMARY analysis wasn't requested.
        if ~isempty(M(i).secondary_analysis) && ~ismember(M(i).secondary_analysis, analyses)
            continue
        end
        if ~strcmp(M(i).scope, 'group')
            keep(i) = true;
            continue
        end
        required = local_required_datasets(M(i));
        if all(ismember(required, datasetIds))
            keep(i) = true;
        else
            skipped{end+1} = M(i).figure_id; %#ok<AGROW>
        end
    end

    figureRows = find(keep);
    if ~isempty(skipped)
        fprintf(['csp_run_analysis_set: skipping %d group figure(s) whose datasets were not\n' ...
                 '  all computed in this call: %s\n'], numel(skipped), strjoin(skipped, ', '));
    end
end

%% LOCAL_REQUIRED_DATASETS The dataset_ids a manifest row's 'datasets' spec resolves to.
function required = local_required_datasets(entry)
    spec = entry.datasets;
    if iscell(spec)
        required = spec(:)';
        return
    end
    token = lower(char(spec));
    if strcmp(token, 'all')
        required = csp_list_datasets().dataset_id';
    else
        required = csp_list_datasets(token).dataset_id';
    end
end
