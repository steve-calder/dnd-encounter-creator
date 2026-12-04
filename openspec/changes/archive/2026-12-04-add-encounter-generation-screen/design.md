# Design

## Context

These services exist and are tested: `Encounters::XpBudget.for(levels:,
difficulty:)` (raises `InvalidParty` or `InvalidDifficulty`),
`Catalog::MonsterSearch.vector(query:, max_xp:, limit:)` (returns ranked
`Candidate` structs and raises `Ollama::Error` or `Catalog::SearchUnavailable`),
and `Encounters::LineupEvaluation.call(entries:, budget:)`. The stat block partial
`monsters/_stat_block` renders a `Monster`. The only controller is
`MonstersController`, and the root route points at the catalog. There are no
system tests yet. The test suite uses minitest 6.1, which has no
`minitest/mock`, so anything a test needs to replace must be injected. See
proposal.md for motivation.

## Goals / Non-Goals

**Goals:**

- A working end-to-end flow on one page, with no JavaScript required.
- A picker behind a narrow interface (ranked candidates, budget, and party size
  in; proposed lineups out) that v2 can replace without touching the form, the
  validation, or the result view.
- Every service failure is shown on the form and the input is kept.

**Non-Goals:**

- Saving encounters, user accounts, or history. A request lives in its URL.
- A thematic explanation of fit (v2).
- Per-character class or role inputs. Classes and objectives belong in the scene
  text.
- Tuning search quality. The search service is used as is.

## Decisions

### 1. One GET page, with the request in the URL

`root "encounters#show"` and `resource :encounter, only: :show`. With no
parameters, the action renders the empty form. With parameters (`levels`,
`difficulty`, `scene`), it generates and renders the same form, filled in, above
the results. Because the picker is deterministic and generation only reads data,
GET is appropriate: reloading, the back button, and sharing a URL all repeat the
request. Invalid input renders with status 422. Search or model failures render
with status 503. In both cases the form is filled in.

*Alternative:* POST with a redirect, or saving the encounter. Either needs
storage or session state for a result that can simply be recomputed.

### 2. Levels as one text field

The party is a single text field: `5, 5, 5`, with commas or spaces as
separators. This handles mixed-level parties, needs no JavaScript, and reads
well in the URL. `Encounters::Request` (`ActiveModel::Model`) parses it into an
array of integers and validates: 1–10 characters, each a whole number from 1 to
20, a scene of 1–1,000 characters after stripping, and a difficulty that
`XpBudget` accepts. It reports problems with ActiveModel errors so the form can
show them inline. An entry such as `5.5` or `five` is reported as an invalid
level and is never rounded. The 10-character cap is a UI guard only:
`XpBudget` has no limit.

*Alternative:* a repeating row per character with add and remove buttons
(Stimulus). It's nicer for entering classes later, but that's out of scope, and
it complicates the GET URL.

### 3. `Encounters::Generator` orchestrates. Controller and rake task share it

`Generator.call(request)` returns a `Result` with `budget`, `candidates`, and
`lineups`. Each lineup carries its lead ID, ordered entries (record, quantity,
role), the `LineupEvaluation::Result`, and its spend ratio. The steps:

1. `budget = XpBudget.for(levels:, difficulty:)`
2. `candidates = search.call(query: request.scene, max_xp: budget)`. The default
   search is `MonsterSearch.vector(..., limit: 25)`, the service's maximum, which
   gives the picker enough leads and supports to choose from.
3. `proposals = picker.call(candidates:, budget:, party_size:)`. The default
   picker is `Encounters::RulePicker`.
4. Evaluate each proposal with `LineupEvaluation`. Drop any that fail and log a
   warning naming the problem codes. A failure here is a picker bug, and the
   picker tests guard against it.
5. Load the `Monster` records for every ID in the surviving lineups with one
   `Monster.in(_id:)` query, for the stat blocks.

`Ollama::Error` and `Catalog::SearchUnavailable` propagate. The controller and
the rake task rescue them and turn them into a recoverable error message.

**Test seam:** `Generator.new(search:, picker:)` takes injected callables. The
controller builds it through `Encounters::Generator.default`, which tests can
swap out for one that uses a stub search. A small helper restores the default in
`teardown`. Parallel test workers are separate processes, so the swap stays local
to one worker.

### 4. `Encounters::RulePicker`: pure, and constants instead of magic numbers

Its input is ranked candidates (anything that responds to `id`, `name`, and
`xp`), a budget, and a party size. It does no I/O. Its output is an ordered list
of proposals: the primary first, then up to two alternatives. Each proposal has
`lead_id` and `entries` as `[{ "id", "quantity", "role" }]`, the same entry
shape that `LineupEvaluation` accepts.

| Constant | Value | Meaning |
| --- | --- | --- |
| `LEAD_SHARE` | 0.25 | Minimum XP as a share of the budget for a lead |
| `MAX_SUPPORTS` | 2 | Supporting creature types per lineup |
| `MAX_LEADS` | 6 | Leads to build lineups for |
| `PRIMARY_SPEND` | 0.75 | Spend that makes a lineup eligible to be primary, and the shortfall-note threshold |
| `ALTERNATIVE_SPEND` | 0.50 | Minimum spend for an alternative |
| `MAX_ALTERNATIVES` | 2 | |
| count cap | `(2 × party size).clamp(2, 12)` | Total creatures per lineup |

The algorithm, as given in the `lineup-picker` spec: deduplicate variants by
lowercased name, keeping the first by rank. Choose leads (XP ≥ 25% of the
budget, in rank order, up to 6). For each lead, choose supports (the first two
remaining candidates by rank with XP no greater than the lead's and no greater
than the budget left after it), then add copies one at a time, alternating
between supports while a copy fits. With no supports, copies of the lead fill
instead. Drop supports left with no copies. With no lead, the top candidate
becomes the lead and joins the alternating fill, and there are no alternatives.
To choose the primary and alternatives, take the first lineup with at least 75%
spend (else the highest spend, with ties going to the higher rank), then the
other lineups in lead order with at least 50% spend. A lineup that has the same
set of IDs and quantities as an earlier one is skipped.

Ranking stays thematic: leads and supports always come from the highest-ranked
candidates, so the picker never trades theme for a fuller budget. The spend
thresholds only decide which of the thematic lineups to show first.

*Alternatives considered:* a knapsack-style optimizer for the closest fit to the
budget. It would spend the budget better, but it picks low-ranked filler to hit
exact totals and is harder to explain. Filling by rank alone gives no clear lead.

### 5. Result view

Each lineup is a section with its lead creature in the heading ("Recommended:
Killer Whale lineup", "Alternative: Water Elemental lineup"). It contains a
table of creatures (name linked to the catalog page, quantity, source book, XP
each, subtotal, and lead marker), then "Total 2,050 / 2,250 XP" and, when spend
is under 75%, "1,250 XP of the budget unused." Stat blocks use the existing
partial, one per distinct record, inside `<details>`, which is open for the
recommended lineup and closed for the alternatives. A closed `<details>`
"Matching creatures" lists the search candidates with their scores, so a DM can
see what the picker chose from. A new `encounters.css` reuses the catalog's
existing variables and table styles.

### 6. Errors

| Cause | Status | Message (form kept) |
| --- | --- | --- |
| Invalid input | 422 | Inline field errors |
| `Ollama::Error` | 503 | "Couldn't reach the embedding model: <service message>. Start Ollama and try again." |
| `SearchUnavailable` | 503 | The service message, which already names the fix (for example, run `catalog:search_indexes` or wait for the build) |
| No lineups | 200 | "No lineup fits this scene within N XP. Try a broader scene or a higher difficulty." |

### 7. Rake task

`bin/rails encounters:generate LEVELS="5 5 5" DIFFICULTY=moderate SCENE="..."`.
It uses environment variables instead of rake arguments, because rake splits
arguments on commas, which appear in both levels and scene text. It builds the
same `Encounters::Request`, prints validation errors and aborts when the input is
invalid, and otherwise prints the budget and each lineup with its creatures,
quantities, and totals. It rescues the same service errors with `abort`.

## Risks / Trade-offs

- [Picker rules are heuristics, so some lineups will be odd, such as two Sea
  Hags beside a Killer Whale] → Alternatives give the DM a choice, the rules are
  isolated constants, and v2 replaces the picker.
- [Search ranking noise, such as Bandit Captain for a sea scene, can reach the
  lineup as a support] → Supports come from the top of the ranking, and the
  scene-only query limits drift. Retrieval quality is tracked separately with
  `catalog:compare_search`.
- [The root URL changes from the catalog to the generator] → The catalog stays
  in the nav at `/monsters`. Update the controller test that asserts the root.
- [GET with a 1,000-character scene makes long URLs] → Well within browser and
  Puma limits. Accepted.
- [Every request embeds the scene with Ollama, which takes about 100 ms locally]
  → Accepted. No caching in v1.

## Migration Plan

No data migration. Deploy is the code change. The new home page needs the
catalog imported and embedded, and the search indexes ready. Otherwise it shows
the recoverable errors above, which name the task to run. Roll back by reverting.

## Open Questions

- Whether the 25% lead share and 75% primary spend thresholds feel right in
  practice. They are constants, so they can be tuned after trying real scenes
  without changing the specs' structure. The spec scenarios pin the current
  values.
