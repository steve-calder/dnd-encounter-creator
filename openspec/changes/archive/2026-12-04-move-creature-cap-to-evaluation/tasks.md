# Tasks

## 1. Cap in validation

- [x] 1.1 Add `LineupEvaluation.creature_cap(party_size)` (2 × party size, clamped to 2..12) and move the min/max constants from `RulePicker`; verify with unit tests for party sizes 1, 3, and 10
- [x] 1.2 Make `party_size:` a required keyword on `LineupEvaluation.call`, count creatures over resolved entries with valid quantities, and append a `too_many_creatures` problem after `over_budget`; verify with tests for over the cap, exactly at the cap, unknown IDs not counted, and count plus budget problems together (spec scenarios)
- [x] 1.3 Add `creature_count` and `max_creatures` to `Result` and `to_h`; verify with a test asserting the `to_h` keys and values for the Giant Shark plus 9 Acolytes lineup at party size 5
- [x] 1.4 Update the existing calls in `lineup_evaluation_test.rb` and `boat_acceptance_test.rb` to pass `party_size:`; verify both files pass

## 2. Callers use the shared rule

- [x] 2.1 Change `RulePicker` to use `LineupEvaluation.creature_cap` and remove its own; verify `rule_picker_test.rb` passes, with its cap assertions pointed at the shared rule
- [x] 2.2 Pass the request's party size from `Generator` to validation, and the property test's party size to its evaluation call; verify `rule_picker_property_test.rb` and the generator tests pass and the boat acceptance run (`bin/rails encounters:generate LEVELS="5 5 5" DIFFICULTY=moderate SCENE="..."`) prints the same lineups as before

## 3. Docs and checks

- [x] 3.1 Update the Validate step in `DND_ENCOUNTER_CREATOR_DESIGN.md` to list `too_many_creatures` and state that validation enforces the creature cap; verify the code list matches `LineupEvaluation`
- [x] 3.2 Run `bin/rubocop` and `bin/rails test`; verify both pass with no new offenses

## Workflow follow-up

- Archive this change before starting `add-model-picker` implementation, which depends on it.
