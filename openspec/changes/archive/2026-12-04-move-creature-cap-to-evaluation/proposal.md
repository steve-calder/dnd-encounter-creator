# Proposal

## Why

The creature-count cap (twice the party size, minimum 2, maximum 12) is enforced only inside the rules picker, so lineup validation accepts any number of creatures. The v1 picker stays safe only because it limits itself. The planned model picker (v2) will not, and the project rule is that no picker's output is trusted without validation. Moving the cap into validation also gives every picker, and the v2 `evaluate_lineup` tool, one shared rule instead of a copy.

## What Changes

- Lineup validation takes the party size and rejects a lineup with more creatures than the cap, using a new stable problem code, `too_many_creatures`, whose message states the count and the cap.
- Validation reports the lineup's creature count and the cap alongside total and remaining XP, so a picker can see its count headroom as well as its XP headroom.
- The cap rule (2 × party size, clamped to 2..12) is defined once, with validation. The rules picker uses that shared rule instead of its own.
- **BREAKING** (internal API): every caller of lineup validation must pass the party size. There is no default, so no caller can skip the cap by omission.
- The design doc's Validate step lists the new code and the cap.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `lineup-evaluation`: adds the creature-count cap requirement, reports creature count and cap in totals, and lists the new problem code in machine-readable feedback.
- `lineup-picker`: the budget ceiling and count cap requirement refers to the shared cap rule instead of defining it.

## Impact

- `app/services/encounters/lineup_evaluation.rb`: new `party_size:` keyword, cap rule, count check, and `to_h` fields.
- `app/services/encounters/rule_picker.rb`: uses the shared cap rule.
- `app/services/encounters/generator.rb`: passes the request's party size to validation.
- Tests: `lineup_evaluation_test.rb`, `boat_acceptance_test.rb`, `rule_picker_test.rb`, and `rule_picker_property_test.rb` update their calls.
- `DND_ENCOUNTER_CREATOR_DESIGN.md`: Validate step (problem codes and cap).
- No user-visible change: the rules picker already respects the cap, so v1 results do not change.
