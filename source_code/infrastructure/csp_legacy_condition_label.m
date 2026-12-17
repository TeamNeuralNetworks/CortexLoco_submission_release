%% CSP_LEGACY_CONDITION_LABEL Translate a live condition name to the frozen legacy reference table's own vocabulary.
%
%   label = csp_legacy_condition_label(condition)
%
% Ref_table_260909.mat (bridge/data/) predates the "Rename catwalk datasets to
% runway" commit and still spells its Behavior column the old way: every row
% for what every live dataset_id/condition now calls 'runway' is stored as
% 'Catwalk'; 'ladder' was never renamed and needs only its usual
% capitalization. This is the one place that translation is declared, so
% every legacy-table lookup (csp_legacy_neuron_spike_counts.m,
% csp_augment_reference_table.m, csp_psth_pls_compare_from_ref_table.m) stays
% consistent instead of each guessing its own mapping -- which is exactly how
% this broke the first time: a capitalize-the-first-letter helper that worked
% by coincidence while the live name and the frozen name were the same word.
%
% Author: Charlotte Bichara

function label = csp_legacy_condition_label(condition)
    arguments
        condition (1,:) char
    end

    if strcmpi(condition, 'runway')
        label = 'Catwalk';
    else
        label = [upper(condition(1)), condition(2:end)];
    end
end
