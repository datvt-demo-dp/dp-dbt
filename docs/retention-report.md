# Retention of a simulated team workspace product

An analysis in the order of Dentmakers' article
[Retention](https://dentmakers.substack.com/p/retention), on two years of
simulated data: 2,001 workspaces that signed up from January 2025 to 18 December
2026, and their 28,833 members. The numbers are invented. The method, and the
ways it can mislead, are the point.

## Summary

- **The product keeps a core of teams.** 55% of workspaces are still active at
  month 12. About 70% of everything lost by then is lost in the first three
  months.
- **Newer cohorts are better**: 73% active at month 3, against 61% for the first
  six cohorts. The real improvement is larger, because newer customers are
  smaller teams that are harder to keep.
- **Per-seat pricing turns the same customer losses into growth.** Net revenue
  retention at month 12 is 132% per seat and 87% at a flat price, while both keep
  about 85% of customers. The per-seat figure rests on only 39 customers.
- **Teams that send 2,000 messages in 30 days mostly stay** (95%, against 39%).
  That does not show that messages make them stay.

## How it is measured

| Term | Meaning here |
|---|---|
| Customer | A workspace, not a person |
| Active | Somebody in it sent at least one message |
| Month n | Days 30n to 30n+29 from that workspace's own start |
| Cohort | Workspaces that signed up in the same calendar month |

A cohort is only counted at month n once all of it has lived through month n.
Pooled figures therefore describe **older cohorts only** at late months.

## 1. What counts as active

| Month | Sent a message | Only needed to open the app |
|---|---|---|
| 1 | 83% | 89% |
| 3 | 68% | 81% |
| 6 | 62% | 71% |
| 12 | 55% | 56% |

At month 3 a login-based metric reports 12 points more retention. Those are
abandoned teams where somebody still looks up an old message.

**Trap:** the easy event to log (a login) is not the one that shows value.

## 2. Does the curve flatten?

Yes. Workspaces lose 32 points in the first three months and 13 in the next nine.
By the article's test, the product has found a group it fits.

The pooled curve still slopes gently down at month 12, so "flattens" means slow
loss here, not none.

## 3. Are newer cohorts better?

Active at month 3:

| | First 6 cohorts | Latest 6 cohorts | Change |
|---|---|---|---|
| All workspaces | 61% | 73% | +13 points |
| Small teams | 50% | 66% | +16 |
| SMB / mid-market | 65% | 84% | +19 |
| Enterprise | 85% | 100% | +15, on only 41 and 31 workspaces |

Every segment improved by more than the total did. Small teams retain worst and
became a larger share of signups, which pulls the blended figure down. This is
the article's two forces at once: a better product, and a widening market.

**Trap:** single cohorts hold 55 to 106 workspaces, so one month moving 5 to 10
points means little. Compare groups of cohorts.

## 4. Against the benchmarks

| Segment | Month 12 | Good | Great | Reading |
|---|---|---|---|---|
| Small teams | 45% | 60% | ~80% | Below good |
| SMB / mid-market | 58% | 60% | ~80% | About good |
| Enterprise | 83% | 70% | 90% | Between good and great |

The article does not say after how long its benchmarks apply; month 12 is our
assumption. It has no small-team benchmark, so the SMB one is used.

## 5. Revenue retention

| Month 12 | Customers kept | Gross | Net | Customers |
|---|---|---|---|---|
| Flat price | 85% | 87% | 87% | 252 |
| Per seat | 85% | 87% | **132%** | 39 |

The two groups lose customers at the same rate. Under per-seat pricing, the teams
that stay pay more as they hire. This is the article's HubSpot point: pricing
decides whether growth inside an account reaches revenue.

**Traps:**

- *Small sample.* Per-seat pricing began in September 2025, so few of those
  customers have a full year behind them. At month 6, with 326 customers, net
  retention is 121%.
- *Pooling.* Over all customers, net retention appears to fall from 106% at month
  6 to 90% at month 12. Nothing got worse: month 12 is mostly flat-price
  customers, because they are the older ones.

## 6. Annual contracts hide churn

| Annual customers | Still paying | Still sending messages |
|---|---|---|
| Month 3 | 100% | 97% |
| Month 6 | 100% | 94% |
| Month 11 | 100% | 89% |
| Month 12 (renewal) | 85% | 85% |

Until renewal, revenue says nothing is wrong. Usage is the leading indicator and
revenue the lagging one.

## 7. One-time fees

Counting onboarding fees as revenue, retention in month 1 is **16%**. On recurring
revenue alone it is **102%**. No customer left to explain the gap: the fee was
simply not charged twice. Keep it out of revenue retention.

## 8. "Most of our revenue comes from existing customers"

Between 92% and 96% of MRR came from existing customers in every month of 2026. That is not
retention. It mixes every cohort, and would rise further if sales stopped. The
heatmap answers the question; this number does not.

## 9. People, devices and features

| Members who sent a message | D7 | D30 | D90 |
|---|---|---|---|
| All | 83% | 73% | 64% |
| Desktop | 87% | 79% | 70% |
| Web | 82% | 71% | 61% |
| iOS | 79% | 66% | 57% |
| Android | 76% | 60% | 52% |

Each figure covers the seven days starting on that day, so weekends do not
distort it. Android members are lost early: the gap to desktop is already 11
points in the first week.

Teams that connect an integration in their first 14 days retain far better at
month 12 (77% against 40%). As in the next section, that is a correlation.

Daily active members are about 41% of monthly ones on weekdays, and 32% with
weekends included.

## 10. The magic moment

Active in month 3, by messages sent in the first 30 days:

| Messages | Teams reaching it | If reached | If not | Teams sorted correctly |
|---|---|---|---|---|
| 500 | 84% | 80% | 11% | 81% |
| **1,000** | 72% | 87% | 20% | **85%** |
| **2,000** | 53% | **95%** | 39% | 79% |
| 3,000 | 39% | 97% | 50% | 69% |
| 5,000 | 23% | 99% | 60% | 54% |

2,000 gives the article's result almost exactly (Slack: 93%). But there is no
jump at 2,000; retention climbs steadily with volume. A threshold of 1,000 does a
better job of telling apart teams that stay from teams that leave.

**Trap:** this does not show that getting a team to 2,000 messages keeps it. In
this data it would not: an unseen factor, whether the product suits the team,
drives both. On real data you could not see that, and would need an experiment
that raises early messaging for a random half of new teams.

## What this cannot show

- Purchase-frequency cohorts, marketplace GMV retention and consumer benchmarks
  are in the article but do not apply to a workspace product.
- Teams that leave never come back in the simulation, so there is no
  reactivation to study.
- The patterns were planted, so finding them proves the method, not anything
  about real products. The
  answer key, `docs/workspace-answer-key.md` in data-platform-simulators,
  lists them.

## Reproducing it

See "The workspace product" in the [README](../README.md). `make
workspace-check` compares the marts with the simulator's own counts (exact) and
with the planted patterns (within sampling error).
