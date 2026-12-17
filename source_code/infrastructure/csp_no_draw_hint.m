%% CSP_NO_DRAW_HINT What to say when an analysis is asked to draw by another name.
%
%   hint = csp_no_draw_hint('psth')
%
% csp_run_pls and csp_run_psth draw only through 'render', which
% delegates to csp_show. 'plot', 'figures', 'draw' and 'show' are all reasonable
% guesses at that flag and none of them is the spelling, so the error names the
% one that is rather than only reporting that the guess was wrong.
%
% Passed as the hint to csp_parse_options so all three say the same thing.
%
% Author: Charlotte Bichara, Antoine Valera

function hint = csp_no_draw_hint(analysis)
    arguments
        analysis (1,:) char
    end

    %% build the two-line hint, naming the actual option and the csp_show fallback
    hint = sprintf([ ...
        'To draw this analysis''s figures, the option is ''render'':\n' ...
        '  results = csp_run_%s(D, ''save'', false, ''render'', true);\n' ...
        'Equivalently, from a struct you already have or one loaded from disk:\n' ...
        '  csp_show(results)'], analysis);
end
