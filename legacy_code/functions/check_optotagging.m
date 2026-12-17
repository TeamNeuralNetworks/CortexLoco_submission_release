function [tableOpto] = check_optotagging(path_sorted,recording)

spk = loadKSdir(path_sorted);
clusters = spk.cids(spk.cgs ==2);
fr = [];
window = [1; floor(max(spk.st))];
L=0.1;
edges = window(1):L:window(2);
for i = 1:length(clusters)
    fr(i,:) = histcounts(spk.st(spk.clu == clusters(i)),edges);
end

time=[1:size(fr,2)]./10;

load(fullfile(path_sorted,'EventOpto.mat'))
fs=20000;
% Window of analysis
def_win = [-.05 .1];

count=0;
evt_onsets=[];
for i = 1:2:length(stim_opto)
    count=count+1;
    evt_onsets(count) =  stim_opto(i)/fs;
end
evt_onsets = evt_onsets(1:end);

if recording == 2 | recording == 9 | recording == 14  | recording == 18 %reload correct format
    load(fullfile(path_sorted,'EventOpto.mat'));
    evt_onsets = stim_opto;
end

baSm=[];psth=[];rsFRi=[];rsFR=[];rsFRi=[];
latt=[];latency=[];lat_std=[];
depth = [];reliability=[];
for i = 1:length(clusters)
    % select the spikes belonging to the unit i
    st = spk.st(spk.clu==clusters(i));
    
    %compute psth (get only binned array output and bins - bin size 0.1 ms)
    [~, bins, ~, ~, ~, ba] = psthAndBA(st, evt_onsets, def_win, 0.0001);
    
    %smooth binned array with gaussian filter (window 5ms) and construct
    %psth
    smoothw = 5;
    gw = gausswin(round(smoothw*6),3);
    smWin = gw./sum(gw);
    baSm{i} = conv2(smWin, 1, ba', 'same')' ./ 0.001;
    psth(i,:) = mean(baSm{i});
    
    %find latency (ignore everything before 2ms past the stim to avoid artifacts)
    idx = find(bins>0.002);
    % Restrain window for response to between 2-10ms
    idx2 = find(bins>0.002 & bins<=0.01);
    
    for j = 1:size(ba,1) %first on all trials
        ll = find(ba(j,idx2)==1);

        if ~isempty(ll) %&& numel(ll2)>numel(ll3)
            latt(j) = bins(idx(ll(1)));
        else
            latt(j) = NaN;
        end
    end
    lati{i} = latt; %(1:100);    
    latency(i) = nanmean(lati{i});
    lat_std(i) = nanstd(lati{i});
    
    

    ff=[];
    %find response FR / baseline FR (ignore everything 2ms before and past the stim to avoid artifacts)
    for j = 1:size(baSm{i},1) %first on all trials
        ff(j) = max(baSm{i}(j, bins>0.002)) / mean(baSm{i}(j, bins<-0.002));
    end
    rsFRi{i} = ff;
    rsFR(i) = max(psth(i, bins>0.002)) / mean(psth(i, bins<-0.002)); %then on the averaged psth
    
    %check reliability
    yesresp = numel(find(~isnan(lati{i})));
    reliability(i) = yesresp/length(lati{i});
end


%construct output table
tableOpto = table;
tableOpto.clusters = clusters';
for i = 1:length(clusters)
    tableOpto.all_responses{i} = baSm{i};
    tableOpto.psth(i,:) = psth(i,:);
end
for i = 1:length(clusters)
    tableOpto.latencies{i} = lati{i};
end

tableOpto.std = lat_std';

tableOpto.average_latency = latency';

for i = 1:length(clusters)
    tableOpto.FRs{i} = rsFRi{i};
end
tableOpto.average_FR = rsFR';
tableOpto.reliability = reliability';

mean_A=[];mean_B=[];std_B=[];
% Find responsive neurons (+ 2SD)
for i = 1:length(tableOpto.clusters);
    mean_B(i) = mean(tableOpto.psth(i,1:150));
    std_B(i) = std(tableOpto.psth(i,1:150));
    mean_A(i) = mean(tableOpto.psth(i,500:650)); 
end

resp = mean_A > (mean_B + 2*std_B);
tableOpto.Responsive = resp';

% Find inhibited units (- 1SD)
inhib = (mean_A < (mean_B - std_B));
inhib = inhib' & tableOpto.Responsive==0;
tableOpto.inhibition = inhib;

% Find Optotagged units based on latency, responsivness & reliability
optotagged = tableOpto.average_latency<0.007 & tableOpto.Responsive==1 & tableOpto.reliability > 0.2 & tableOpto.std < 0.003;
tableOpto.optotagged = optotagged;
optotagged_indirect = tableOpto.Responsive==1 & optotagged == 0;
tableOpto.optotagged_indirect = optotagged_indirect;

% Find Latency of inhibition
Delay_inh=[];
idx_inh = find(tableOpto.inhibition);
for j = 1:length(tableOpto.clusters)
    if ismember(tableOpto.clusters(j),tableOpto.clusters(idx_inh),'rows') == 1
        Sig_inhib = find(smooth(tableOpto.psth(j,500:650),20) < (mean(smooth(tableOpto.psth(j,10:160),20)) - std(smooth(tableOpto.psth(j,10:160),20))));
        Delay_inh(j) = Sig_inhib(1);
    else
        Delay_inh(j) = NaN;
    end
end