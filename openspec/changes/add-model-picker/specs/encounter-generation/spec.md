# Spec Delta

## ADDED Requirements

### Requirement: Model picker with rules fallback
The app SHALL pick lineups with the model picker. When the model picker returns no valid lineup, the generation model fails or cannot be reached, or the run hits its turn limit or deadline, the app SHALL pick all lineups with the rules picker instead. A page SHALL NOT mix model lineups and rules lineups.

#### Scenario: Model succeeds
- **WHEN** the model picker returns one valid lineup
- **THEN** the page shows only that model lineup, with no rules alternatives added

#### Scenario: Model returns nothing valid
- **WHEN** every model lineup fails validation after its repair rounds
- **THEN** the page shows the rules picker's lineups

#### Scenario: Generation model unavailable
- **WHEN** the embedding model responds but the generation model is not installed
- **THEN** the page shows the rules picker's lineups instead of an error, and keeps the form input

### Requirement: Fallback note
When the rules picker produced the lineups because the model picker fell back, the page SHALL show a one-line note saying the lineups were picked by rules and why (no valid lineup, model unavailable, turn limit, or deadline).

#### Scenario: Deadline fallback
- **WHEN** the model run hits its deadline and the rules picker produces the lineups
- **THEN** the page says the lineups were picked by rules because the model did not respond in time

#### Scenario: No note on success
- **WHEN** the model picker's lineups are shown
- **THEN** no fallback note appears

### Requirement: Thematic-fit explanation
For each lineup the model picked, the page SHALL show its explanation with the lineup. Lineups picked by rules SHALL show no explanation.

#### Scenario: Explanation shown
- **WHEN** a model lineup led by Sea Hag is shown
- **THEN** its explanation appears with that lineup

## MODIFIED Requirements

### Requirement: Reproducible requests
A generation request, including its checked terrains, SHALL be fully described by its URL, so reloading or sharing the URL repeats the same request. With the same catalog and embeddings, lineups picked by rules SHALL be the same on every run. Lineups picked by the model are requested with a fixed seed and temperature 0, but SHALL NOT be guaranteed to match run to run.

#### Scenario: Reload
- **WHEN** the DM reloads a results page whose lineups were picked by rules
- **THEN** the same lineups are shown in the same order

#### Scenario: Terrain in the URL
- **WHEN** the DM submits with Underwater and Coastal checked and then reloads
- **THEN** both terrains are still checked and the same terrain filter is applied

### Requirement: Command-line generation
A rake task SHALL run the same generation flow for given levels, difficulty, scene, and optional terrains, and print the budget, any terrain filter, each lineup with its creatures, quantities, totals, and explanation when the model picked it, the fallback note when the rules picker was used instead, or the same errors the page would show.

#### Scenario: Acceptance run
- **WHEN** a developer runs the task with levels "5,5,5", Moderate, and the boat acceptance scene
- **THEN** it prints a 2,250 XP budget and at least one valid lineup of sea creatures within the budget

#### Scenario: Terrain from the command line
- **WHEN** a developer runs the task with the terrains "underwater coastal"
- **THEN** the output names the terrain filter and no lineup includes a creature without one of those habitats or `any`

#### Scenario: Fallback from the command line
- **WHEN** the generation model is unavailable during a command-line run
- **THEN** the output prints the rules lineups and the fallback note with its reason
