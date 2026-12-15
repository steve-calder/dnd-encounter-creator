# Spec Delta

## Purpose

Proposes monster lineups with a local language model that judges thematic fit, can search the catalog and check lineups through bounded tools, and explains each lineup. Rails validates everything the model returns and remains the only authority on XP, IDs, eligibility, and creature count.

## ADDED Requirements

### Requirement: Model context
The model SHALL receive the scene text, the party's levels and size, the difficulty, the XP budget, the creature cap, and compact summaries (ID, name, source, size and type, CR, XP, movement, habitats, trait names) of the scene's search shortlist in rank order. It SHALL NOT receive full stat blocks.

#### Scenario: Boat acceptance context
- **WHEN** the model picker runs for three level-5 characters, Moderate, and the boat acceptance scene
- **THEN** the model is told the budget is 2,250 XP and the cap is 6, and receives the shortlist summaries with no stat block text

### Requirement: Proposed lineups
The model picker SHALL return at most three lineups, recommended first, each led by a different creature. Each lineup SHALL mark one lead and SHALL include a short explanation of its thematic fit to the scene.

#### Scenario: Three lineups with distinct leads
- **WHEN** the model returns three valid lineups
- **THEN** each has a different lead and a non-empty explanation, and the first is the recommended lineup

### Requirement: Explanations stay thematic
An explanation SHALL describe why the creatures fit the scene and each other. It SHALL NOT add scene mechanics, maps, initiative, or rules the app does not model.

#### Scenario: Explanation scope
- **WHEN** the model is instructed how to write explanations
- **THEN** the instructions ask for thematic fit only and exclude invented mechanics, maps, and initiative

### Requirement: Search tool bound to the request
The model SHALL be able to search the catalog with its own query. Every search SHALL return only eligible creatures whose XP is at most the budget, SHALL apply the DM's checked terrains, and SHALL return a bounded number of summaries. A maximum XP the model asks for SHALL only lower the cap, never raise it.

#### Scenario: Model asks for more XP than the budget
- **WHEN** the budget is 2,250 and the model searches with a maximum XP of 5,000
- **THEN** the search is capped at 2,250 XP

#### Scenario: Terrains apply to model searches
- **WHEN** the DM checked Underwater and Coastal and the model searches for "tentacled monster"
- **THEN** only underwater, coastal, and any-habitat creatures are returned

### Requirement: Evaluation tool bound to the request
The model SHALL be able to check a lineup and receive its total XP, budget, remaining XP, creature count, creature cap, and validation problems. The budget and party size SHALL come from the request, and the model SHALL NOT be able to change them.

#### Scenario: Model-supplied budget ignored
- **WHEN** the model calls the evaluation tool with extra arguments naming a larger budget
- **THEN** the lineup is evaluated against the request's budget

### Requirement: Only offered creatures
A lineup SHALL use only creatures the model has been shown, either in the shortlist or in its own search results for that request. Any other ID SHALL be reported as a problem with the code `unoffered_id`, even if it exists in the catalog.

#### Scenario: Remembered catalog ID
- **WHEN** the model proposes a valid catalog ID that never appeared in the shortlist or its searches
- **THEN** that lineup is invalid with an `unoffered_id` problem naming the ID

#### Scenario: Creature found by the model's own search
- **WHEN** the model searches, receives a creature, and uses it in a lineup
- **THEN** that creature is accepted as offered

### Requirement: Repair rounds
When a proposed lineup fails validation, the picker SHALL return the validation feedback to the model and ask for a corrected lineup, for at most a configured number of repair rounds. Lineups still invalid after the last round SHALL be dropped.

#### Scenario: Over-budget lineup repaired
- **WHEN** the model first proposes a lineup 250 XP over budget and then corrects it after receiving the over-budget feedback
- **THEN** the corrected lineup is returned

#### Scenario: Repairs exhausted
- **WHEN** a lineup is still invalid after the last repair round
- **THEN** it is dropped and not returned

### Requirement: Bounded exchange
A model picker run SHALL stop after a configured number of model turns or a configured wall-clock deadline, whichever comes first. A run that stops this way without a valid lineup SHALL report that it ran out of time or turns.

#### Scenario: Turn limit reached
- **WHEN** the model keeps calling tools without returning lineups until the turn limit
- **THEN** the run stops and reports that it hit the turn limit

#### Scenario: Deadline reached
- **WHEN** the model has not finished by the deadline
- **THEN** the run stops and reports that it ran out of time

### Requirement: Repeatable requests to the model
Requests to the generation model SHALL use temperature 0 and a fixed seed, so repeated identical requests usually return the same lineups.

#### Scenario: Request options
- **WHEN** the picker calls the generation model
- **THEN** the request sets temperature 0 and the configured seed

### Requirement: Picker comparison
A rake task SHALL run the rules picker and the model picker on a fixed set of scenes (at least the boat, forest road ambush, crypt, frozen mountain pass, and sea-with-tentacles scenes) and print, for each, both pickers' lineups with totals, the model's explanations, any candidates the model rejected with its reasons, and whether the model run fell back.

#### Scenario: Side-by-side output
- **WHEN** a developer runs the comparison task with Ollama and the generation model available
- **THEN** each scene shows the rules lineups and the model lineups side by side, with explanations and rejected candidates
