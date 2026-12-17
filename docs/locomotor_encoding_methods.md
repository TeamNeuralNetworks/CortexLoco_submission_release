# Locomotor encoding: what the analyses compute, and what they can conclude

## 1. The data

Recorded simultaneously:

- **Neural activity** — spike times of N neurons, typically ~20 per animal.
- **Locomotor events** — four channels of step onsets sampled at 100 Hz: R swing, R stance, L swing, L stance.

Dataset: 7 animals, 2 conditions (runway and ladder), 13 recordings. The four channels are impulse trains: one sample marks each onset. Where a continuous signal is needed they are convolved with a causal kernel (10 ms rise, 50 ms decay); the same kernel is applied to spike trains, so both sides are filtered identically.

## 2. The central problem

During locomotion the four events occur in a near-fixed order:

```
R swing → R stance → L swing → L stance → R swing → ...
```

A neuron that fires 30 ms after every R swing is therefore **mechanically** correlated with all four channels, each at a different lag:

| Event | Lag between spike and event |
|---|---|
| R swing | +30 ms |
| R stance | −60 ms |
| L swing | −120 ms |
| L stance | −180 ms |

Reading correlations alone, that neuron encodes four events. It encodes one.

There is a second, less obvious version of the same trap. A neuron locked to a fixed **phase** of the step cycle has no fixed latency at all — its delay stretches and shrinks with cycle duration — yet on average it looks exactly like a fixed-latency neuron. No lag-based analysis can separate the two.

> **The question:** how do we distinguish a neuron that encodes a specific event from one that merely follows the locomotor rhythm?

## 3. The pipeline, and the order to read it in

| Step | Function | Question |
|---|---|---|
| Population encoding | `csp_run_pls` | Do the neurons predict the behaviour at all, and do delays matter? |
| Per-neuron lag scan | `csp_pls_lag_scan` | Which channel does each neuron correlate with, at what delay? |
| **Phase or time?** | `csp_demo_synthetic_encoding` (synthetic gate); `csp_run_phase_dtw` (real data, phase locking) | Is the response at a fixed latency or a fixed phase? |
| **Which event?** | `csp_run_event_kernel` | How much can only one channel explain, and how much is unattributable? |

The last two are the ones that answer §2, and **the order matters**. The kernel model assumes a fixed latency; for a phase-locked neuron that assumption is wrong, so decide the category first and read a channel attribution only for neurons the phase/time test calls time-locked.

## 4. The per-neuron lag scan, and why it is not the answer

For each neuron, held-out explained variance is computed for every {channel × lag} pair — 4 channels × 41 lags, univariate models, cross-validated with folds grouped by source trial so no trial contributes to both training and test. The best cell is reported as the preferred channel and lag.

`csp_demo_synthetic_encoding` simulates neurons whose answers are known and runs this scan on them unmodified:

![The trap](images/synthetic_trap.png)

*Top: two simulated neurons, one firing at a fixed 200 ms after R swing, the other at a fixed phase of the cycle which equals 200 ms at the median cycle duration. They were built by different rules and are nearly the same picture. Bottom: what the lag scan says. Both get a confident preferred channel — and for the phase-locked one, no channel is the correct answer. Every driven neuron also produces respectable peaks on all four channels at shifted lags.*

Two conclusions to carry forward. The winner is often right, but the other three peaks are not independent evidence and are equally significant against a shuffled null. And a confident answer is returned for neurons that have no correct answer at all.

## 5. Phase or time? The gate that comes first

Cycle duration varies. A response at a **fixed latency** from an event peaks at the same delay whether the cycle was short or long. A response at a **fixed phase** peaks later in long cycles, in proportion to how much longer they are. Sorting cycles into short and long and comparing the two peak latencies separates the hypotheses.

The **stretch index** expresses the observed displacement as a fraction of the displacement a purely phase-locked response would have shown:

```
0 → fixed latency (time-locked)      1 → fixed phase (phase-locked)
```

![Phase or time](images/synthetic_gate.png)

*Left and centre: the two tied neurons from §4, each aligned to the reference the test chose for it, averaged separately over short and long cycles. The fixed-latency neuron's peaks coincide; the phase-locked one's moves later by almost exactly the amount the cycle lengthened. Right: the index for every simulated neuron.*

**Every channel must be tried as the reference, and the most fixed-latency one wins.** This is not a refinement — getting it wrong inverts the answer. A neuron firing 40 ms after L swing has, measured from R swing, a latency of about half a cycle, which stretches with duration exactly as a phase-locked response would. Against one reference it is indistinguishable from phase locking; against its own it is obviously time-locked.

The reference that wins is itself a channel attribution, reached independently of the model in §6.

**Known failure mode.** When the reference event and the response straddle a cycle boundary, only the part of the latency before the boundary stretches with the sorted duration — the next cycle's length is drawn independently. The index is diluted toward zero and a phase-locked neuron can read as time-locked. In the simulation this costs one of five driven neurons. Treat a gate call whose reference sits late in the cycle as the weakest kind.

## 6. Which event? The event-kernel model

Instead of asking a neuron to predict a behaviour channel, all four channels predict the **neuron**, each with its own finite-impulse-response kernel:

```
rate_n(t) = c_trial + Σ_b Σ_τ k_nb(τ) · event_b(t − τ)
```

The channels compete inside one fit, so the fixed gait order is accounted for among the predictors, where the collinearity actually lives. Four numbers come out per neuron:

| Quantity | Meaning |
|---|---|
| `ev_full` | held-out R² with all four channels — is this neuron coupled to the cycle at all? |
| `ev_single` | R² of one channel alone — the gross association, inflated by the shared rhythm exactly as a raw lag-scan EV is |
| `unique_ev` | `ev_full` minus the model without that channel — what only that channel explains |
| `shared_ev` | `ev_full` − Σ `unique_ev` — what the four explain jointly and none owns |

### How a single event actually gets singled out

The table names the four numbers; this is what computing `unique_ev` does, worked through for one hypothetical neuron so the mechanism is concrete rather than algebraic.

Say a neuron fires reliably ~30 ms after every R swing. Because the four events follow one another in a fixed order, this neuron is *also* correlated with the other three, each at its own characteristic lag — the trap from §2. Fit each channel alone and every one of them looks like a plausible answer:

| channel alone | `ev_single` |
|---|---|
| R swing | 0.30 |
| R stance | 0.22 |
| L swing | 0.15 |
| L stance | 0.10 |

This is as far as a per-channel correlation, or the lag scan in §4, can go — four respectable numbers with no way to tell winner from bystander.

Now fit all four channels together (`ev_full = 0.35`) and refit four more times, each with **one channel removed**:

| channel removed | `ev_drop` | `unique_ev = ev_full − ev_drop` |
|---|---|---|
| R swing | 0.12 | **0.23** |
| R stance | 0.33 | 0.02 |
| L swing | 0.34 | 0.01 |
| L stance | 0.34 | 0.01 |

Removing R swing costs the model most of its explanatory power — the other three, even with the fixed gait order available to them, cannot stand in for it. Removing any of the *other* three barely moves `ev_full`: whatever they seemed to explain alone, R swing already explained just as well once it is in the model. `preferred = argmax(unique_ev)` therefore names R swing, and unlike the `ev_single` ranking above, this ranking has already survived the question "could a different channel have produced this number, given the other three are also in the model?" — which is exactly the question a raw correlation never asks.

The leftover, `shared_ev = ev_full − Σ unique_ev = 0.35 − 0.27 = 0.07`, is what the four channels only produce jointly: real explanatory power, correctly excluded from every channel's tally because no single one of them survives removal. That 0.07 is the grey segment in the figure below. For a neuron on a more regular gait than this example, `shared_ev` can dominate `unique_ev` entirely instead of sitting at a fifth of `ev_full` — see next paragraph.

![Variance partition](images/kernel_partition_m0023_runway.png)

*One bar per neuron, m0023_s01_runway. Coloured segments are what each channel uniquely explains; grey is what stays unattributable. Right panel: each channel alone (open marker) against what survives once the other three are in the model (filled when it clears the surrogate null). The gap between them is how much of the apparent association the rest of the gait cycle already accounted for.*

**A grey-dominated bar is a result, not a failed fit.** It says that at this gait regularity the neuron cannot be attributed to one event. That is exactly the statement the lag scan cannot make.

### The kernels

![Kernels, runway](images/kernel_shapes_m0023_runway.png)

*The four kernels per neuron, fitted jointly. Thick lines mark channels whose unique variance clears the max-statistic FWER null. Negative τ means the neuron fires before the event.*

Because the kernels were estimated in competition, a flat one is informative: it says that channel adds nothing once the rest of the cycle is known, which a per-channel correlation can never say.

The same analysis on the ladder recording, where the gait is more irregular and the channels genuinely decouple:

![Kernels, ladder](images/kernel_shapes_m0023_ladder.png)

*Single dominant R swing kernels peaking near −100 ms, the other three flat, and shared fractions as low as 1%. Irregular locomotion is what makes attribution possible; the metronomic runway is what makes it hard.*

### The decomposition in time

![Kernel traces](images/kernel_traces_m0023_runway.png)

*Each translucent band is one channel's fitted contribution to the firing rate, `Σ_τ k_b(τ)·event_b(t−τ)`. The top of the stack is the model's account of the rate; the black line is the rate itself. Where one colour carries the whole bump, the activity is attributable to one event; where all four rise together, the decomposition is saying the events are too interlocked to tell apart.*

## 7. Three properties of the kernel model to keep in mind

**Trial is partialled out.** A neuron's mean rate drifts between source trials for reasons unrelated to gait, and a held-out trial's level cannot be known from the training trials. Each trial therefore carries its own intercept (both sides lose their per-trial mean). Every R² here is a fraction of *within-trial* variance, and is **not** comparable with a lag-scan EV, which runs in the opposite direction and predicts behaviour from neurons.

**The kernel window must not exceed one step cycle.** A channel's events recur every cycle, so `k(τ)` and `k(τ + cycle)` align to the same onsets and cannot be told apart. Fit a wider window and the kernels ring at the cycle period with a latency that is one arbitrary member of an alias family. `csp_event_kernel_design` measures the real period and warns; `csp_run_event_kernel` then acts on it, capping the span strictly below that period via `csp_event_kernel_span` before anything is positioned or fitted. `params.kernel_range_ms` is therefore a *request*, and `results.kernel_span_ms` records the span actually used, which differs between recordings. The cap only ever narrows: a long cycle is not allowed to widen the window, because span would then track cycle duration, which differs systematically between the two tasks, and every between-task comparison of channel attribution would confound window width with task.

Aliasing proper confuses a channel with *itself*, never with another channel. But do **not** read that as "the partition is unaffected by the window". A window that fails to *contain* a channel's response is a different problem from aliasing, and it does move variance between channels: responses sit well before the events, so a window centred on the event truncates the channel that should explain the neuron, and the fit hands that firing to whichever other channel has an event at a lag the window does cover. Containment is why the window is positioned per neuron, not merely kept narrow.

**The partition is conditional on the kernel half-width**, which is the assumed maximum response latency. A window a full cycle wide lets any single channel reproduce the whole cycle and squeezes unique variance toward zero — the conservative reading. The default request is narrower than that, and is capped further on any recording whose own cycle is shorter than the request. `csp_demo_event_kernel` refits across half-widths and tabulates what moves; an assignment stable across that range is the one to report.

## 8. What the two methods share, and why that matters

Both the phase/time gate and the kernel model's ability to separate channels are powered by **the same resource: cycle-duration variability**. When durations barely vary, the gate cannot discriminate *and* the partition collapses to shared, simultaneously.

`csp_demo_synthetic_encoding` runs a rigid control — identical cycles, no jitter, no orphan steps — to show it:

![The verdict](images/synthetic_verdict.png)

*Two analyses across, two gaits down. Cells are row-normalised within analysis; the outline marks the channel that was simulated, and rows with no correct answer carry none. Top: the variable gait. Bottom: the rigid control, where the lag scan is indistinguishable from noise yet still names a winner in every row, while the kernel model's shared fraction goes to 100% and the gate declines to decide.*

Two consequences:

1. Agreement between the gate and the partition on real data is **not** independent confirmation. Report the cycle-duration spread beside both; it is the quantity that says whether either had a chance.
2. A method that cannot fail visibly on data containing no signal cannot be trusted to have succeeded on data that does. The rigid control is the check worth running whenever the pipeline changes.

## 9. Cross-validation and significance

**Trial-grouped cross-validation.** Time series are autocorrelated; splitting timepoints at random would put adjacent, nearly identical samples in both train and test. Every segment from one source trial is assigned wholly to one fold, so a trial can never contribute to both.

**Segment-circular surrogates.** Each surrogate rotates all four event channels together inside every observed segment, preserving event intervals, their multichannel organisation and their autocorrelation, and destroying only their alignment to the neurons. No sample moves between source trials.

**Two families, corrected separately.** For the kernel model, one family is `ev_full` (one hypothesis per neuron) and the other is `unique_ev` (one per neuron × channel). Each gets its own max-statistic null across its own cells, giving family-wise error control while retaining the dependence present in the shared surrogates. Mixing them would compare a neuron's unique variance against a null built mostly from much larger full-model scores, and nothing would ever reach significance.

Default `n_shuffle = 200`; p-value resolution is 1/(n_shuffle+1). Set it to 0 explicitly for a fast descriptive run with no inferential output.

## 10. Known limits

1. **Absolute R² values are small.** Predicting a single neuron's rate from four event channels leaves most of the variance unexplained; that is expected, and the partition ratios carry the result, not the magnitudes.
2. **Fixed-latency assumption.** §5 exists to detect where it fails, but the gate has its own failure mode (§5) and cannot resolve a neuron whose latency is modulated cycle by cycle for some third reason.
3. **Gait regularity bounds everything.** Both methods lose power together as cycle-duration variability falls. Two of the thirteen recordings return nothing attributable.
4. **PLS on small populations.** With ~20 neurons the population model is weakly constrained; prefer the zero-lag → optimal-lag contrast to the all-lag model.

## 11. Main files

| File | Role |
|---|---|
| `csp_run_pls.m` | population models and the per-neuron lag scan |
| `csp_pls_design.m` | smoothed predictors, targets, lag grid |
| `csp_pls_lag_scan.m` | held-out EV per neuron × behaviour × lag |
| `csp_run_event_kernel.m` | the event-kernel model and its variance partition |
| `csp_event_kernel_fit.m` | the fit, the drop-one refits, the partition |
| `csp_demo_event_kernel.m` | the model on a real dataset, with sensitivity |
| `csp_demo_synthetic_encoding.m` | every method against known ground truth |
| `csp_load_dataset.m` | behaviour and aligned spikes |
