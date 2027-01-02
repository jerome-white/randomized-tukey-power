# Is the randomized Tukey HSD really low-powered?

This repository investigates the statistical power of the randomized Tukey
HSD, as implemented by
[RandomizedTukeyHSD.jl](https://github.com/jerome-white/RandomizedTukeyHSD.jl),
and of the alternatives to it. It is a living document: it states what we
are trying to find out, what we currently believe and how well we know it,
and what we will do next. It is written to guide contributors, human and
agent, and also to teach the background to its maintainer. If a section
here disagrees with a result, the section is wrong and gets edited.

How to contribute is in [CONTRIBUTING.md](CONTRIBUTING.md). The plan is a
set of goals, each an issue with sub-issues; see [The plan](#7-the-plan).

## How to read the status labels

Every claim below carries a status, defined in `CONTRIBUTING.md`:

- **[verified]**: checked against a source that was read, or against code
  that was read, or against a recorded run.
- **[reasoned]**: follows from an argument, but nobody has checked it
  against data or a source.
- **[unverified]**: from memory, conversation or hearsay.

When in doubt, a claim takes the lower label. A claim moves up only with
evidence, cited where the claim is made.

## Contents

1. [The question](#1-the-question)
2. [Primer: power and error rates](#2-primer-power-and-error-rates)
3. [The test and its FWER control](#3-the-test-and-its-fwer-control)
4. [Why it may lose power](#4-why-it-may-lose-power)
5. [Reservations about the comparison](#5-reservations-about-the-comparison)
6. [Candidate remedies](#6-candidate-remedies)
7. [The plan](#7-the-plan)
8. [Experimental design](#8-experimental-design)
9. [Open questions](#9-open-questions)
10. [Decision log](#10-decision-log)
11. [Glossary](#11-glossary)
12. [References](#12-references)

## 1. The question

When evaluating responses to treatments over a collection of blocks it
is natural to ask how treatments differ, and whether those differences
are the result of real effects. In the case of information retrieval
(IR; the focus of this work) that means studying the differences
between scores of systems across a range of topics. Researchers often
want to know whether differences in scoring are statistically
significant.

With `k` systems there are `k(k-1)/2` system pairs. Testing every pair
at 5% makes at least one false alarm very likely. The probability of
that is the family-wise error rate (FWER). The randomized Tukey HSD
(RTHSD) is designed to keep it at or below a level alpha that you
choose, conventionally 5%, across all pairs at once. It does so by asking
how large a gap between the best and worst system chance alone could
produce (section 3). It is
thus a technique that has been suggested as a modern approach to IR
evaluation ([Carterette 2012](https://doi.org/10.1145/2094072.2094076)
and [Sakai 2018](https://doi.org/10.1007/978-981-13-1199-4_4)).

Otero, Parapar and Barreiro
([ECIR 2025](https://doi.org/10.1007/978-3-031-88711-6_27); we read
[arXiv v1](https://arxiv.org/abs/2501.03930)) compared RTHSD with other
statistical tests in two experiments. The first is a simulation built
from TREC-8 runs: 10, 30 or 50 topics, 3, 5 or 10 systems, and either
every hypothesis true or every hypothesis false. Its measure is complete
power, the probability of rejecting all of the false hypotheses. The
second uses Million Query 2009 data and measures average power, the
share of truly different pairs found, on random subsets of 10 to 100
topics. They report that while RTHSD does well with respect to FWER, it
is underpowered. This excerpt closes the second experiment:

> We also highlight that the randomised TukeyHSD, which yields
> remarkably good results in terms of expected FWER, performs poorly
> in terms of power.  For sample sizes larger than 50, is indeed the
> worst test. In light of these results, we recommend researchers to
> avoid employing this test, since it likely leave out interesting and
> significant results.

The simulation reaches the same conclusion: they describe RTHSD there
as having "very low power". They ultimately recommend researchers avoid
RTHSD in favour of the Wilcoxon signed-rank test with Benjamini-Hochberg
correction. [verified: arXiv v1 read in full, text and figures; the
published version was not compared.]

In light of this finding, we want to know three things:

1. **Does the low power hold more broadly?** The paper measured complete
   power with every hypothesis either true or false, and tested up to 100
   topics. Does the result hold under other definitions of power, with a
   mix of true and false hypotheses, with more topics, and against
   baselines that make the same kind of error guarantee (section 8)?
2. **If so, why?** Is it intrinsic to controlling the error rate this
   strictly, or does it come from choices in this particular procedure?
3. **Can it be fixed?** Is there a variant that keeps the guarantee and
   recovers power, and what does it cost?

## 2. Primer: power and error rates

### Two ways to be wrong

A test looks at data and says "different" or "no evidence of a
difference". Either answer can be wrong:

|                           | Truth: no difference | Truth: real difference |
|---------------------------|----------------------|------------------------|
| Test says "different"     | Type I error (alpha) | Correct (1 - beta)     |
| Test says "no difference" | Correct (1 - alpha)  | Type II error (beta)   |

Each cell is the probability of that outcome given the column's truth.

- **alpha** is the probability of a false alarm when there is no
  difference. We choose it in advance, usually 0.05.
- **beta** is the probability of missing a difference that is real.
- **Power** is `1 - beta`: the probability of detecting a real
  difference.

Each column sums to one. Alpha and beta trade off against each other.
Fix the test, the size of the true difference, the amount of noise and
the number of topics. Then a lower alpha makes the test stricter and
lowers its power. Power rises with:

- a larger true difference,
- more topics,
- less noise.

[verified: standard; any statistics text.]

### The ROC view

A lower alpha costs power, and how much depends on the test. A picture
makes that comparable between tests. Take one test and a fixed situation
(a given true difference and number of topics), then loosen and tighten
its threshold. Each setting gives two numbers: alpha, the false alarm
rate, on the x-axis, and power on the y-axis. Joining the points gives
the test's *receiver operating characteristic* (ROC) curve. Rejecting
nothing sits at the bottom left, rejecting everything at the top right,
and guessing at random traces the diagonal. A better test bows toward the
top left, with more power at the same alpha. [verified: standard.]

### Many tests at once

With 45 pairs, if each is tested at 0.05 and the pairs were independent,
the chance of at least one false alarm when nothing differs is
`1 - 0.95^45`, about 0.90. Pairs are not independent, so the real figure
differs, but the problem is real. [reasoned: arithmetic, with the
independence caveat.] There are two main ways to define "false alarm"
across many tests:

- **FWER, the family-wise error rate**: the probability of *at least one*
  false alarm in the whole family of tests. Controlling it at 0.05 means
  that in 95% of experiments with nothing to find, you find nothing.
  Tukey HSD, Bonferroni and Holm control it.
- **FDR, the false discovery rate**: the *expected fraction* of your
  discoveries that are false. Controlling it at 0.05 says that, on
  average, 5% of what you report is wrong, not that you will likely report
  nothing wrong. Benjamini-Hochberg controls it.

FDR is the weaker promise, so procedures that control it are allowed more
power. FDR is, in expectation, `1 - precision` of the list of discoveries,
so FDR against power resembles the precision-recall view. FWER is the
probability of "any error", a different kind of quantity from precision
and recall.
[reasoned for the FDR and precision statement; standard for the rest.]

Comparing a FWER method with an FDR method on power alone is therefore not
like for like: the FDR method is allowed to be bolder. This is one of the
reservations in section 5.

### Plotting error against power

The ROC idea extends to procedures for many tests: for each procedure,
vary its nominal level, measure the *achieved* FWER (or FDR) and the power
in simulation, and plot achieved error on the x-axis against power on the
y-axis. Each procedure gives a curve, and a better procedure sits above the
others. This lets us compare procedures at the same achieved error rate,
which is the like-for-like way to compare them. [reasoned: a design for
the experiments, not yet done.]

### Ways to count power across many pairs

Power takes several forms when some pairs differ and some do not:

- **Per-pair (average) power**: the fraction of truly different pairs
  that the procedure finds.
- **Any-pair power**: the probability of finding at least one of the
  truly different pairs.
- **Complete power**: the probability of finding *all* of them.

These can rank procedures differently, and complete power is very
demanding when some pairs differ only slightly. All three are reported
(section 8).

## 3. The test and its FWER control

### What the library computes

Scores form a matrix of topics (blocks) by systems (treatments). The
procedure [verified: read in `src/RandomizedTukeyHSD.jl` and
`src/solve.jl` of RandomizedTukeyHSD.jl]:

1. Compute the mean score of each system and, for each pair, the absolute
   difference of means.
2. Repeat many times (the trials): shuffle each topic's scores across the
   systems, so that each topic keeps its set of scores but their
   assignment to systems is random; compute the system means; record the
   **range** of the means, `maximum(means) - minimum(means)`.
3. A pair's p-value is the fraction of trials whose range reached the
   pair's observed absolute difference. There is no "+1" in the count, so
   a p-value can be zero; the library reports its Monte Carlo uncertainty
   instead of changing the convention.

Shuffling within a topic keeps the topic's difficulty, which is the same
for every system, so the topic effect cancels in the differences.
[reasoned.]

### Why this controls FWER

Suppose all systems are interchangeable (exchangeable within each topic).
Then the observed range of means `R` has the same distribution as the
range in a shuffled trial. Define the global p-value as the fraction of
trials with range at least `R`. A pair is rejected at level alpha only if
its p-value is at most alpha, and every pair's observed difference is at
most `R`, so every pair's p-value is at least the global p-value. So *any*
rejection implies that the global p-value is at most alpha, which happens
with probability at most alpha. Hence the chance of any false alarm is at
most alpha. [reasoned: the argument is the standard one for max-statistic
permutation tests; it has not been checked here by simulation.]

The shuffles produce the p-values once, and alpha is chosen when they are
read, conventionally 0.05, before looking at the results. The argument
holds for whichever alpha is chosen.

Two consequences:

- The p-values are **already adjusted for multiplicity**, so they are used
  as they are. [reasoned.]
- The shuffle takes the threshold from the largest difference among *all*
  systems. The next sections build on that fact.

### What the argument does not cover

The argument above assumes *every* system is interchangeable. It is called
**weak control**. **Strong control** is the requirement that the guarantee
holds when some systems really differ and others do not, which is the
usual situation. Classical Tukey HSD has strong control under its
normal-data assumptions. For the randomized version the shuffle also mixes
in the systems that truly differ, so the shuffled distribution is not the
distribution of the null systems alone, and whether the guarantee still
holds is not obvious. In the multiple-testing literature this is the
question of "subset pivotality". The published comparison did not test
mixtures of true and false nulls [verified: its two scenarios are all true
and all false]. Whether the guarantee holds under mixtures is an open
question. [unverified: a simulation with mixed nulls answers it for a
given setting.]

A related concern: the shuffle assumes systems are exchangeable *in
distribution*, not only in mean. Systems with different variances or
different score shapes (for example bounded metrics near 0 or 1) violate
that even when their means are equal, and the p-values then answer a
slightly different question. [reasoned.]

## 4. Why it may lose power

Each item is a hypothesis to test, not a finding.

1. **The guarantee is the strictest one.** Controlling the chance of any
   false alarm across all pairs costs power compared with controlling the
   fraction of false discoveries. Part of the gap in the published
   comparison may be just this price. It can explain the distance to
   Benjamini-Hochberg, but not the distance to Holm and Bonferroni, which
   pay the same price (section 5). The cost grows with the number of
   systems (45 pairs at 10 systems, 1,225 at 50). [reasoned.]
2. **The procedure is single-step.** A *step* is one round of decision.
   Single-step means a single threshold, taken from the range over all
   systems, is applied to every pair at once. One weak or noisy system
   widens the range of the shuffled means for everyone and so costs power
   on pairs that are clearly different. [reasoned.] Step-down procedures
   work in rounds: they test the most extreme difference first, and if it
   is rejected they test the remaining hypotheses against a threshold
   computed from a smaller set. At the same FWER they can be more
   powerful, never less. In the Newman-Keuls and REGW style, sorted
   systems are compared against the range of the group they span; in the
   Westfall-Young style, thresholds are recomputed from the hypotheses not
   yet rejected. Which form fits a permutation test on this design is a
   design question. [unverified: from memory.]
3. **The statistic is not studentized.** The library's statistic is the
   range of raw means. A *studentized* statistic divides each difference by
   an estimate of its standard error (a paired difference divided by its
   standard deviation over topics, scaled by the square root of the number
   of topics), so noisy pairs and quiet pairs are put on one scale. With
   unequal variances across systems, the raw range is dominated by the
   noisiest systems and loses sensitivity on the rest. [reasoned.]
4. **Complete power is harsh.** It counts a run as a success only if every
   truly different pair is found, so one hard pair decides the outcome, and
   it penalizes FWER methods the most. [reasoned.]
5. **The statistic uses means.** In the paper's Figure 2 the
   Wilcoxon-based tests beat the t-test-based ones at every correction, by
   a wide margin. If per-topic differences in scores such as average
   precision are skewed, means lose power relative to ranks, and a
   procedure built on the range of means inherits that. [reasoned: from
   the figure and general knowledge; the mechanism is untested.]
6. **The shuffled scores contain the spread between systems.** The test
   shuffles the scores within each topic across systems. Those scores
   include the true differences between systems, so the shuffled range
   is wider than the range of noise alone, and the more the systems
   differ, the wider it gets. The published simulation spaces its systems
   evenly, so with 5 or 10 systems the extremes are 4 or 9 steps apart
   while the pair that decides complete power is one step apart. That
   would explain why the test collapses at 5 and 10 systems in Figure 2,
   while ANOVA with Tukey, which divides by the variation left after the
   system effects are removed, stays powerful there. [reasoned: from the
   authors' code and the figure; untested.] If it holds, evenly spaced
   systems are close to the worst case for this test, and collections
   where systems cluster may behave differently.

Whether any of these is the main cause is unknown. The experiments are
built to separate them.

## 5. Reservations about the comparison

These are objections to be tested, not conclusions. They were checked
against the text and the figures of arXiv v1 of the paper [verified: read;
values taken from the figures are estimated by eye, not extracted]. None
of them has been shown to change the ranking.

1. **The statistic and the correction change together.** The recommended
   test is rank-based (Wilcoxon signed-rank); the randomized Tukey HSD and
   the t-test compare means. In Figure 2 the Wilcoxon-based tests sit well
   above the t-test-based ones at every correction, so part of the gap may
   come from using means and not from controlling the error rate. The
   like-for-like comparison for RTHSD is a paired t-test with a FWER
   correction, and in Figure 2 RTHSD is still below t-test plus
   Bonferroni (3 systems, 50 topics: about 0.5 against 0.7 at the largest
   effect). [reasoned: read by eye.]
2. **FWER against FDR.** The recommended winner controls FDR, a weaker
   promise (section 2). But the paper also evaluates Holm and Bonferroni,
   which control FWER [verified]. In the Million Query experiment RTHSD
   trails them only slightly (about 0.25 against 0.3 average power at 100
   topics, and it is ahead of them below about 50 topics), and the large
   gap is to Benjamini-Hochberg and the unadjusted tests. So the price of
   FWER control can explain that gap. It does not explain the simulation,
   where RTHSD is below Holm and Bonferroni too. [reasoned: read by eye.]
3. **The paper's explanation does not fit RTHSD.** They argue that tests
   that fall below the nominal error rate lose power, and note that the
   most powerful adjustments are those that came closest to it. RTHSD
   comes closest and has the least power. Meeting the nominal rate when
   all hypotheses are true says nothing about power when some are false.
   [reasoned.]
4. **Complete power** is the measure in the simulation: the probability of
   rejecting every false hypothesis. They chose it because "it is common
   to find several pairs actually different" in IR, and name minimal and
   average power as alternatives [verified]. It is demanding when some
   pairs differ only slightly, because one hard pair decides the outcome,
   and it penalizes FWER methods the most. [reasoned.]
5. **No mixed nulls.** Scenario 1 makes every hypothesis true and scenario
   2 makes every one false [verified]. When all are true, Benjamini-
   Hochberg's FDR and FWER coincide, so that experiment cannot show how
   the two guarantees differ. The mixed case is where they differ most.
   [reasoned.]
6. **The Million Query truth label.** A pair counted as truly different if
   its MAP differed by more than 0.05% over the 687 topics, which made
   590 of the 595 pairs "different"; the paper says the other five are
   not shown to be equal [verified]. This experiment measures power only,
   so a test that rejects more looks better. [reasoned.]
7. **Scale.** The simulation used 10, 30 or 50 topics and 3, 5 or 10
   systems, built from TREC-8 (129 runs, 50 topics), with 100,000
   permutations and 1,000 simulations per run. The Million Query
   experiment used 35 runs and random subsets of 10 to 100 of the 687
   topics, 2,000 times each [verified]. Nothing larger than 100 topics
   was tested. These sizes are normal for classic lab experiments and
   small for modern collections. The number of permutations is not a
   concern: the Monte Carlo error of a p-value near 0.05 at 100,000
   permutations is about 0.0007. [reasoned: arithmetic.]
8. **Equally spaced systems.** In the authors' code, system `i` of `m` has
   the weights of its relevance curve scaled by the factor `1 + i * es`,
   where `es` is the effect size, so the effect size on Figure 2's axis is
   the step between adjacent systems and the extremes are `m - 1` steps
   apart [verified: read in the code; not run]. The steps are equal in
   that scale, not in average precision, and the gap a step makes differs
   between topics ([the authors' model](docs/authors-model.md)). Complete
   power asks for every adjacent pair, the smallest difference in the
   design. Section 4, item 6, says why this layout may be hard for the
   randomized Tukey HSD in particular.

### A note on topics

All sound tests gain power with more topics, and the paper's claim is
about *ranking*: that the randomized Tukey HSD is the worst test
beyond 50 topics. In Figure 3 it falls below Holm and Bonferroni at
about 55 topics, and the gap to them does not close by 100. We cannot
tell what happens at hundreds of topics, because nothing larger was
tested. One of the experiments measures it directly. [verified for
what Figure 3 shows, by eye; unverified beyond 100 topics.]

## 6. Candidate remedies

Each is a candidate to implement and measure, with the cost it brings.

- **Step-down variant** (section 4, item 2): same guarantee, no less power.
  Cost: new procedure, and a check that it keeps strong control in this
  design.
- **Studentized statistic** (item 3): expected to help most when system
  variances differ. Cost: the null distribution of the studentized range
  must be generated by the same shuffle, which is more work per trial.
- **A different statistic** (section 4, item 5): run the same shuffle on
  within-topic ranks, or on another statistic that suits skewed score
  differences. Cost: the null distribution is generated the same way, but
  whether the guarantee survives is unchecked. [unverified: an idea.]
- **Restrict the family**: if only comparisons against a baseline matter,
  test only those. This is a choice about the question asked, and it
  reduces the multiplicity penalty at no cost in validity.
- **An FDR variant**: compute a *per-pair* permutation p-value from that
  pair's own difference (not the adjusted p-value of the range procedure)
  and apply Benjamini-Hochberg. Cost: it is close to Wilcoxon plus
  Benjamini-Hochberg with a mean-difference statistic, and arguably no
  longer a Tukey procedure. The library does not produce these p-values
  today, because it stores only counts of the range.
- **More topics**: a property of the data, not of the method.

Whatever else is found, a FWER-controlling method will not match an
FDR-controlling method in power at equal nominal level. [reasoned.] The
useful result is how much of the gap is the guarantee and how much is the
procedure.

## 7. The plan

The plan is a set of goals. A goal is a parent issue, labelled `goal`;
its sub-issues lead to it, and it closes when they are done. Each issue
is also labelled with the kinds of work it involves: `protocol` (the
questions, metrics and decision rules, fixed before experiments),
`data`, `methods`, `experiments`, `reporting`, `infrastructure` and
`upstream`. A goal's sub-issues are opened when it is taken up, and the
first fixes its plan before any run (section 8, principle 9).

The goals, in a suggested order:

1. **Replicate the published results** ([#38][38]). Partly replicated
   (section 8, "The verdict reached"). Its open sub-issue, #31, waits on
   the project's target.
2. **Compare the tests at equal achieved error** ([#39][39]).
3. **Measure power per pair and for any pair, not only complete power**
   ([#40][40]).
4. **Test error control when some systems are equal and others are not**
   ([#41][41]).
5. **Simulate systems with realistic gaps between them** ([#42][42]).
6. **Find a variant of the randomized Tukey HSD that recovers power**
   ([#43][43]).
7. **Give researchers guidance on which test to use** ([#44][44]).

Goals 2 and 3 ask whether the paper's way of measuring made the test
look worse than it is, and need little new code. Goals 4 and 5 need a
generator of our own. Goal 6 needs statistical work as well as code.
Goal 7 draws on the rest.

What the later goals share:

- **A generator** (goals 4 and 5): topic effect, system effect, bounded
  and skewed noise, unequal variances, null structures (global, mixed,
  exactly-equal groups), seeds shared across methods, and checks of the
  generator itself. The authors' equally spaced systems are one scenario,
  next to clustered and unevenly spaced systems, to test section 4,
  item 6. Their model is written down in
  [docs/authors-model.md](docs/authors-model.md), with what our generator
  needs in order to include it.
- **Methods behind one common interface** (goals 2 to 6): single-step
  randomized Tukey HSD (through the library), Wilcoxon with
  Benjamini-Hochberg, paired t-test with Holm, per-pair permutation with
  Benjamini-Hochberg, step-down maxT, studentized randomized Tukey HSD.
  The methods are crossed so that the statistic {mean, studentized mean,
  rank} and the correction {none, Bonferroni, Holm, Benjamini-Hochberg,
  max-range permutation, step-down} vary separately, because the paper
  changes both at once. Anything that earns its place is proposed back
  to RandomizedTukeyHSD.jl (`upstream`).

[38]: https://github.com/jerome-white/randomized-tukey-power/issues/38
[39]: https://github.com/jerome-white/randomized-tukey-power/issues/39
[40]: https://github.com/jerome-white/randomized-tukey-power/issues/40
[41]: https://github.com/jerome-white/randomized-tukey-power/issues/41
[42]: https://github.com/jerome-white/randomized-tukey-power/issues/42
[43]: https://github.com/jerome-white/randomized-tukey-power/issues/43
[44]: https://github.com/jerome-white/randomized-tukey-power/issues/44

Replication comes first. If the published numbers cannot be reproduced,
nothing downstream can be trusted. Their experiments are unseeded
(`new Random()` and `ThreadLocalRandom`), so the replication matches their
curves statistically; it cannot match them draw for draw. Their code
sets 1,000 simulated datasets and 100,000 permutations per dataset, so a
reduced version was run, by the maintainer. Before the reorganization of
issue #37 the plan was grouped by kind of work, in seven families (#9 to
#15), now closed; the kinds of work are the labels above.

## 8. Experimental design

Principles that keep a comparison like for like, which every experiment is
held to:

1. **Known truth.** Data are generated from a model in which we know which
   systems are equal and which differ.
2. **Mixed nulls.** Include scenarios where only some systems differ, and
   groups of exactly equal systems.
3. **Realistic scores.** Include bounded, skewed scores and unequal
   variances across systems, not only normal noise.
4. **Common random numbers.** Every method sees the same simulated data for
   the same seed.
5. **Error first, then power.** Measure achieved FWER and FDR for every
   method before comparing power. Compare power at equal achieved error and
   also against each method's own claimed guarantee.
6. **Several power measures**: per-pair, any-pair and complete.
7. **Vary the design**: topics from 10 to several hundred, systems from 3
   to 10 and beyond, small and large effects.
8. **Enough replications** that the Monte Carlo error of each estimate is
   small and reported.
9. **The plan is fixed before the results are seen.** Changes after the
   fact are recorded with their reason.

Practical notes:

- A "truly different" pair needs a definition. With continuous system
  effects every nonzero difference is real but possibly undetectable.
  Prefer exactly-equal systems for nulls and clearly separated systems for
  alternatives, and treat the in-between as its own scenario.
- Each simulated dataset costs thousands of shuffles per method, so large
  grids are delivered as scripts for the maintainer to run (see "Long runs
  belong to the maintainer" in `CONTRIBUTING.md`).
- The library gives per-pair p-values from the single-step procedure, so
  that method needs no change to the library. Step-down, studentized and
  per-pair variants are prototyped here first, and move upstream only if
  they earn it.

### What counts as a replication

The replication runs the authors' code again at a reduced scale (issue
#18) and compares the result with the paper (issue #20). This subsection
fixes the comparison before anything is run. The paper's figures can only
be read by eye, so the criterion is a list of claims, each with a rule
that decides it, and not a match of curves.

What the paper's figures average over [verified: arXiv v1, section 4]. Each
bar of Figure 1 is the mean of 129,000 simulations, 1,000 for each of the
129 TREC-8 runs. Figure 2 also uses 1,000 simulations per run. The text
does not say that its curves are averaged over the runs, but the code does
it: the experiment loops over every run file in the directory it is given,
and the plotting script averages the per-run rates over all files found
[verified: read, `ExperimentCompareTests.java` and
`plot-simulation-power.py` at `e6bcc5c`]. Both use average precision,
alpha 0.05, 3, 5 or 10 systems, and 10, 30 or 50 topics.

What the reduced run keeps and what it reduces. It keeps the scenarios,
the statistics, alpha, the metric, the 100,000 permutations (the
permutation count is part of the method), all 129 runs and all 51 effect
steps. It reduces only the simulations per run, `S`, from 1,000. The
metric is average precision, the one both figures use; the authors' code
also runs NDCG, which the figures do not show, so it is not run. The
per-run output files are kept, but with a small `S` a run's rate is
mostly simulation noise, so only the average over the 129 runs is
reported.

The Monte Carlo error of a rate `p` estimated from `N = R * S` simulations
is `sqrt(p * (1 - p) / N)`. The rule for the reduced grid is `N >= 2,000`
in every cell, which gives an error of at most about 0.005 near 0.05 and
0.011 near 0.5.

The values, fixed on 2026-12-26 before any run that produces results:

- `R = 129`: all the runs, the rule fixed on issue #18, so the average is
  over the same runs as the paper's.
- `S = 16`: the smallest that meets the rule, `N = 129 * 16 = 2,064`.
- Effect steps: all 51 of the authors' loop, 0 to 0.25 by 0.005 (an
  `es.bound` of 0.255, their own value).
- Average precision; 3, 5 and 10 systems; 10, 30 and 50 topics: 9 cell
  sizes, 459 cells in all.

These change the plan above, which reduced `R` and the effect steps and
reported the spread across runs. A subset of runs adds an error from the
choice of runs that `N` does not count, and with all 129 runs `S` must be
small to keep the cost down, which makes each run's rate too noisy to
report. The full set of effect steps was judged affordable on the
maintainer's machine with the runner's parallel containers. Only one
cell was timed first, the largest cell size at step 0; its output is
committed once the open question on naming runs (section 9) is settled.

The claims, each judged in every cell that is run:

1. **Figure 1, calibration.** The FWER of the randomized Tukey HSD is 0.05
   within three Monte Carlo errors. The paper says it is the only adjusted
   procedure that matches the expected error rate [verified: read].
2. **Figure 1, the others.** At 10 topics, Bonferroni and Holm on the
   t-test have a FWER below 0.05 by more than three Monte Carlo errors, and
   ANOVA with Tukey is above 0.05 by more than three at 50 topics with the
   smallest number of systems the paper ran, 3 [verified: the text says
   "very high" error "when the number of systems is small"; the size is by
   eye].
3. **Figure 2, ordering.** The complete power of the randomized Tukey HSD
   is below that of Wilcoxon with Benjamini-Hochberg, and below that of
   t-test with Bonferroni, in each cell where either exceeds 0.1. The gap
   to t-test with Bonferroni at 3 systems and 50 topics, at the largest
   effect step, is at least 0.1; the paper's figure shows about 0.2, read
   by eye, and the rule leaves room for the reading error.
4. **Figure 2, many systems.** At 5 and 10 systems the complete power of
   the randomized Tukey HSD stays below 0.1 at every effect step run. The
   text says the test "has virtually no power" with 10 and 45 hypotheses.
5. **Figure 2, topics.** Complete power of the randomized Tukey HSD at the
   largest effect step is higher at 50 topics than at 10, at 3 systems. At
   5 and 10 systems claim 4 puts both values near zero, where their order
   is decided by chance.

#### The effect steps judged

Figure 2 shows steps up to 0.15 only [verified: its axes read 0.05,
0.10, 0.15; `plot-simulation-power.py` at `e6bcc5c` plots steps 0.005
to 0.15], although their simulation, and the reduced run, go to
0.25. The claims are about what the paper shows, so claims 3 to 5, on
Figure 2, are judged on steps 0.005 to 0.15, and "the largest effect
step" is 0.15; claims 1 and 2, on Figure 1, are at step 0. The steps
from 0.155 to 0.25 are averaged and published like the others but do
not decide the verdict; whether the trends hold there is a separate
question (issue #29). Recorded on 2026-12-28, before any average was
computed; corrected the same day, before any claim was judged, from
"claims 2 to 5" and "claim 1 is at step 0", which put claim 2, an
error rate, on steps where the rates are power.

#### How each claim is decided

The margin is three Monte Carlo errors because each claim is judged in
several cells. A rate that is exactly right falls outside two errors with
probability 0.046, and in at least one of the 9 cells of Figure 1 with
probability `1 - (1 - 0.046)^9 = 0.34`; outside three errors, 0.0027 and
0.024 [reasoned: normal approximation to the binomial].

The wording above leaves some choices open; they are fixed here,
before any claim is judged. A "cell" is a number of systems, a number
of topics and an effect step. With `N` the simulations behind a rate,
the error of a rate `p` is `sqrt(p (1 - p) / N)`.

- A rate is compared with a fixed value `v` (0.05, 0.1) using the error
  at `v`, since the margin's probabilities above are those of a rate
  whose true value is `v`.
- Two rates are compared using the error of their difference,
  `sqrt(e1^2 + e2^2)`, with each error at its own rate. This treats them
  as independent; they come from the same simulations and are likely
  positively correlated, so the error is overstated and the comparison
  leans toward the paper [reasoned].
- A claim stated "by more than three Monte Carlo errors" (claim 2) holds
  only if the data show it by that margin. Any other claim holds unless
  the data contradict it by more than three errors:
  - claim 1 fails if the rate is more than three errors from 0.05
  - claim 3 fails in a cell where either power exceeds 0.1 and the
    randomized Tukey HSD's is above the other's by more than three
    errors, and its gap fails if the gap is below 0.1 by more than
    three errors
  - claim 4 fails if the power is above 0.1 by more than three errors
  - claim 5 fails if the power at 10 topics is above that at 50 by
    more than three errors.
- Claim 3 is "reversed" in a cell where it fails and both powers exceed
  0.1.

#### The verdict

The verdict is one of three, written in the decision log with the cells it
covers:

- **Replicated**: every claim holds in every cell run.
- **Partly replicated**: claim 1 holds and at least one of the others fails
  in some cell, or only some of the cells were run. The failing claims and
  cells are listed.
- **Not replicated**: claim 1 fails (the error rate differs from the
  paper's), or claim 3 is reversed in a cell where both powers exceed 0.1.

A partly replicated or not replicated verdict is a result about the
published code or about this setup, and each leads to its own issue.

#### The verdict reached

**Partly replicated** (issue #20, 2026-12-28). All 9 cell sizes were run,
with steps 0 to 0.15 judged. 339 of the 340 checks hold
[verified: `results/replication/checks.csv`]:

- Claim 1 holds in all 9 cells: the randomized Tukey HSD's FWER is
  within 0.0093 of 0.05, inside the margin of 0.0144. Its bars in
  Figure 1 vary where the paper's sit at 0.05: at N = 2,064 the Monte
  Carlo error near 0.05 is about 0.0048, against about 0.0006 for the
  paper's 129,000 simulations, and the nine bars lie within two errors
  of 0.05, four above and five below. That is the spread expected if the
  rate is 0.05 in every cell [reasoned; checked after the verdict, not
  part of it].
- Claim 2 holds for Bonferroni and Holm on the t-test at 10 topics, and
  fails for ANOVA with Tukey at 3 systems and 50 topics: its FWER is
  0.0373, below 0.05, where the claim has it above. It is below 0.05 in
  all 9 cell sizes (`results/replication/averages.csv`, step 0). Why is
  issue #31.
- Claims 3, 4 and 5 hold in every cell judged.

The averages were made by `scripts/replication/average.jl` at `03a2e1b`
from the reduced run `20261226-152647` (private submodule at
`5fa1b79`), and the checks by `scripts/replication/judge.jl` at
`7c74ed2`, with the commands in `scripts/replication/README.md`
(`--margin 3 --max-step 0.15 --power 0.1 --gap 0.1`).

#### Past the plotted steps

Issue #29 asked, before any average was computed, whether the trends
hold on steps 0.155 to 0.25, past the 0.15 that Figure 2 shows. These
are findings, not part of the verdict [verified:
`results/replication/beyond.csv`, made by
`scripts/replication/beyond.jl` with the command in
`scripts/replication/README.md`]:

- Claim 3's ordering holds at every step where either power exceeds
  0.1 (257 checks): the randomized Tukey HSD is never above Wilcoxon
  with BH or the t-test with Bonferroni.
- Claim 4 holds: at 5 and 10 systems the randomized Tukey HSD's
  complete power is 0 at every step up to 0.25.
- The curves do not all keep rising. 16 of 2,052 steps show a fall of
  more than three errors, all at 10 systems with 30 or 50 topics, all
  in Wilcoxon tests, at steps 0.23 to 0.245. Wilcoxon with Bonferroni
  at 10 systems and 50 topics falls from 0.511 at step 0.205 to 0.252 at
  0.245, then rises to 0.702 at 0.25.

A likely cause is the authors' effect model, not the tests. The
simulated system at position `i` has its fitted weights scaled by
`p = 1 + i * step`, or divided by it [verified: read,
`SystemModel.java` and `ProbabilityModel.java` at `e6bcc5c`]. With 10
systems `i` runs from -4 to 5, so `p` for the lowest system is
`1 - 4 * step`, which reaches 0 at step 0.25: the model leaves its
range as the step nears 0.25, and at their last step,
0.2500000000000001, `p` is -4.4e-16 [verified: computed]. With 3 and 5
systems `p` stays above 0 up to 0.25 [reasoned: from the same code],
and their curves show no fall [verified: `beyond.csv`]. That the
breakdown causes the falls is reasoned, not shown. So past 0.15 the
trends the paper reports hold, except where the simulation itself
breaks down, at 10 systems near 0.25.

### The replication data

The authors' code reads two inputs: a directory of TREC run files (`-r`)
and one qrels file (`-q`) [verified: read, `Main.java` and
`TRECParser.java` at `e6bcc5c`].

- **Run files.** One file per submitted run, one line per retrieved
  document. The parser reads the topic from the first column and the
  document from the third, and takes the ranking from the order of the
  lines; the rank and score columns are not read. For every run and topic
  it fits a logistic curve of relevance against rank, and the simulated
  systems are drawn from that curve [verified: read,
  `ProbabilityModel.java`]. So the input is the raw rankings, and the code
  computes average precision itself. The plotting scripts only pick up
  result files of runs whose names start with `input` [verified: read].
- **Qrels.** The TREC-8 ad hoc relevance judgments, one line per judged
  document (topic, iteration, document, relevance 0 or 1) [verified:
  read, NIST's qrels page]. The parser reads the first, third and fourth
  columns [verified: read].

Where they come from [verified: read, trec.nist.gov, 2026-12-23]:

- The qrels are public:
  `https://trec.nist.gov/data/qrels_eng/qrels.trec8.adhoc.parts1-5.tar.gz`,
  325,935 bytes, last modified 2000-02-16. The page states no terms of
  use.
- The runs are in NIST's password-protected results area, one gzipped
  file per run. Access is requested from the TREC Program Manager, and
  before access is granted the requester signs TREC's "Agreement
  Concerning Dissemination of TREC Results" [verified: read, the agreement
  as signed by the maintainer, 2026-12-23]. NIST then gives a login. The
  folder is not listed, so the 129 files are named in
  `data/trec8/run-urls.txt`, the links on the public page
  https://pages.nist.gov/trec-browser/trec8/adhoc/runs/ as of 2026-12-23.

What the agreement asks of this project [verified: read, the agreement].
It governs how TREC results are reported, not how the data is used:

- A publication states the limits of the testing conditions and the
  experimental nature of the tasks, data and evaluation, and references
  the full TREC-8 proceedings (guideline 1). References to TREC on a web
  site link to the TREC web site (guideline 5).
- Comparisons between systems may not be made with other named teams for
  individual tests, and are made only with accepted significance tests,
  whose results are given (guideline 6). The simulations draw systems from
  the runs but do not compare the teams. Their per-run output is named by
  run, so it is kept private (below), and only averages over the runs are
  published.
- A copy of any publication that quotes or refers to TREC results goes to
  the TREC program chair (guideline 7).

How they are kept. The runs are not committed and not redistributed: the
agreement gives no permission to do so. They stay on the maintainer's
machine. The repository holds the script that fetches them
(`scripts/trec8/fetch-runs.sh`, described in `scripts/trec8/README.md`),
the list of files, and `data/trec8/runs.sha256`, the SHA-256 of each
file. The checksums were recorded by the maintainer from the files first
downloaded, and the script only checks against them, so anyone with
their own access can confirm they hold the same files. There are 129
runs, the number the paper uses [verified: the 129 lines of
`data/trec8/runs.sha256`]. The qrels are fetched by
`scripts/trec8/fetch-qrels.sh` and checked against
`data/trec8/qrels.sha256`.

How the output is kept. The output of the authors' simulation names each
TREC run, so it is committed to a private repository, mounted here as a
submodule at `results/reduced`, and not to this one (`CONTRIBUTING.md`,
"Output whose data may not be published is kept private"). What is
published from it, such as the averages over runs that the replication
is judged on, is computed by a committed script and committed here,
with the submodule pointer recording which output it came from. The
maintainer gives access to the private repository on request. Without
access, `git submodule update --init` fails for that folder only. Whether
named comparisons may be published, as a replication of the Million
Query experiment would need, is left until that work starts.

Each run records in its `run.json` the commit it ran at. Pull requests
are merged with merge commits, so those commits are on `master`, except
for the two runs of issue #18, whose pull request (#28) was squashed:
their commits, `97854c7` (the timing run) and `a860b88` (the reduced
run), are on that pull request's branch, which GitHub keeps
[verified: both reachable from `pull/28/head`], and are fetched with
`git fetch origin pull/28/head`.

### Power at equal achieved error and per pair

Issues #39 and #40 ask whether the paper's way of measuring power made
the randomized Tukey HSD look worse than it is. They keep the authors'
simulation, data, tests and grid, and change only the measurement, so
that any difference is the measurement's. This subsection fixes their
plan before the run (issue #47).

The questions:

1. **Per pair and any pair** (#40). The paper reports complete power
   only (section 2, "Ways to count power across many pairs"). With
   per-pair and with any-pair power, is the randomized Tukey HSD still
   below its competitors? And at 5 and 10 systems, is its power still
   near zero, as claim 4 has it for complete power?
2. **Equal achieved error** (#39). The paper compares every test at
   alpha = 0.05, but their error rates differ (Figure 1). When each
   test's threshold is set so that its FWER at step 0 is 0.05 in each
   cell size, is the randomized Tukey HSD's power still below its
   competitors', by each of the three measures?

What these questions can and cannot show. At steps above 0 every pair
truly differs, so a test cannot make a false discovery there, and its
power shows nothing of what that power costs in false alarms. So
question 1 can say whether the measure hurt the randomized Tukey HSD,
not which test to recommend; that needs some pairs equal and some not
(#41). And question 2 is partly predictable: the randomized Tukey HSD's
FWER at alpha is already about 0.05, and most corrected tests are at or
below it (section 8, "The verdict reached"), so calibrating should
mostly raise its competitors' power [reasoned]. Saying so beforehand
makes either result easier to read.

The competitors. The randomized Tukey HSD is judged against four tests:

- **the t-test with Holm**, the closest match: it also compares means
  and controls the FWER;
- **Wilcoxon with Holm**, which controls the FWER with ranks;
- **Wilcoxon with Benjamini-Hochberg** and **the t-test with
  Bonferroni**, the two competitors in claim 3.

Bonferroni and BH alone would be weak tests of the paper's ordering.
Bonferroni is the least powerful FWER correction: at 10 systems, 50
topics and step 0.15, complete power is 0.006 for the t-test with
Bonferroni, 0.382 with Holm and 0.846 for Wilcoxon with Holm
[verified: `results/replication/averages.csv`]. BH controls the false
discovery rate, a weaker promise, and when every pair differs it cannot
make a false discovery, so its boldness costs it nothing here: under
complete power it equals no correction [verified: equal in
`results/replication/averages.csv`].
The other tests are reported in the output, not judged.

The data. The authors' corrections return a decision at alpha, not an
adjusted p-value [verified: read, `BonferroniCorrection.java`,
`HolmCorrection.java`, `BHCorrection.java` at `e6bcc5c`]. So a patch to
their simulation writes, for every simulation (issue #48):

- the score matrix, topics by systems, from which every test is
  computed. Later work can apply other tests to the same data, such as
  the variants of #43;
- the raw p-value of every pair, labelled by the pair's two systems,
  from the t-test, the Wilcoxon test and ANOVA with Tukey.

The randomized Tukey HSD's p-values come from RandomizedTukeyHSD.jl,
computed from the recorded score matrices with 100,000 permutations and
a seed per simulation (`scripts/records/tukey.jl`, issue #56), not from
the authors' Java, which the runs skip. The two implementations agree:
on one matrix within Monte Carlo error (issue #19), and over the 384
simulations of a small grid, 34 of 17,280 pairs beyond three errors,
about as many as chance gives (issue #56). Amended on 2026-12-29, before
either run.

The corrections are applied afterwards, as adjusted p-values:
Bonferroni, Holm, Benjamini-Hochberg and Benjamini-Yekutieli, each on
the t-test and on the Wilcoxon test. A test rejects a pair when its
adjusted p-value is at most the threshold. At alpha = 0.05 this must
give back, simulation for simulation, the authors' own rates in the
per-run files of the same run; the analysis does not start until it
does. The output names TREC runs, so it is kept privately, like the
replication's (section 8, "How the output is kept").

Two runs, on the replication's grid (average precision; 3, 5 and 10
systems; 10, 30 and 50 topics; all 129 runs):

- **Run A, for power**: steps 0 to 0.15, the range Figure 2 shows, at
  `S = 16`, so `N = 2,064` per cell. Steps past 0.15 are left out: the
  authors' effect model breaks down near 0.25 at 10 systems (section 8,
  "Past the plotted steps").
- **Run B, for the thresholds**: step 0 only, at `S = 128`, so
  `N = 16,512` per cell size. A threshold is a 5% quantile; at
  `N = 2,064` it would rest on about 100 simulations in the tail, at
  `N = 16,512` on about 825. Taking the thresholds from one run and the
  power from the other keeps the error of the one out of the other.

Both runs keep the authors' topic sets: a cell with n topics uses the first n
topics in a hash map's order, the same in every simulation
([docs/authors-model.md](docs/authors-model.md), section 5), so the results stay
comparable with the paper's. Whether results depend on which topics a cell uses
is issue #61.

The measures, for each test and cell, from the share of simulations in
which the test does something at threshold `t`:

- the FWER at step 0: at least one pair rejected;
- complete power at steps above 0: every pair rejected;
- any-pair power: at least one pair rejected;
- per-pair power: the mean, over simulations, of the share of pairs
  rejected; reported overall and by the distance between the pair's
  systems, from 1 to `m - 1` steps apart, so that power on close pairs
  and on distant ones can be told apart (section 4, item 6).

At step 0 every null hypothesis is true and at the other steps every one
is false ([docs/authors-model.md](docs/authors-model.md), section 3), so
these are the paper's two scenarios.

The calibration. Each test's threshold, in each cell size, is the
largest observed value of its smallest adjusted p-value at which its
FWER in run B is at most 0.05. P-values can tie, so a plain 5% quantile
could give an FWER above 0.05. The case that matters is the Wilcoxon
test at 10 topics: its statistic takes at most 56 values, so it has at
most 28 distinct p-values, the smallest about 0.0051 [reasoned: the
normal approximation the authors' code uses, `UnadjustedWilcoxon.java`
at `e6bcc5c`], and with Bonferroni, Holm and BY at 10 systems and 10
topics its FWER at alpha is 0 [verified:
`results/replication/averages.csv`]. The randomized Tukey HSD's steps of
1/100,000 are negligible beside it. Two rules follow:

- If no observed value gives an FWER of at most 0.05 in run B, the test
  has no threshold in that cell size: it rejects nothing there, and the
  cell is reported as not calibratable and is not judged at the
  calibrated threshold.
- The FWER a test achieves in run B at its threshold is reported with
  it. If it is below 0.04, the test is not at equal achieved error, so
  its comparisons at the calibrated threshold are reported but do not
  count toward any verdict of question 2.

The Monte Carlo error of a measure is the standard deviation of its
value over simulations, divided by `sqrt(N)`; for a share of
simulations this is the binomial error used for the replication. Two
tests are compared on the same simulations, so the error of their
difference is that of the per-simulation difference, which allows for
their correlation. At calibrated thresholds the error also includes the
thresholds' own uncertainty, by a bootstrap of run B: run B's
simulations are resampled, the thresholds recomputed, and the spread of
the resulting power differences added. Fixed 2026-12-30, before any
threshold was computed (#71): 200 resamples of run B's simulations
within each cell size, with seed 5; for each comparison, the variance of
the difference over the resamples is added to the square of the paired
error, the total error being the square root of their sum, since the
two come from independent simulations (run A's and run B's).

The decision rules. Each question compares the randomized Tukey HSD
with each of the four competitors, in each cell where either power
exceeds 0.1, at each step from 0.005 to 0.15, by three Monte Carlo
errors of the difference. A comparison where both powers exceed 0.95 is
left out, since near 1 both tests are at the ceiling; how many are left
out is reported. The rules:

- **below** if the randomized Tukey HSD is lower by more than three
  errors; **above** if higher by more than three; **level** otherwise.
- For a measure, a threshold (alpha or calibrated), a competitor and a
  cell size, the paper's ordering **holds** if no two adjacent steps are
  level or above; **is overturned** if two adjacent steps are above; and
  is **mixed** otherwise. A single step cannot decide it. The counts of
  below, level, above and left out are reported with each verdict.
- Question 1's second part holds if, at 5 and 10 systems, the randomized
  Tukey HSD's per-pair power is not above 0.1 by more than three errors
  at two adjacent steps.
- As a check of the calibration, each test's FWER at its threshold in
  run A should equal its FWER in run B within three errors of their
  difference, using both runs' errors. A failure is reported; it does
  not stop the analysis.

Clarified on 2026-12-29, after the runs and before any power comparison
was computed (issue #68):

- A verdict follows the rule as written: isolated steps above, none
  adjacent to another, leave the ordering holding, since a single step
  cannot decide it. A verdict is always reported with its counts of
  below, level, above and left out, never alone.
- Per-pair power by the distance between the pair's systems is
  reported, not judged. Whether the randomized Tukey HSD misses close
  pairs is a question for issue #42 (section 4, item 6).
- As a descriptive summary that decides nothing, each verdict is
  reported with the average difference between the randomized Tukey
  HSD's power and the competitor's over the steps that count, and its
  Monte Carlo error: the square root of the sum of the steps' squared
  errors, divided by their number, the steps being separate
  simulations. Where the verdict and the average disagree, for instance
  a verdict that holds with an average near zero, the curves may cross;
  the report says so and looks at them.
- Added on 2026-12-30 and revised on 2026-12-31, before the bootstrap
  was run on runs A and B (#71): at calibrated thresholds, the
  bootstrap's part of the error is not independent across steps, since
  all the steps of a cell size share each resample's thresholds. The
  bootstrap therefore also reports, for each comparison, the covariance
  over the resamples between the differences at any two steps. The
  average's error is the square root of the sum of the counted steps'
  squared paired errors plus the sum of the bootstrap's covariances
  over every pair of counted steps (each step's variance included),
  divided by the number of counted steps. At alpha there is no
  bootstrap part and this is the error above. The verdicts use each
  step's own total error, as before; the average still decides nothing.

These are findings about the paper's measurement, reported beside the
replication's verdict; they do not change it. Recorded on 2026-12-28, before
either run; revised the same day, before either run, after a review that added
the score matrices, the pairs' labels and distances, the Holm competitors, the
ceiling, the per-cell-size verdicts, the calibration's ties and uncertainty, and
the rules for a test that cannot be calibrated.

#### Findings for #40: per-pair and any-pair power at alpha

From run A (`20261229-005225`), with `scripts/power/run.sh`
(`results/power/alpha`: `measures.csv`, `comparisons.csv`,
`verdicts.csv`, and the figures `per_pair.png` and `any.png`). Every
recorded decision of the authors' code was reproduced from the recorded
p-values [verified: measures.jl's report]. Of the 72 verdicts, 39 are
overturned, 28 hold and 5 are mixed [verified: `verdicts.csv`].

- **Against the t-test with Bonferroni or Holm, by any-pair power, the
  ordering is overturned in all 9 cell sizes**: the randomized Tukey HSD
  is more likely to find at least one of the differences, by 0.03 to
  0.23 on average over the counted steps [verified: `verdicts.csv`].
  The two t-tests' any-pair power is the same at every step (270 lines,
  none different), since both reject at least one pair exactly when the
  smallest p-value is at most alpha over the number of pairs [verified:
  `measures.csv`; reasoned for why].
- **Against the t-tests, by per-pair power, the curves cross.** At 10
  topics the randomized Tukey HSD is above at most counted steps; at 30
  and 50 topics it is above at small effects and below at large ones.
  At 3 systems and 30 topics against Holm, for instance, it is 0.009 to
  0.022 above from step 0.005 to 0.050, within 0.005 from 0.055 to
  0.065, and 0.023 to 0.183 below from 0.070 on [verified:
  `comparisons.csv`]. The verdicts are overturned (16 of 18) or mixed
  (2), with averages from 0.075 above to 0.193 below; these are the
  disagreements between verdict and average that the plan says to look
  into, and the figure shows the crossing.
- **Against Wilcoxon with Benjamini-Hochberg or Holm, the ordering mostly
  holds**: by per-pair power it holds in 17 of 18 cells, 0.12 to 0.43
  lower on average; by any-pair power in 11 of 18, with 3 mixed and 4
  overturned. The exceptions are at 10 topics but for one any-pair
  verdict, mixed, at 3 systems and 30 topics. At 10 systems and
  10 topics, Wilcoxon with Holm has no power at all, any-pair or
  per-pair, at any step [verified: `measures.csv`]: with 10 topics its
  smallest p-value is about 0.0051, above Holm's first threshold of
  0.05 / 45 = 0.0011 [reasoned], so the verdicts there (overturned)
  reflect the test's coarseness, not the randomized Tukey HSD's
  strength. At 5 systems and 10 topics, Wilcoxon with Holm does reject
  (any-pair power up to 0.91), and by any-pair power the randomized
  Tukey HSD is above it at every counted step, while by per-pair power
  it is below [verified: `verdicts.csv`].
- **The randomized Tukey HSD's per-pair power is not near zero at 5 and
  10 systems**: it reaches 0.28 to 0.64 at step 0.15, and question 1's
  second part fails in all six cells [verified: `measures.csv`,
  `near-zero.csv`]. Its complete power there is 0 at every step [verified], as
  the paper reports: "virtually no power" holds of complete power only.
  Its per-pair curves level off at 5 and 10 systems while the others
  keep rising (`per_pair.png`), perhaps because it misses close pairs
  [reasoned, not checked]; per-pair power by distance can tell, and is
  left to #42.

So the paper's ordering depends on the measure. By complete power, the
randomized Tukey HSD is the weakest; by per-pair and any-pair power, it
stays weaker than Wilcoxon with BH or Holm, except where the Wilcoxon
tests are too coarse to reject, but is not weaker than the t-tests with
Bonferroni or Holm, crossing them by effect size. Part of its advantage
over those t-tests may be calibration: their FWER at alpha is well below
0.05 (Figure 1), and #39 compares the tests at equal achieved error.

#### Findings for #39: power at equal achieved error

From run A (`20261229-005225`) at thresholds calibrated on run B
(`20261229-050235`), with `scripts/power/run.sh -c`
(`results/power/calibrated`: `thresholds.csv`, `measures.csv`,
`comparisons.csv`, `bootstrap.csv`, `covariance.csv`, `verdicts.csv`,
`log`, `run.json`). The errors include the thresholds' own uncertainty,
by the plan's bootstrap of run B (200 resamples, seed 5; #71).

- **What the bootstrap changed.** These findings were first recorded
  without it (`verdicts.csv` at commit `e3655d7`). With it, one verdict
  changed: Wilcoxon with Holm, by any-pair power at 3 systems and 30
  topics, from holds (19 below, 1 level) to mixed (18 below, 2 level)
  [verified: `verdicts.csv` at both commits]. Every other statement
  below held before and holds with it. Wilcoxon with Holm at 10 systems
  and 10 topics was not calibratable in any of the 200 resamples
  [verified: `log`].
- **The calibration.** Of the 108 procedures and cell sizes, 101 are
  calibrated, 4 are below the floor (Wilcoxon unadjusted, with
  Bonferroni and with Holm at 5 systems and 10 topics; the t-test with
  BY at 10 systems and 10 topics) and 3 are not calibratable (the same
  three Wilcoxon procedures at 10 systems and 10 topics) [verified:
  `thresholds.csv`]. Each calibrated procedure's FWER in run A at its
  threshold equals run B's within three errors: 105 of 105 [verified:
  `log`]. Wilcoxon with Holm at 3 systems and 10 topics achieves 0.0400
  exactly, at the floor, and is counted.
- **The randomized Tukey HSD hardly moves; the t-tests do.** Its
  thresholds are 0.047 to 0.053, while those of the t-test with
  Bonferroni or Holm are 0.078 to 0.335, and those of Wilcoxon with BH
  or Holm 0.043 to 0.162 [verified: `thresholds.csv`]. At 0.05 the
  randomized Tukey HSD already uses its error; the t-tests, as Figure 1
  shows, did not.
- **By per-pair power, the paper's ordering holds against every
  competitor.** Against the t-tests it holds in 17 of 18 cell sizes and
  is mixed in one (Bonferroni, 3 systems and 10 topics), 0.055 to 0.294
  lower on average; at alpha, 16 of these were overturned [verified:
  `verdicts.csv` of both analyses]. Against Wilcoxon with BH or Holm it
  holds in every cell size that is judged (16; one is below the floor,
  one not calibratable). The crossing with the t-tests at alpha (#40's
  findings) is gone.
- **By any-pair power, the randomized Tukey HSD and the t-tests are
  close.** Against the t-test with Bonferroni or Holm (the same
  any-pair power, as at alpha), the ordering holds in 4 of 18, is mixed
  in 8 and overturned in 6, with averages from 0.063 below to 0.027
  above [verified: `verdicts.csv`]. The overturned ones (3 systems and
  30 topics, 5 and 10, 10 and 10) come from large effects: at 3 systems
  and 30 topics against Holm, for instance, the randomized Tukey HSD is
  lower at most steps up to 0.075, by up to 0.037, and higher at most
  steps from 0.080 on, by up to 0.023, where the t-test levels off near
  0.95 [verified: `comparisons.csv`]. Only at 10 systems and 10 topics
  is it above at most steps. These verdicts were the nearest the
  margin; none changed with the bootstrap's errors [verified:
  `verdicts.csv` at both commits].
- **Against Wilcoxon with BH or Holm, by any-pair power, the ordering
  holds or is mixed** in every cell size that is judged (13 hold, 3
  mixed), including 10 systems and 10 topics against BH, overturned at
  alpha [verified: `verdicts.csv`].

So at equal achieved error the paper's ordering is supported: the
randomized Tukey HSD's advantage over the t-tests with Bonferroni or
Holm at alpha (#40's findings) came from their being conservative at
0.05. By per-pair power it is the weakest of the five; by any-pair power
it is about even with the t-tests and below the Wilcoxon tests. What
stands from #40 is that its "virtually no power" is a statement about
complete power.

### Error control under mixed nulls

A proposal for issue #41 (#79), for review before any script or run;
revised after a review that changed what it reports, added the equal
pair at the top of the spread, kept the shifts within the authors'
range, and traded steps for simulations; and again after a second review
that judged the effect of spread only on equal systems at multiplier 0.

**The question.** Does the randomized Tukey HSD keep control of the
family-wise error when some systems are equal and others are not? Its
guarantee is argued for the case where every system is equal (section 3,
"Why this controls FWER"); strong control asks for it whatever the
mixture, and the shuffle mixes in the systems that truly differ
(section 3, "What the argument does not cover"). The paper tested only
the two pure cases. A simulation can refute strong control but not
establish it: what it can show is whether a failure is found in the
arrangements it tries. The same runs answer a second question, the one
a reader of the paper's recommendation asks: how many false alarms come
with the extra findings of the Benjamini-Hochberg procedures?

**The data.** The authors' simulation, with the systems' shifts set by
`-S` (#59): equal multipliers give systems drawn from the same curves,
so a pair at distance 0 is a true null and every other pair a true
alternative, at every step above 0. In this model the shift changes a
system's score variance as well as its mean, and the shuffle pools all
systems, so where the equal systems sit in the spread may matter: a null
pair noisier than the pool is where the test would be likeliest to
exceed its level [reasoned: untested]. Four arrangements, whose
multipliers, at step 0.15, scale the weights by 0.4 to 1.75, the
authors' own range (1 - 4 x 0.15 to 1 + 5 x 0.15):

- **Pair, low**: one pair of equal systems at the bottom of the spread,
  the others one step apart: `0,0,1`; `-2,-2,-1,0,1`;
  `-4,-4,-3,-2,-1,0,1,2,3,4`.
- **Pair, high**: the same, the equal pair at the top: `0,1,1`;
  `-2,-1,0,1,1`; `-4,-3,-2,-1,0,1,2,3,4,4`.
- **Block**: about half the systems equal, at multiplier 0, the rest
  one step apart: `0,0,0,1,2`; `0,0,0,0,0,1,2,3,4,5`.
- **Two blocks**: two groups of equal systems, one step apart:
  `0,0,1,1,1`; `0,0,0,0,0,1,1,1,1,1`. Many null pairs, little spread.

Block and two blocks need at least 5 systems, so they run at 5 and 10;
the pairs also at 3. A single system far from the rest is left to #42:
it tests whether an outlier costs power.

**The measures**, for each procedure, cell size and step, from the
simulations' adjusted p-values at alpha 0.05, each with its Monte Carlo
error (the standard deviation over simulations over the square root of
their number):

- **Null FWER**: the share of simulations in which at least one equal
  pair is rejected. The primary measure, for every procedure.
- **Null per-pair error**: the mean share of equal pairs rejected.
- **FDR**: the mean, over simulations, of the share of rejections that
  are equal pairs (0 where nothing is rejected).
- **Power over the different pairs**: per-pair, any-pair and complete,
  counting the different pairs only.
- **The null pairs' p-values**, for the randomized Tukey HSD: the mean
  share of equal pairs whose p-value is at most 0.05, 0.2 and 0.5.

The authors' own decision is not used: their code counts every pair as
different at any step above 0.

**What is reported.** Each procedure's null FWER beside its per-pair
power over the different pairs, in one table and one figure per
arrangement and cell size, so that what a procedure gains in power can
be read against what it costs in false alarms; Wilcoxon with Holm
against Wilcoxon with Benjamini-Hochberg is drawn out, the two sharing
their base test.

**The rule.** Each procedure is judged against the guarantee it claims
(principle 5), at each step from 0.03 to 0.15 in each arrangement and
cell size:

- the t-test and the Wilcoxon test with Bonferroni or Holm, the
  randomized Tukey HSD, and ANOVA with Tukey claim FWER control: a step
  **exceeds** if the null FWER is above 0.05 by more than three Monte
  Carlo errors;
- with Benjamini-Hochberg or Benjamini-Yekutieli they claim FDR control:
  a step exceeds if the FDR is above 0.05 by more than three errors.
  Their null FWER is reported with the others as a main result, marked
  as a guarantee they do not claim. Their FDR verdict is close to
  foregone where few pairs are null (with 1 null pair of 45, the
  procedure's bound is about 0.05 x 1/45) [reasoned];
- the unadjusted tests claim nothing and are reported only.

Per procedure, arrangement and cell size, the guarantee **fails** if two
adjacent steps exceed, **shows no failure** if none does, and is
**unclear** otherwise; a single step cannot decide it, and the counts of
steps exceeding are reported with each verdict. For the randomized Tukey
HSD the result is stated as: a failure was found (where), or no failure
was found in these arrangements, with its largest null FWER and that
value's error. Step 0, where every system is equal whatever the
arrangement, is a check: each procedure's FWER there should equal run
B's within three errors of their difference.

**Family size against spread.** A null FWER far below 0.05 does not by
itself show that the spread between systems widens the shuffle (section
4, item 6): with 1 null pair of 45, any single-step procedure is far
below 0.05, because its threshold covers all 45 pairs. For null pairs at
multiplier 0, their own score distribution and the family's size stay
fixed from step 0 to step 0.15 while the other systems move away; equal
systems at any other multiplier have their curves rescaled with the
step, so their own variance changes too. Item 6 is therefore judged
only on the null pairs at multiplier 0: `0,0,1` (run C, 3 systems), the
block (run E) and the zero group of two blocks (run F); at 10 systems,
runs E and F put the same five equal systems beside a spread of 5 steps
or of 1. For the randomized Tukey HSD, item 6 is **supported** in a cell
size if those null pairs' share of p-values at most 0.2 is lower at step
0.15 than at step 0 by more than three errors of the difference; **too
few to judge** if step 0 has 9 or fewer such p-values, too few for even
a fall to none to exceed three errors; and **not supported** otherwise.
The counts, the shares at 0.05 and 0.5 and the null FWER are reported
across steps with it, and the other null pairs' are reported without a
verdict on item 6. A procedure is called conservative only with this
comparison beside it. The other systems change in variance as well as
in mean as they move, and both widen the shuffled range, so a verdict is
about the other systems moving away, not about their mean differences
alone; the recorded scores allow the two to be separated later (for
example by centring each system's scores before the shuffle), with no
new simulation.

Power is reported, not judged: comparing power under mixed nulls at
equal achieved error would need thresholds calibrated on the mixtures
themselves, a question of its own.

**A limit.** Equal systems here share the same curves, so the
differences between them are symmetric around zero, the conditions that
suit the Wilcoxon test; its error is tested where it is at its best.
Equal means with differently shaped scores are #81's experiment. Neither
replaces the other.

**How the outcomes read.**

- The randomized Tukey HSD shows no failure and its null pairs' p-values
  rise with the spread: item 6 is supported as a cause of its low power,
  which points to a step-down variant (#43); it does not rescue the
  test.
- It shows no failure and the p-values do not move: item 6 loses
  support; the statistic or the single step is looked at instead.
- It fails: the main argument for using it weakens, and that is the
  headline.
- Benjamini-Hochberg has a high null FWER and Holm does not: Holm on the
  same base test keeps the family-wise guarantee, and its cost in power
  is stated; for the Wilcoxon test this waits on #81.

**The runs.** One run per arrangement, on the replication's grid (average
precision; 10, 30 and 50 topics; all 129 runs), seeded, with records,
the authors' randomized Tukey HSD skipped and the library's computed
from the records (`scripts/records/tukey.jl`):

| Run | Arrangement | Systems | `-s` | Library seed |
|---|---|---|---|---|
| C | pair, low | 3, 5, 10 | 6 | 7 |
| D | pair, high | 3, 5, 10 | 8 | 9 |
| E | block | 5, 10 | 10 | 11 |
| F | two blocks | 5, 10 | 12 | 13 |

Each at `S = 64` simulations per run (`N = 8,256` per cell), at steps 0,
0.03, 0.06, 0.09, 0.12 and 0.15. At a null FWER of 0.05 the Monte Carlo
error is then about 0.0024, so an excess of about 0.007 is detected.
Runs C and D have 445,824 simulations each, E and F 297,216 each,
1,486,080 in all: about 2.6 times run A, whose simulations took 2 hours
45 minutes before the library's Tukey [verified: its `run.json`], so the
four take roughly 7 hours before theirs [reasoned].

## 9. Open questions

- Does the randomized Tukey HSD keep strong control (mixed nulls)?
- How much of the published power gap remains once the comparison is made at
  equal achieved error?
- How does power behave beyond 100 topics, the largest size the paper
  tested, up to several hundred?
- How much of the gap comes from the statistic (means against ranks) and
  how much from the correction?
- Does a step-down variant recover power? Which form is valid for
  permutation tests in this design?
- Does studentizing help, and when?
- May comparisons between named TREC runs be published under guideline
  6 of TREC's agreement if the tests are reported in full, as a
  replication of the Million Query experiment would need (section 8,
  "The replication data")?
- Does the spread between systems inflate the shuffle null (section 4,
  item 6), and does the test recover power when systems are clustered or
  unevenly spaced?
- Where does the Million Query truth threshold of 0.05% MAP get computed?
  It is not in the Java files read.

## 10. Decision log

| Date       | Decision                                                      |
|------------|---------------------------------------------------------------|
| 2026-11-13 | The implementation language is Julia.                         |
| 2026-11-13 | Replicate the published setup before anything else.           |
| 2026-11-13 | Adopt the conventions of RandomizedTukeyHSD.jl (#1).          |
| 2026-11-13 | Prototype new procedures here; upstream only if useful.       |
| 2026-11-13 | Name the paper's limits specifically; avoid "fair".           |
| 2026-11-13 | Cross the statistic with the correction in the comparison.    |
| 2026-11-14 | Use the authors' Java code as the replication baseline (#7).  |
| 2026-12-23 | Keep the TREC-8 runs out of the repository (#17).             |
| 2026-12-27 | Keep named per-run output in a private submodule (#18).       |
| 2026-12-28 | Replication partly replicated: ANOVA's FWER (#20, #31).       |
| 2026-12-28 | Organize issues by goal; kinds of work are labels (#37).      |

## 11. Glossary

- **Block / topic**: one unit scored by every system.
- **Treatment / system**: one of the things being compared.
- **Range**: the largest system mean minus the smallest.
- **Exchangeable**: interchangeable, so that shuffling them does not change
  the distribution.
- **FWER**: probability of at least one false alarm in the family of tests.
- **FDR**: expected fraction of discoveries that are false.
- **Weak control**: the error guarantee holds only when all hypotheses are
  true. **Strong control**: it holds whichever hypotheses are true.
- **Single-step / step-down**: one threshold for all hypotheses / thresholds
  recomputed in rounds.
- **Studentized**: divided by an estimate of its own standard error.
- **Common random numbers**: giving every method the same random data.

## 12. References

Otero et al. was read in full (arXiv v1, text and figures) on 2026-11-13.
[verified] The others are cited from memory or from an earlier session and
were not re-read. [unverified]

- Otero, Parapar, Barreiro. Towards Reliable Testing for Multiple
  Information Retrieval System Comparisons. ECIR
  2025. [DOI](https://doi.org/10.1007/978-3-031-88711-6_27). [verified:
  [arXiv v1](https://arxiv.org/abs/2501.03930)]
- Otero's code: [IRLab-UDC/multiple-testing](https://github.com/IRLab-UDC/multiple-testing),
  `main` at `e6bcc5c0f95372876590707ba36fe2aa70c1472e` (pushed 2026-05-07).
  Read on 2026-11-14: `RandomisedTukeyHSD`, the correction classes, the
  system model and the experiment drivers. Nothing was run. [verified:
  read]
- Carterette. Multiple testing in statistical analysis of
  systems-based information retrieval experiments. ACM TOIS,
  2012. [DOI](https://doi.org/10.1145/2094072.20940).
- Sakai. Laboratory Experiments in Information Retrieval: Sample
  Sizes, Effect Sizes, and Statistical Power. Springer,
  2018. [DOI](https://doi.org/10.1007/978-981-13-1199-4).
- Tukey. The problem of multiple comparisons, 1953.
- Benjamini, Hochberg. Controlling the false discovery rate. JRSS B,
  1995. [DOI](https://doi.org/10.1111/j.2517-6161.1995.tb02031.x).
- Holm. A simple sequentially rejective multiple test procedure,
  1979. [DOI](https://doi.org/10.2307/4615733).
- Westfall, Young. Resampling-Based Multiple Testing, 1993.
