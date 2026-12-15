# Tasks

## 1. Spike gate (no repo code)

- [x] 1.1 In the scratchpad, call `gemma4:26b` via `/api/chat` with the boat shortlist and the lineup JSON schema; verify by recording schema validity, the leads and rejections chosen, and latency over 3 runs in design.md's spike notes
- [x] 1.2 In the scratchpad, run a tool loop with stub `search_monsters` and `evaluate_lineup` tools, and test whether `format` and `tools` work in one request; verify by recording in design.md whether the model calls tools, reads results, stops within 6 turns, and which way the loop ends (final JSON or `submit_lineup`)
- [x] 1.3 Apply the gate: if the tool loop failed, revise the `model-picker` spec to drop the tool requirements and mark groups 8 and 9 out of scope; if `submit_lineup` is needed, add it to design.md's tool bindings; set the default bounds from the spike timings; verify `openspec validate add-model-picker --strict` passes

## 2. Picker seam

- [x] 2.1 Change the picker interface to `call(request:, candidates:, budget:)`, with `RulePicker` reading only `request.party_size`; verify the rule picker, property, and generator tests pass with updated calls and v1 boat output is unchanged
- [x] 2.2 Add `source` and `explanation` to proposals and `Generator::Lineup`, and `fallback_reason` to `Generator::Result`; verify with generator tests that rules lineups have `source: "rules"` and no explanation

## 3. Ollama chat

- [x] 3.1 Add `Ollama::Client#chat(model:, messages:, tools:, format:, think:, options:, timeout:)` on `/api/chat`, with the same error handling as `embed`; verify with client tests stubbing HTTP for success, HTTP error, unreachable host, invalid JSON, and timeout
- [x] 3.2 Add `GENERATION_MODEL` (default `gemma4:26b`), `GENERATION_SEED`, and bound settings to configuration, read from env; verify with a config test of defaults and overrides, and document the env vars in README

## 4. Model picker, one shot (C0)

- [x] 4.1 Build the model picker's prompt from the request, budget, cap, and shortlist rows (rank order, no scores, no stat blocks) with temperature 0 and the seed; verify with a test using a scripted fake client that asserts the messages and options sent for the boat request
- [x] 4.2 Parse the structured response into up to three proposals (distinct leads, `lead_id`, explanation) plus the rejected list, and drop malformed lineups; verify with fake-client tests for valid, malformed, duplicate-lead, and over-three responses
- [x] 4.3 Enforce the allowed-ID set with an `unoffered_id` problem, and validate each proposal with `LineupEvaluation`, returning only valid ones; verify with tests for a remembered catalog ID and a valid lineup
- [x] 4.4 Log rejected candidates and dropped lineups with their problem codes; verify with a test asserting the log lines

## 5. Fallback and display

- [x] 5.1 Add `FallbackPicker` (model, then rules on `[]`, `Ollama::Error`, turn limit, or deadline, with a reason) and make it the default in `Generator.default`; verify with tests for each fallback reason, for model success adding no rules lineups, and for an embedding `Ollama::Error` still reaching the caller
- [x] 5.2 Show each model lineup's explanation and the one-line fallback note on the result page; verify with integration tests for the model-success and deadline-fallback scenarios
- [x] 5.3 Print explanations and the fallback note in `encounters:generate`; verify with a rake task test for the fallback-from-command-line scenario
- [x] 5.4 Add a "Generating..." waiting state to the submit button with `data-turbo-submits-with`; verify with a system test asserting the attribute and that the form still submits

## 6. Repair rounds and deadline (C1)

- [x] 6.1 Send `LineupEvaluation::Result#to_h` plus `unoffered_id` problems back for invalid lineups, for up to the configured repair rounds, and drop lineups still invalid; verify with fake-client tests for the over-budget-repaired and repairs-exhausted scenarios
- [x] 6.2 Enforce the overall deadline between calls, and lower each call's timeout to the remaining time; verify with an injected-clock test that the run stops and reports the deadline reason

## 7. Comparison task

- [x] 7.1 Add `encounters:compare_pickers`, running both pickers on the boat, forest ambush, crypt, frozen pass, and sea-with-tentacles scenes and printing lineups, totals, explanations, rejected candidates, and fallbacks; verify with a task test using fakes, then run it against the real model and paste a summary into design.md
- [x] 7.2 Add the command to CLAUDE.md's command list and README; verify the documented command runs as written

## 8. Model-driven evaluation (D1)

- [ ] 8.1 Expose `evaluate_lineup` as a tool bound to the request's budget and party size (ignoring other arguments), returning the evaluation payload with `unoffered_id`; verify with tests for a model-supplied budget being ignored and the payload shape
- [ ] 8.2 Run the tool loop with a turn limit, ending with a finalize request (`format`, no tools) when the model stops calling tools, then Rails repair rounds for lineups that still fail; verify with fake-client tests for a normal tool-then-answer run and the turn-limit scenario
- [ ] 8.3 Rerun `encounters:compare_pickers` against the real model; verify by recording the C1 vs D1 difference in design.md

## 9. Model-driven search (D2)

- [ ] 9.1 Expose `search_monsters` as a tool: `max_xp` clamped to the budget, the request's terrains applied, a fixed limit, and results added to the allowed-ID set; verify with tests for the over-budget clamp, the terrain filter, and a searched creature accepted as offered
- [ ] 9.2 Rerun `encounters:compare_pickers` against the real model; verify by recording the D1 vs D2 difference in design.md

## 10. Design doc and integration

- [ ] 10.1 Update `DND_ENCOUNTER_CREATOR_DESIGN.md`: the v2 Pick step as built, the tools table (two tools, finalize request), the allowed-ID rule, fallback with note, explanations on the result page, relaxed reproducibility, and step 5's outcome; verify it agrees with the archived specs
- [ ] 10.2 Run `bin/ci`; verify rubocop, audits, brakeman, and tests pass
- [ ] 10.3 Run the boat acceptance scene end to end in the browser with the model, and again with the model stopped; verify a model lineup with an explanation in the first run and rules lineups with the fallback note in the second

## Workflow follow-up

- Start only after `move-creature-cap-to-evaluation` is implemented and archived.
- Archive this change after review.
