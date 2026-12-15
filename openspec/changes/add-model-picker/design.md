# Design

## Context

`Encounters::Generator` runs budget, then search, then `picker.call(candidates:, budget:, party_size:)`, then `LineupEvaluation` on every proposal, then it loads records. The picker is injected, and `RulePicker` is the default. Search embeds the scene through `Ollama::Client#embed` *before* the picker runs. `Ollama::Error` and `Catalog::SearchUnavailable` propagate to the controller and rake task, which show them as recoverable errors. `Ollama::Client` has only `embed`, with a 120 s read timeout per request. `gemma4:26b` is pulled on the development machine, but its tool-calling ability is unverified. This change assumes `move-creature-cap-to-evaluation` has landed, so validation enforces the creature cap and returns `creature_count` and `max_creatures`.

## Goals / Non-Goals

**Goals:**
- Each build stage is a working picker that can be compared against v1, so the project can stop at any stage the model can't handle.
- The model can't do worse than its seed context allows, and can never get an unvalidated lineup onto the page.
- One code path for the page, the rake task, the comparison task, and the model's tools.

**Non-Goals:**
- Streaming partial results to the page, or background jobs. The request stays synchronous, with a waiting state.
- Choosing among several generation models, or supporting hosted APIs.
- Showing rejected candidates on the page. They go to logs and the comparison task.
- Tactics or behavior notes beyond thematic fit.

## Decisions

### Build in stages: C0, C1, D1, D2

```
 C0 one-shot JSON -> C1 + Rails-driven repair -> D1 + evaluate_lineup tool -> D2 + search_monsters tool
```

Each stage runs through the same picker interface and the same comparison task. The specs describe the D2 end state. *Alternative:* build the full tool loop directly, as the design doc's step 5 reads. Rejected because judgment (C) and tool use (D) can fail independently on a local model, and staging shows which one failed.

**D is a superset of C.** D's first message is C's prompt, with the shortlist included. A model that never calls a tool still produces C-quality output.

### Spike gate before C0

Two throwaway scripts (in the scratchpad, not the repo) run `gemma4:26b` on the boat shortlist:
1. Structured output: schema-valid JSON, sensible leads and rejections, and latency.
2. Tool loop: does it call tools, read their results, and stop within about 6 turns? Does Ollama accept `format` and `tools` in the same request?

The outcome decides two things before later tasks start. If (2) fails, the project ships C1, and the `model-picker` spec's tool requirements are revised before D1 is built. If (2) passes but `format` can't be combined with `tools`, the final answer comes through a third tool, `submit_lineup`, and the design doc's tool table gains it. Otherwise the final answer is the last assistant message as JSON.

#### Spike notes (2026-12-04, `gemma4:26b` on Ollama 0.40.17, 48 GB Apple Silicon, boat shortlist of 25)

**Thinking must be off.** The model thinks by default: 774 thinking tokens just to "say hi in 3 words". With thinking on, one boat request didn't finish within 900 s. With `think: false`, a one-shot answer takes 6.5 to 8 s (about 1,570 prompt tokens and 620 output tokens), and a tool turn takes about 1 s.

**Structured output (C0), 3 runs with temperature 0 and seed 42:**
- All 3 responses matched the schema, and all 3 runs gave the same lineups.
- The judgment is good. Off-theme candidates were rejected with sensible reasons (Bandit Captain, Polar Bear, Harpy), and the explanations reason about boarding and attacking the hull.
- **The arithmetic is unreliable.** Each run had 2 of 3 lineups over budget (Giant Shark plus Killer Whale at 2,500 XP, and Water Elemental plus Sea Hag plus Merrow at 2,700 XP). No ID was invented, and no lineup broke the cap. So validation feedback, through repair (C1) or the tool (D1), is required.

**Tool loop, stub tools, 8-turn limit:**
- `format` and `tools` in the same request: accepted by Ollama, but the model **never calls a tool** and answers directly. One run had 1 of 3 lineups over budget, another had none. These don't combine usefully.
- Tools only, final answer as message JSON: the model called `evaluate_lineup` once per lineup (4 calls), read the results, and stopped after 5 turns (8.4 to 9.5 s). It dropped lineups the tool rejected instead of repairing them. The final answer is wrapped in a ```` ```json ```` fence, which parses once the fence is stripped.
- `submit_lineup` tool: the model evaluated 4 lineups, then ended with empty content and **never called submit**. Unreliable.
- **Finalize turn:** after the model stops calling tools, Rails makes one more request with `format` and no tools ("give the final answer now"). This took 4 turns plus the finalize request, 11.2 s in total, returned schema-valid JSON, and included only the lineups that passed.
- The model never called `search_monsters` on the boat scene, because the shortlist was already good. D2's value has to be shown on other scenes in the comparison task.

**Gate outcome:** the tool loop works, so D stays in scope. The loop ends with a **finalize turn** (`format`, no tools). This is a variant of "final answer as JSON" that guarantees the schema without a third tool, so the design doc's tool table keeps two tools. Every request sets `think: false`. Default bounds: 8 turns (the spike used 4 or 5), a 60 s deadline (the spike took about 11 s, leaving room for loading the model cold), and 2 repair rounds.

#### Comparison results: C1 (2026-12-04, `bin/rails encounters:compare_pickers`, 48.8 s for 5 scenes)

The model is at the C1 stage here: one structured request, plus Rails-driven repair rounds.

| Scene | Rules picker | Model picker (C1) | Model time |
| --- | --- | --- | --- |
| Boat, Moderate 2,250 | Killer Whale + 2 Sea Hags + Merrow (2,050); Water Elemental + Sea Hag; Giant Shark + Sea Hag | Giant Shark + 4 Reef Sharks (2,200); Water Elemental + Merrow (2,250); Sea Hag + 2 Merrow + 2 Sahuagin (1,550). Rejected Bandit Captain, Polar Bear | 13.5 s |
| Forest ambush, High 1,600 | Werewolf / **Winter Wolf** / **Will-o'-Wisp** leads, each with Goblins and Dire Wolves (1,500, 1,500, 1,250) | Werewolf + 4 Goblins + 2 Dire Wolves (1,300); Bugbear + 5 Goblins + 2 Dire Wolves (850). Rejected Winter Wolf, Will-o'-Wisp, Swarm of Wasps; dropped a Worg lineup over the cap | 15.5 s |
| Crypt, High 4,800 | Wraith / Vampire Spawn, each with 3 Ghouls and 2 Ghasts (3,300 each) | Wraith-led mix (2,550); Ghost-led mix (2,500); Vampire Spawn + Mummy + Wight + Ghoul + Ghast (3,850). Rejected Hell Hound, Swarm of Beetles | 7.0 s |
| Frozen pass, Moderate 2,250 | Winter Wolf + 3 Ice Mephits + 2 White Dragon Wyrmlings (1,900); **Manticore**-led; **Hill Giant**-led | Winter Wolf + White Dragon Wyrmling + 3 Ice Mephits (1,450); arctic beasts (1,150); Air Elemental + White Dragon Wyrmling (2,250). Rejected Hill Giant, Manticore | 5.9 s |
| Sea with tentacles, Moderate 2,250 | Giant Shark + 2 Giant Octopus; **Roper** + 2 Giant Octopus; Killer Whale + 3 Giant Octopus + 2 Merrow | Giant Shark + Giant Octopus + 3 Octopus (2,030); Killer Whale + 3 Merrow (2,050); Plesiosaurus + 3 Merrow + 2 Giant Crabs (1,850). Rejected Roper, Harpy, Otyugh | 5.7 s |

**What the model adds:** every off-theme lead the rules picker shows (in bold above, all known v1 limits) is gone, and the model names the reason for each. Its explanations tie each lineup to the scene, for example the merrow as the "smaller kin climbing the hull". Lineups use more varied creatures and match the scene's wording ("wolves and goblins", undead hierarchies).

**What it loses:** it leaves more budget unused, especially at High difficulty. The crypt alternatives use 52 to 80% of the budget where the rules picker uses 69%, and the forest Bugbear lineup uses 53%. Repair can't help, because an under-budget lineup is valid. D1's `evaluate_lineup` reports `remaining_xp` each turn, which may push it to spend more. That's for the D1 comparison to show. Total time per request was 6 to 16 s, well inside the 60 s deadline.

### Picker interface takes the request

`picker.call(request:, candidates:, budget:)`. `RulePicker` reads `request.party_size` only. The model picker reads the scene text, terrains, levels, and difficulty, and builds its tool bindings from the same trusted, validated object. *Alternative:* add `scene_text:` and `terrains:` keywords. Rejected because the signature would grow every time the model needs more context.

Proposals gain `source` (`model` or `rules`) and `explanation` (nil for rules). `Generator::Lineup` and `Result` carry them, and `Result` adds `fallback_reason`.

### Fallback wrapper

`Encounters::FallbackPicker` wraps the model picker and `RulePicker`, and becomes the default picker in `Generator.default`.

```
 ModelPicker.call
   >= 1 proposal          -> use them (source: model)
   [] / Ollama::Error /
   turn limit / deadline  -> RulePicker.call (source: rules) + fallback_reason
```

Because search embeds before the picker runs, any `Ollama::Error` raised inside the picker came from generation. Rescuing it there keeps embedding failures on the existing recoverable-error path with no new error class. The model picker validates during repair. `Generator` still revalidates everything (and if the model's lineups all fail revalidation, which shouldn't happen, the page shows "no lineup" rather than retrying). *Alternative:* fill missing alternatives from rules. Rejected so a page never mixes explained and unexplained lineups.

### One call, three lineups, plus rejections

The response schema is `{ lineups: [ { lead_id, entries: [ { id, quantity } ], explanation } ], rejected: [ { id, reason } ] }`. A lead is marked by `lead_id`, not per-entry roles, so the model can't mark two leads. One call for all three keeps latency close to that of a single lineup. `rejected` costs a few tokens and makes the model's judgment visible in the comparison task and logs.

### Prompt choices

- Shortlist rows in rank order, without similarity scores. Scores are compressed (0.64 to 0.73) and invite over-trusting rank.
- Budget and creature cap stated as numbers. The model is told the evaluation tool (D1+) or Rails (C1) will check its arithmetic.
- Explanation instructions limit it to thematic fit: no mechanics, maps, or initiative.
- `temperature: 0` and a fixed `seed` in `options`.

### Repair feedback is the evaluation payload

C1's repair message to the model is `LineupEvaluation::Result#to_h`, plus any `unoffered_id` problems, as JSON. That is exactly what `evaluate_lineup` returns in D1. So D1 changes who calls evaluation (the model instead of Rails) and nothing else.

### Allowed-ID set in the tool binding

The binding holds a set of IDs offered to the model: the seed shortlist, plus every ID `search_monsters` returns during the run. Any proposed ID outside the set produces an `unoffered_id` problem, both from the tool and in final validation inside the picker. This stays out of `LineupEvaluation` because it depends on the request and the run, not on catalog rules.

### Tool bindings

- `search_monsters(query, max_xp)` calls `Catalog::MonsterSearch.vector` with `max_xp: [ max_xp, budget ].min` (or the budget when omitted), `habitats: request.terrains`, and a fixed limit (10). It returns the same compact rows as the seed.
- `evaluate_lineup(entries)` calls `LineupEvaluation.call(entries:, budget:, party_size:)` with the budget and party size from the request, ignoring any other arguments, and adds `unoffered_id` problems.

### How the loop ends (from the spike)

In D, a request carries either `tools` or `format`, never both: when both are sent, the model ignores the tools. When the model replies without tool calls, Rails sends one **finalize** request with the response schema as `format` and no tools, and parses that reply. *Alternatives:* parse the last message as JSON (works, but it comes wrapped in a code fence and nothing guarantees the schema), or a `submit_lineup` tool (the model didn't call it reliably). C0 and C1 send `format` with no tools from the start, so no finalize request is needed there.

The spike showed that in the loop the model drops lineups the tool rejects instead of fixing them. So Rails-driven repair rounds still apply after the finalize request in D, to any lineup that fails final validation.

### Bounds and configuration

Defaults (from the spike): 8 model turns, a 60 s overall deadline, and 2 repair rounds. All three are env-configurable. The deadline is checked between turns, and the per-request read timeout is lowered to the remaining time. `GENERATION_MODEL` defaults to `gemma4:26b`, the spike candidate, and `GENERATION_SEED` has a fixed default. The Ollama client gains `chat(model:, messages:, tools:, format:, think:, options:, timeout:)` on `/api/chat`. It uses the same stdlib HTTP and error handling as `embed`. The picker always sends `think: false`.

### Waiting state

Generation can take tens of seconds. The form's submit button uses Turbo's `data-turbo-submits-with` to show a "Generating..." label and disable itself. No new JavaScript is needed.

### Testing

The model client sits behind the `chat` method. Tests inject a scripted fake that returns canned assistant messages and tool calls in order. That covers the one-shot result, repair rounds, `unoffered_id`, the search clamp, terrain binding, turn limit, deadline (with an injected clock), and every fallback reason. No test calls real Ollama.

## Risks / Trade-offs

- [The local model is weak at tool loops] → The staged build and spike gate. C1 is a complete, useful stopping point.
- [Latency of tens of seconds per request] → Waiting state, overall deadline, and fallback to rules when the deadline passes.
- [Lineups aren't reproducible] → temperature 0 and a seed. The spec relaxes reproducibility for model lineups only. Rules lineups are unchanged.
- [The model invents IDs or remembers ones it wasn't shown] → `unknown_id` from validation and `unoffered_id` from the binding, with feedback for repair.
- [Explanations drift into mechanics] → Prompt limits. The comparison task shows explanations for review.
- [A silent fallback hides model problems] → The fallback note on the page and in the rake task, a logged reason, and the comparison task reports fallbacks.

## Migration Plan

Without the generation model installed, every request falls back to rules and shows the note, so v1 behavior stays available. Rollback is to set `Generator.default` back to `RulePicker`, a one-line change.

## Open Questions

- Exact prompt wording and the default seed value. Both are tuned with the comparison task and don't change specs or tasks.
- Final bound defaults, set after the spike.
