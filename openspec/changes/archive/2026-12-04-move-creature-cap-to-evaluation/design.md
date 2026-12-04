# Design

## Context

`Encounters::RulePicker.creature_cap(party_size)` defines the cap and is the only place it is enforced. `Encounters::LineupEvaluation.call(entries:, budget:)` knows nothing about party size. `Encounters::Generator` is the only production caller of evaluation. Tests call it directly in `lineup_evaluation_test.rb`, `boat_acceptance_test.rb`, and `rule_picker_property_test.rb`. See proposal.md for why the cap has to move.

## Goals / Non-Goals

**Goals:**
- One definition of the cap, owned by validation, used by every picker.
- Count feedback a model can act on, in the same shape as the XP feedback.

**Non-Goals:**
- Changing the cap's values, or the rules picker's fill behavior. v1 output stays identical.
- Checking that IDs came from a search shortlist or the DM's terrains. That depends on the request and belongs to the model picker's tool binding (the `add-model-picker` change).

## Decisions

**The cap lives in `LineupEvaluation` as `creature_cap(party_size)`.** `RulePicker` calls it instead of defining its own. `RulePicker::MIN_CREATURES` and `MAX_CREATURES` move with it. *Alternative:* a separate `Encounters::CreatureCap` module next to `XpBudget`. That's a fine home too, but validation is the authority that has to enforce the rule, and keeping it there avoids a third file for one line of arithmetic.

**`party_size:` is a required keyword.** *Alternative:* optional with `nil` meaning no cap. Rejected: a caller that forgets it would silently skip the check, which is the gap this change closes. With a required keyword, an omission raises `ArgumentError` immediately.

**Count only resolved entries with valid quantities,** the same set that `total_xp` sums. An unknown ID with quantity 30 already produces `unknown_id`. Also counting it would add a misleading second problem and hide the real one.

**`Result` gains `creature_count` and `max_creatures`, and `to_h` includes them.** `remaining_xp` tells a picker its XP headroom. These fields tell it its count headroom, which the v2 `evaluate_lineup` tool returns as-is.

**Problem order:** `too_many_creatures` is appended after `over_budget`, so the existing problem order (and the tests that assert it) does not change.

## Risks / Trade-offs

- [Callers miss the new keyword] → It is required, so every call site fails loudly until updated. There are four call sites, all listed in proposal.md.
- [Property test becomes partly redundant] → Keep its cap assertion. It still documents the picker's own guarantee, and it costs nothing.
