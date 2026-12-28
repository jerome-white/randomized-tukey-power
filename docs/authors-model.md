# The authors' simulation model

How the simulation behind Figures 1 and 2 of Otero, Parapar and Barreiro
(ECIR 2025) generates scores, written from their code at
[`IRLab-UDC/multiple-testing`](https://github.com/IRLab-UDC/multiple-testing)
commit `e6bcc5c0f95372876590707ba36fe2aa70c1472e`. Files read:
`ExperimentCompareTests.java`, `SystemModel.java`, `ProbabilityModel.java`,
`MAP.java`, `AbstractMetric.java`, `TRECParser.java`, `Qrels.java`,
`ParallelArrays.java` and `CustomLogitLogisticRegressor.java`.

Every statement is [verified: read] unless it carries another label. Nothing
was run. Status labels are defined in the README.

## Summary

Each simulation starts from one real TREC-8 run. For every topic, a
logistic curve of "is the document at rank `r` relevant?" is fitted to that
run. A simulated system is the same curve with its weights scaled by a
factor `1 + c`, where `c` is the system's shift; its ranking for a topic is
a fresh coin flip at every rank, with the curve's probability, and its
score is the average precision of the flips. The `m` systems have shifts
`c = i * es` for consecutive integers `i`, so they are equally spaced in
`c`. With `es = 0` all systems are draws from the same curves.

## 1. What comes from the data

From one run file and the qrels, for every topic `t` the run answered:

- the ranked list of documents, in the order of the lines in the file (up
  to 1,000 for TREC-8 ad hoc runs [unverified]);
- a relevance of 0 or 1 for each of them, from the qrels (an unjudged
  document counts as 0);
- the number of relevant documents for `t` in the qrels, used as the
  denominator of average precision.

Nothing else from the run is used: not its scores, and not its average
precision.

## 2. The curve fitted to each topic

For topic `t`, the model fits

    P(relevant at rank r) = logistic(a_t + b_t * r),   r = 1, 2, ..., n_t

by logistic regression of the 0/1 relevances on the rank, with an L2
penalty of 0.1 on the slope `b_t` and none on the intercept `a_t`, fitted
by BFGS from zero weights (the defaults of `CustomLogitLogisticRegressor`,
the authors' copy of Smile 2.0's logistic regression). The rank enters as
the raw integer, not rescaled. Usually `b_t < 0`, since relevant documents
are more frequent near the top [reasoned].

If the run retrieved no relevant document for `t`, the fit fails and the
topic is kept with all probabilities at the observed relevances (all
zeros). Every simulated system then scores 0 on that topic. [verified:
read, the authors' comments in `ProbabilityModel.java`; the exception is
raised inside Smile, which was not read.]

## 3. How systems differ

A system with shift `c` uses the curve with each weight changed by the
factor `f = 1 + c`:

- a positive weight is multiplied by `f`;
- a negative weight is divided by `f`.

For `c > 0` this raises the logit at every rank, so every rank becomes
more likely to be relevant; for `c < 0` it lowers it [reasoned: each term
`w * r` with `r > 0` moves the same way]. The change is a multiplication of
logistic weights. It is not an addition to average precision, and the gap
in average precision that a given `c` produces differs between topics and
between runs [reasoned].

In a setting with `m` systems the shifts are `c = i * es` for

| `m` | `i`              |
|-----|------------------|
| 3   | -1, 0, 1         |
| 5   | -2, ..., 2       |
| 10  | -4, ..., 5       |

so system 0 is the fitted run itself, and adjacent systems differ by `es`
in `c`. The steps `-c` and `+c` are not mirror images (`1 - c` against
`1 + c`). At 10 systems, `i = -4` makes `f = 1 - 4 * es`, which reaches 0
at `es = 0.25`; the loop runs to 0.255, but the plots stop at 0.15.

The effect step `es` runs from 0 to 0.255 by 0.005. `es = 0` is the
setting of Figure 1, and `es > 0` gives Figure 2.

## 4. What is random

Within one simulation, for each system and each topic, the relevance at
every rank is an independent draw with the curve's probability. The systems
are independent of each other given the curves: two systems share their
topic's curve, and nothing else.

Nothing is seeded: `java.util.Random` without a seed for the draws. Our
fork of their code, randomized-tukey-power-reference, can seed each
simulation (issue #54); without a seed it draws as theirs does.

## 5. Which topics

Every topic gets the same shift (all topics are "improved"). The topics are
not sampled: a setting with `n` topics uses the first `n` topics in the
iteration order of a fastutil 8.3.0 `Int2ObjectOpenHashMap` keyed by topic
number. So one run uses the same 10, 30 or 50 topics in every simulation,
and at 50 topics, the number of TREC-8 ad hoc topics, all of them.
[verified: read; which topics the hash order picks is not checked.]

## 6. The score

Average precision of the simulated ranking:

    AP = min(1, (sum of precision at each relevant rank) / R_t)

where `R_t` is the number of relevant documents for `t` in the qrels. The
simulated ranking can hold more relevant documents than `R_t`, which is
why the cap is there. The score matrix has one row per topic, sorted by
topic number (descending), and one column per system.

## 7. What is counted

Each simulation applies every test at alpha 0.05 to the score matrix.

- For `es = 0` it records 1 if any pair is rejected (a family-wise error).
- For `es > 0` it records 1 if every pair is rejected (complete power).

The rate for one run is the mean over its simulations, and the plotted
value is the mean over the run files [verified: read,
`plot-simulation-power.py` and `plot-simulation-fwer.py`].

## 8. What this means for this project

These are consequences of the reading above, not tested [reasoned].

- **The effect step is not an effect size in average precision.** The same
  `es` gives different gaps on different topics and runs, so the systems
  differ by a topic-dependent amount. Comparing `es` across settings, or
  against effect sizes in other studies, needs the gap in average
  precision measured, not `es`.
- **Equal spacing is in `c`, not in average precision.** The layout behind
  section 4, item 6 of the README (adjacent systems one step apart, the
  extremes many steps apart) holds in `c`; in average precision the steps
  are uneven. The hypothesis still applies, with the steps measured in
  average precision.
- **Systems are independent given the topic.** Real systems run on the
  same documents and may succeed and fail together on a topic beyond what
  its difficulty predicts [unverified: general knowledge of IR runs]. Such
  correlation shrinks the variance of paired differences and helps every
  paired test, so its absence lowers the power of all of them; whether
  some lose more than others is open.
- **The topics are fixed within a run.** The variation across simulations
  is only the relevance draws, so each run's rates are conditional on its
  topics. The averaging over runs is the only source of variation in the
  curves.
- **What our generator needs to include this setup as one scenario:** a
  per-topic distribution of scores, a per-system change that moves every
  topic the same way by a topic-dependent amount, a spacing rule for the
  systems, and independent noise per cell. Reproducing their curves
  exactly is not needed for that; their code is the reference for the
  replication itself.
