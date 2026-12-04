# Tasks

## 1. Rule-based picker

- [x] 1.1 Implement `Encounters::RulePicker.call(candidates:, budget:, party_size:)` as a pure service with the constants and algorithm in design §4 (variant dedupe, leads, supports, alternating fill, lead copies when there are no supports, the fallback lead, the count cap, primary and alternative selection, and skipping duplicate lineups). Verify with `test/services/encounters/rule_picker_test.rb` covering every `lineup-picker` scenario with plain structs: the boat example's Killer Whale lineup (1 Killer Whale, 2 Sea Hags, 1 Merrow = 2,050) and Water Elemental lineup (+1 Sea Hag = 2,250), weak candidates as non-leads, 3 Killer Whales as lead alone, the count cap, the fallback with no alternatives, Ape variants collapsed, an empty input, and determinism.
- [x] 1.2 Add a property-style test: across a grid of budgets (Low, Moderate, and High for party levels 1–20 and sizes 1–6) and a fixed candidate list drawn from fixture XP values, every proposal stays within the budget and count cap, has one variant per creature, and passes `LineupEvaluation` against imported fixture records. Verify that the test passes.

## 2. Request and generator

- [x] 2.1 Add `Encounters::Request` (`ActiveModel::Model`) per design §2: parse `levels` (commas or spaces), and validate 1–10 levels, each an integer from 1 to 20 (no rounding), a stripped scene of 1–1,000 characters, and the difficulty. Verify with `test/services/encounters/request_test.rb`: "5, 5, 5" parses to `[5, 5, 5]`, and "5 21", "5.5", "five", an empty party, 11 levels, a blank scene, a 1,001-character scene, and "Deadly" each produce an error on the right attribute.
- [x] 2.2 Implement `Encounters::Generator` per design §3 (injected `search:` and `picker:`, `Generator.default`, evaluation and dropping invalid proposals with a log warning, one `Monster.in` load, and a `Result` with `budget`, `candidates`, and `lineups` carrying spend ratios). Add a test helper that swaps `Generator.default` and restores it in teardown. Verify with `test/services/encounters/generator_test.rb` against imported fixtures and a stub search: the search receives the scene text and `max_xp: 2250` for "5, 5, 5" Moderate; a stub picker returning an over-budget proposal has it dropped while valid ones remain; no candidates gives no lineups; `Ollama::Error` and `SearchUnavailable` propagate.

## 3. Generation page

- [x] 3.1 Add `EncountersController#show`, `resource :encounter, only: :show`, and `root "encounters#show"`. Add an "Encounter generator" link to the layout nav, and update the "root shows the catalog" test to target `monsters_path`. Verify that `bin/rails routes` shows the root and the encounter route and that the monsters controller tests pass.
- [x] 3.2 Build the form view: a levels text field with a hint ("One level per character, e.g. 5, 5, 5"), a scene textarea, and difficulty radio buttons (Moderate by default), using GET, with inline errors. Verify with `test/controllers/encounters_controller_test.rb`: the empty root renders the form with Moderate checked and a catalog link; invalid levels return 422 with the error and the submitted values kept.
- [x] 3.3 Build the result view per design §5: recommended and alternative sections, a creature table with a lead marker and catalog links, total against budget, the unused-budget note under 75%, stat blocks in `<details>` (open for the recommended lineup), and a "Matching creatures" disclosure. Add `encounters.css`. Verify with controller tests that use a stub search over imported fixtures: a 2,250 XP budget is shown; the recommended lineup comes first with its creatures, quantities, and totals; one stat block per distinct creature; the unused-budget note appears for a low-spend lineup; the same URL twice gives identical lineup HTML.
- [x] 3.4 Handle errors per design §6. Verify with controller tests: a stub search raising `Ollama::Error` gives 503 with the model-service message and the form filled in; `SearchUnavailable` gives 503 with its message; no candidates gives 200 with the no-lineup message and the input kept; no lineup section appears in any of these.

## 4. Command line and docs

- [x] 4.1 Add `encounters:generate` (environment variables `LEVELS`, `DIFFICULTY`, and `SCENE`) per design §7. Verify by hand against local Ollama: the boat acceptance scene with `LEVELS="5 5 5" DIFFICULTY=moderate` prints a 2,250 XP budget and at least one valid sea-creature lineup; `LEVELS="5 21"` aborts naming level 21; `OLLAMA_URL=http://localhost:1` aborts with the model-service message.
- [x] 4.2 Update the design doc: the scope says one recommended lineup plus up to two alternatives; record the v1 picker's rules and constants under the generation flow; and add the acceptance run's actual lineups. Update the README with the generation page, the new rake task, and what generation needs running. Verify by reading both against the implemented behavior.

## 5. End-to-end check

- [x] 5.1 Run `bin/rubocop` and `bin/rails test`. Verify there are no offenses and no failures.
- [x] 5.2 Run the app (`bin/dev`) against the embedded dev catalog. Submit the boat acceptance example (5, 5, 5; Moderate) and a forest ambush and a crypt scene at Low and High. Confirm the lineups are thematic, within budget, and render stat blocks. Stop Ollama and confirm the recoverable error with the form kept. Record the observed lineups in the design doc (4.2).

## Workflow follow-up

- Review the picker thresholds after trying real scenes (design Open Questions).
- Archive the change after implementation and review. This creates the `encounter-generation` and `lineup-picker` main specs.
