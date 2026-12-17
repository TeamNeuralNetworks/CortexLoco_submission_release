%% CSP_PLS_LONG_TABLE_PEAKS Reduce a canonical PLS2 long table down to one row per neuron x behaviour peak.
%
%   T = csp_pls_long_table_peaks(longTable)
%   T = csp_pls_long_table_peaks(longTable, alpha)
%
% Restricts to the PLS2 contribution-peak rows and adds the
% percent/significance columns peak-table consumers want, so one helper owns
% the definition of the canonical exported PLS peak row. ALPHA defaults to
% 0.05 (every current csp_params_pls null_alpha default) rather than being
% assumed -- pass the run's own null.alpha explicitly if it ever differs.
%
% Author: Antoine Valera

function T = csp_pls_long_table_peaks(longTable, alpha)
    arguments
        longTable table
        alpha (1,1) double = 0.05
    end

    T = longTable(longTable.pls2_is_peak, :);
    T.best_ev_percent = 100 * T.pls2_full_ev;
    T.significant = T.pls2_p_value < alpha;
    T.significant_fwer = T.pls2_p_value_fwer < alpha;
    T = removevars(T, {'ev', 'pls2_is_peak'});
end
