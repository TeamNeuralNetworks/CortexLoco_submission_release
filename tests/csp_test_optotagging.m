%% CSP_TEST_OPTOTAGGING Recomputed optotagging against the reference table's optotagging flag.
%
%   report = csp_test_optotagging()
%
% Runs csp_run_optotagging on every recording of the registry and compares each
% unit's tag with the optotagging column of the frozen reference table, matched
% on (mouse, recording, cluster). Also checks that the two EventOpto layouts are
% each read as the format their recording was saved in.
%
% Needs the 9 EventOpto.mat files under source/recordings/*/sorted_spikes, and
% the spikes toolbox (loadKSdir, psthAndBA) on the path.
%
% Author: Charlotte Bichara

function report = csp_test_optotagging()
    checks = {};
    p = csp_paths();

    %% load the frozen reference table
    refFile = fullfile(p.dataRoot, 'bridge', 'data', 'Ref_table_260909.mat');
    loaded = load(refFile, 'No_SS_Cluster_ID_Table');
    ref = loaded.No_SS_Cluster_ID_Table;

    %% recompute every recording and compare unit by unit
    R = csp_recordings();
    nCompared = 0;
    nDisagree = 0;
    nAbsent = 0;
    formats = strings(0, 1);
    for i = 1:height(R)
        res = csp_run_optotagging(R.recording_id{i}, 'save', false);
        formats(end+1, 1) = string(res.event_format); %#ok<AGROW>
        inRecording = string(ref.Mouse) == string(R.mouse_id{i}) & ...
            ref.Recording == csp_legacy_recording_number(R.recording_id{i});
        rows = find(inRecording);
        [found, at] = ismember(ref.Cluster_ID(rows), res.cluster_id);
        nAbsent = nAbsent + nnz(~found);
        tableTag = ref.optotagging(rows(found)) == 1;
        pipelineTag = res.optotagged(at(found));
        nCompared = nCompared + nnz(found);
        nDisagree = nDisagree + nnz(tableTag ~= pipelineTag);
    end
    checks{end+1} = local_check(sprintf('%d units compared with the table', nCompared), ...
        nCompared > 0);
    checks{end+1} = local_check('every table unit has a recomputed unit', nAbsent == 0);
    checks{end+1} = local_check('recomputed tags equal the table flag', nDisagree == 0);

    %% the two file layouts
    checks{end+1} = local_check('exactly one recording is read as seconds (m0041_s02)', ...
        nnz(formats == "seconds") == 1);

    %% onsets are on the spike clock, in ascending order
    ev = csp_read_opto_events('m0041_s02');
    checks{end+1} = local_check('seconds file gives onsets inside the recording, ascending', ...
        all(diff(ev.stim_onsets_s) > 0) && ev.stim_onsets_s(1) > 100);
    ev = csp_read_opto_events('m0023_s01');
    checks{end+1} = local_check('samples file gives seconds-scale onsets, ascending', ...
        all(diff(ev.stim_onsets_s) > 0) && ev.stim_onsets_s(1) > 100 && ev.stim_onsets_s(end) < 1e4);

    %% report
    report = struct2table(vertcat(checks{:}));
    fprintf('\n=== csp_test_optotagging ===\n');
    disp(report);
    if any(~report.passed)
        error('csp_test_optotagging:failed', '%d check(s) failed.', nnz(~report.passed));
    end
    fprintf('PASS: %d/%d checks.\n', height(report), height(report));
end

%% LOCAL_CHECK One named pass/fail row.
function check = local_check(name, passed)
    check = struct('check', string(name), 'passed', logical(passed));
end
