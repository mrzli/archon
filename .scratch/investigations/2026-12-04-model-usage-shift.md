# Claude Code model usage shift (2026-10-06 to 2026-12-03)

Question: why did Haiku usage spike on 2026-11-09 to 11-12 and then nearly
stop, why did Sonnet only become steady from 2026-11-25, and why does Opus
still dominate token use?

## Setup

- Source: Claude Code transcripts in `~/.claude/projects/**/*.jsonl`,
  including `subagents/` (`cleanupPeriodDays` is 365, so history reaches the
  first day, 2026-10-06).
- Each API response is counted once, keyed by message ID and request ID.
  Days are local dates. 2026-12-04 is left out as a partial day.
- Tokens are input + output + cache writes + cache reads. Cache reads are
  about 97% of all tokens.
- Cost is estimated at API list prices (per million tokens): Opus 5.5 $4 in,
  $20 out, $0.20 cache read; Sonnet 5.5 $2, $10, $0.10; Haiku 5.5 $0.10,
  $0.50, $0.01. Cache writes are priced at 1.25x input (5-minute) and 2x
  input (1-hour). Haiku's higher price above 100K-token prompts is ignored
  here, which understates Haiku's cost.

## Totals

| Period | Tokens | Cost at list price |
|---|---|---|
| 2026-10-06 to 11-03 | 7.8 B | about $2,550 |
| 2026-11-04 to 12-03 | 16.4 B | about $4,800 |
| 2026-12-01 to 12-03 | 3.6 B | about $1,230 (about $12,300 per 30 days) |

All time by model: Opus 81% of tokens and 95% of cost, Haiku 12% and 0.5%,
Sonnet 7% and 4%.

For comparison, Anthropic's cost page
(<https://code.claude.com/docs/en/costs>) gives about $13 per developer per
active day across enterprise deployments, with 90% of users under $30.

## Findings

### Haiku's spike and drop

- 2026-11-09: the skills repository's `queue-work` started implementers on
  the cheapest capable model (skills commit `fa38fcc`), after a trading-app
  replay of six finished items found Haiku matched Opus on fully specified
  items (`trading-app/.scratch/investigations/2026-11-09-model-replay.md`).
  Nearly all Haiku tokens of 2026-11-09 to 11-12 are trading-app
  `general-purpose` subagents implementing backlog and queue items.
- 2026-11-24: the trading-app backlog item 90.17 recorded the recount from
  transcripts and queue files:
  - Opus took over, or fixed a blocking or major finding, on about 13 of 74
    Haiku items. That was nearly every feature spanning several units and
    every broad sweep except plain renames.
  - Haiku went over 100K tokens on 53 of 58 items, so the large-context price
    applied, putting it at about a quarter of Sonnet's cost.
  - The user's reading was about 20% of the weekly limit on a day of Haiku
    work with Opus repairs, and about 6% on the day Sonnet did that work.
- The same day, the skills repository switched `queue-work` to three tiers
  (skills commit `bde9410`): Haiku for contained items, Sonnet for work
  across several units, and Opus for bugs, performance work, investigations,
  and open design. The archon global rules gained the matching rule for
  other delegated agents (archon commit `16a1470` on 2026-11-25, clarified
  in `3773fe2` on 2026-12-01).

### Sonnet from 2026-11-25

Sonnet is used only by subagents, for the middle tier. In queue records
committed since 2026-11-25, across trading-app, trading-lab, skills, archon,
project-tooling and repos, the implementer counts are:

| Implementer | Items |
|---|---|
| Sonnet | 65 |
| Opus | 48 |
| Forks (run on the session's model, Opus) | 32 |
| Haiku | 11 |
| Unclassified | 6 |

The counts come from the `Measurements:` lines added in each repository's
history. jslib's records did not match the pattern.

### Why Opus still dominates (2026-11-25 to 12-03)

- Tokens: Opus subagents 61%, Opus main sessions 23%, Sonnet subagents 16%,
  Haiku under 1%.
- Opus subagents by type: `general-purpose` 96% (implementers, reviewers and
  fixers), forks 4%.
- Opus subagents by keywords in their descriptions (approximate):
  implementers 60%, reviews 25%, fixes 8%, forks and lookups 7%.
- Every item's review runs on Opus, and so does every fix of a blocking or
  major finding. Sonnet items often have one major finding, so an Opus fixer
  follows.
- The 48 Opus implementers carry recorded reasons that match the rules:
  bugs, performance work, a chain with an item that needs Opus, foundation
  work, library behavior still to verify, and design details left open by
  the brief. No item was found on Opus without a reason, apart from a few
  trading-lab group records that state none.
- Opus items are the large ones, so they weigh more in tokens than in item
  count.

## Conclusion

Haiku was moved to contained items deliberately, after measurement showed
that its failures on larger items cost more in Opus repairs than they
saved. Sonnet now runs more items than any other model, but Opus remains
most of the tokens because it runs the large items, every review, the major
fixes, the forks and the main sessions.

The main lever left is the one backlog 90.16 named: settle design details
before queuing, so fewer items need Opus. Running reviews of contained items
on a cheaper model would also cut tokens, but it changes an agreed rule, so
it needs the user's decision and its own measurement.

## Limits

- The split of Opus subagents into kinds of work uses description keywords
  and is approximate.
- Sonnet's measured comparison with Haiku rests on 10 items from two days
  (backlog 90.17).
- Whether each "design details left open" item could have been settled
  first was not judged item by item.

## Reviews (follow-up, 2026-12-04)

Counting only review agents (not fixers or features named "review"),
2026-11-25 to 12-03:

- 439 reviews used 614M tokens, about 15% of Opus subagent tokens. All but
  two ran on Opus. The median review used about 590K tokens and the 90th
  percentile 3.8M.
- 25 reviews over 5M tokens used 32% of review tokens.
- 114 re-reviews after a fix used 22% of review tokens.

This corrects the earlier keyword split's 25% for reviews, which also
counted fix agents.

Decided by the user: size reviews to the change and drop whole-branch
reviews of commits already reviewed one by one; re-review only fixes of
blocking or major findings; trial Sonnet reviews of Haiku-implemented
items, measured against an Opus review. Sonnet reviews of Sonnet items were
rejected. These go to the skills repository's `queue-work` by handoff.
