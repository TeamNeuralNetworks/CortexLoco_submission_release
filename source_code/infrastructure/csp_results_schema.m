%% CSP_RESULTS_SCHEMA The schema string each analysis currently writes.
%
%   schema = csp_results_schema('phase_dtw')   % 'csp.results.phase_dtw/1'
%
% One place declares the version, so the analysis that writes an artifact and
% the figure layer that loads it cannot disagree. They previously did: the
% writers named their own version while csp_make_all_figures asked for '/1'
% unconditionally, which meant the first bump anywhere broke every figure of
% that analysis with a schema mismatch rather than a useful message.
%
% BUMP THE VERSION when a stored field changes meaning or disappears -- readers
% of the old artifact would then be wrong. Adding a field that old readers
% simply ignore is still a bump here, because the artifact no longer round-trips
% to the previous layout and a reader expecting it should say so.
%
% Author: Charlotte Bichara, Antoine Valera

function schema = csp_results_schema(analysis)
    arguments
        analysis (1,:) char
    end

    %% the current version number per analysis
    versions = struct('pls', 7, 'psth', 5, 'psth_bouts', 1, ...
        'psth_pls_compare', 1, ...
        'event_lock_summary', 1, 'event_kernel', 1, 'summary', 3, ...
        'reliability', 2, 'optotagging', 1, 'correlograms', 1, ...
        'phase_dtw', 1);

    if ~isfield(versions, analysis)
        error('csp_results_schema:unknownAnalysis', ...
            'No results schema declared for analysis ''%s''. Known: %s.', ...
            analysis, strjoin(fieldnames(versions)', ', '));
    end

    schema = sprintf('csp.results.%s/%d', analysis, versions.(analysis));
end
