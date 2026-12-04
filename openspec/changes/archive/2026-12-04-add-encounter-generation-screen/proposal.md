# Proposal

## Why

Every piece of the generation flow exists except the one a DM actually uses.
The XP budget, vector search, lineup validation, and stat blocks are built and
tested, but the only UI is the monster catalog. A DM cannot enter a party and a
scene and get a lineup back. This is build-order step 4 in the design doc: a
working end-to-end generation screen with a deterministic, rule-based picker
(v1). A later change (step 5) replaces only the picker with a local language
model.

## What Changes

- Add a generation page, which becomes the app's home page. It has a form with
  the party's character levels, a scene description, and a Low / Moderate / High
  difficulty. The monster catalog moves to its own nav link.
- On submit, Rails validates the input, computes the XP budget, and runs vector
  search with the scene text only (capped at the budget). It then picks lineups,
  validates each one, and shows the results on the same page with the form still
  filled in.
- Add a rule-based lineup picker. It deduplicates variants, chooses a lead
  creature, and adds up to two supporting creature types, filling toward the
  budget without exceeding it and keeping the total count proportionate to the
  party. The same input always gives the same lineups.
- Show the best lineup plus up to two alternatives, each built around a
  different lead creature. Each lineup shows its creatures, quantities, source
  books, XP subtotals, total XP against the budget, a note when it spends
  noticeably less than the budget, and a stat block for each distinct creature.
- When no lineup can be built, say so and keep the input. Invalid input,
  unreachable Ollama, and missing or unready search indexes are shown as
  recoverable errors on the form, with the input kept.
- Add an `encounters:generate` rake task that runs the same flow from the
  command line, for the acceptance example against real Ollama.
- **Design doc conflict:** the design doc says the DM "gets one thematically
  appropriate monster lineup". This change shows one primary lineup plus up to
  two alternatives. The design doc is updated to match.

## Capabilities

### New Capabilities

- `encounter-generation`: the generation page and request flow, covering input
  validation, budget and search wiring, revalidation of every lineup, the result
  display, the empty result, and recoverable errors.
- `lineup-picker`: the deterministic rules that turn ranked search candidates
  and a budget into a primary lineup and alternatives. v2 replaces this
  capability's implementation, and the generation flow around it does not
  change.

### Modified Capabilities

None. The catalog pages keep their behavior. Only the home page route changes,
and no existing requirement specifies it.

## Impact

- New: `EncountersController` and views, a form object for the request, an
  `Encounters::Generator` service that orchestrates the flow, an
  `Encounters::RulePicker` service, the `encounters:generate` rake task,
  styles, and tests.
- Changed: `config/routes.rb` (the root moves to the generation page), the nav
  in the layout, the "root shows the catalog" controller test, the design doc's
  scope and acceptance sections, and the README.
- Uses the existing `Encounters::XpBudget`, `Catalog::MonsterSearch`,
  `Encounters::LineupEvaluation`, and the stat block partial unchanged. No new
  dependencies. No data or index changes.
- Generation needs MongoDB with search indexes and Ollama running, the same as
  the existing search tasks. Tests stub the search, so they don't need Ollama.
