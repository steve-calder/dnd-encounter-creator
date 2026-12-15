# Proposal

## Why

The v1 rules picker treats search rank as meaning, but vector scores sit within about 0.09 of each other. So noise leads alternatives (Will-o'-Wisp and Winter Wolf in a forest ambush, the Roper in a sea scene), party words pull in off-theme creatures (Bandit Captain), and lineups ignore whether creatures can reach the party or suit the encounter's objective. This is build step 5 in the design doc: a local Ollama model replaces the picker, judges thematic fit, runs its own searches, and explains its choices, while Rails stays the only authority on XP, IDs, eligibility, and creature count.

## What Changes

- A model picker proposes up to three lineups (a recommended one and up to two alternatives, each with a different lead) from the scene, the party, the budget, and the scene's search shortlist, each with a short explanation of its thematic fit.
- The model can call two in-process tools: `search_monsters` (its own semantic queries, capped at the budget and limited to the DM's terrains) and `evaluate_lineup` (lineup validation bound to the request's budget and party size).
- A lineup may use only creatures the model was actually shown (the shortlist plus its own search results). Anything else is rejected and reported back to the model.
- Invalid proposals are returned to the model with validation feedback for a bounded number of repair rounds. The whole exchange is bounded by a turn limit and a wall-clock deadline.
- Whole-page fallback: when the model produces no valid lineup, errors, or runs out of time, the rules picker produces the page, and the page (and rake task) says so in one line with the reason. Model and rules lineups never mix on one page.
- The result page shows each model lineup's explanation.
- The picker receives the validated generation request (scene, terrains, party, difficulty) instead of only the party size.
- A comparison task runs both pickers on fixed scenes and prints their lineups, explanations, and rejected candidates side by side.
- The build proceeds in stages, each comparable against v1: one-shot JSON, then Rails-driven repair, then model-driven evaluation, then model-driven search. A spike first checks whether the chosen model handles structured output and a multi-turn tool loop.
- Reproducibility is relaxed for model lineups: requests use a fixed seed and temperature 0 but are not guaranteed to match run to run.

Depends on `move-creature-cap-to-evaluation` (validation must enforce the creature cap before an untrusted picker is added).

## Capabilities

### New Capabilities

- `model-picker`: proposing validated, explained lineups with a local language model, including its tools, their bindings to the request, repair rounds, bounds, and the comparison task.

### Modified Capabilities

- `encounter-generation`: adds the rules fallback with a visible note, shows model explanations, prints both in the command-line output, and relaxes reproducibility for model lineups.

## Impact

- New: the model picker, the fallback wrapper, the tool bindings, and a chat method on the Ollama client (`/api/chat` with structured output and tools). No new gems.
- `app/services/encounters/generator.rb`: passes the request to the picker, and carries lineup source, explanation, and fallback reason in its result.
- `app/services/encounters/rule_picker.rb`: accepts the request and reads only the party size from it.
- Controller, result view, and `lib/tasks/encounters.rake`: render the note and explanations. New `encounters:compare_pickers` task.
- Config: a generation model name and picker bounds via env vars.
- Runtime: generation takes seconds to tens of seconds instead of milliseconds, so the form needs a waiting state.
- `DND_ENCOUNTER_CREATOR_DESIGN.md`: Pick step (v2), tools table, fallback, and the explanation on the result page.
