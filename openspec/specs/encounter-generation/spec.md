# encounter-generation Specification

## Purpose

Lets a DM enter a party, a scene, and a difficulty, and get validated monster
lineups with stat blocks. It wires the XP budget, scene search, lineup picker, and
lineup validation into one request, and reports bad input and service failures as
recoverable errors.

## Requirements

### Requirement: Generation form
The app's home page SHALL be a generation form with the party's character levels (one level per character), a scene description, optional terrain checkboxes (one per habitat: arctic, coastal, desert, forest, grassland, hill, mountain, planar, swamp, underdark, underwater, urban), and a difficulty of Low, Moderate, or High, defaulting to Moderate. No terrain SHALL be checked by default. The monster catalog SHALL stay reachable from the site navigation.

#### Scenario: Home page shows the form
- **WHEN** a DM opens the home page
- **THEN** it shows the character levels, scene, terrain, and difficulty fields, with Moderate selected, no terrain checked, and a link to the monster catalog

### Requirement: Input validation
The app SHALL reject a request whose party has no characters, more than 10 characters, or any level that is not a whole number from 1 to 20; whose scene is blank or longer than 1,000 characters; whose difficulty is not Low, Moderate, or High; or whose terrains include anything other than the listed habitats. It SHALL show every problem next to the form, keep everything the DM entered, and SHALL NOT search or pick a lineup.

#### Scenario: Invalid level
- **WHEN** the DM submits the levels "5, 21, 5"
- **THEN** the page says level 21 is invalid, the form still holds "5, 21, 5" and the scene text, and no lineup is shown

#### Scenario: Blank scene
- **WHEN** the DM submits a valid party with a blank scene
- **THEN** the page says the scene is required and no lineup is shown

#### Scenario: Unknown terrain
- **WHEN** the request URL includes the terrain "sky"
- **THEN** the page says "sky" is not a known terrain, keeps the input, and no lineup is shown

### Requirement: Budget from the party
For a valid request, the app SHALL compute the XP budget as the sum of each character's 2024 per-character budget for the chosen difficulty, and SHALL show it with the results.

#### Scenario: Acceptance budget
- **WHEN** the DM submits levels "5, 5, 5" with Moderate difficulty
- **THEN** the results show a budget of 2,250 XP

### Requirement: Search uses the scene only
The app SHALL search the catalog using only the scene text as the query, limited to eligible creatures whose individual XP does not exceed the budget. Party levels SHALL NOT be added to the query. When the DM checks one or more terrains, the search SHALL return only creatures with at least one checked habitat or the `any` habitat. When none are checked, the search SHALL NOT filter by habitat.

#### Scenario: Query is the scene text
- **WHEN** the DM submits the boat acceptance scene with levels "5, 5, 5" and Moderate
- **THEN** the search query equals the scene text and its XP cap is 2,250

#### Scenario: Terrain narrows the search
- **WHEN** the DM submits a sea scene that mentions a tentacled monster, with Underwater and Coastal checked
- **THEN** the search is limited to underwater, coastal, and any-habitat creatures, so no lineup includes the Roper (Underdark only)

#### Scenario: No terrain checked
- **WHEN** the DM submits with no terrain checked
- **THEN** the search has no habitat filter

### Requirement: Every lineup is revalidated
Before showing any lineup, the app SHALL validate it against the catalog and the budget with the lineup evaluation rules. A lineup that fails validation SHALL NOT be shown.

#### Scenario: Invalid pick discarded
- **WHEN** the picker proposes a lineup whose total exceeds the budget
- **THEN** that lineup is not shown and the remaining valid lineups are

### Requirement: Result display
For each shown lineup, the app SHALL list every creature with its quantity, source book, XP per creature, and subtotal, mark the lead creature, and show the lineup's total XP against the budget. When a lineup's total is under 75% of the budget, it SHALL say how much of the budget is unused. It SHALL show one full stat block for each distinct creature in the lineup, loaded from the catalog.

#### Scenario: Lineup details
- **WHEN** a lineup of 1 Killer Whale, 2 Sea Hags, and 1 Merrow is shown against a 2,250 XP budget
- **THEN** it lists Killer Whale (1 × 700 XP) as the lead, Sea Hag (2 × 450 XP), and Merrow (1 × 450 XP), with a total of 2,050 of 2,250 XP, and shows one stat block each for Killer Whale, Sea Hag, and Merrow

#### Scenario: Shortfall noted
- **WHEN** a shown lineup totals 1,000 XP against a 2,250 XP budget
- **THEN** the lineup says 1,250 XP of the budget is unused

### Requirement: Primary lineup and alternatives
The app SHALL show the picker's primary lineup first, followed by its alternatives (at most two), each labeled with its lead creature.

#### Scenario: Primary first
- **WHEN** the picker returns a primary lineup led by Killer Whale and an alternative led by Water Elemental
- **THEN** the Killer Whale lineup appears first and is marked as the recommended lineup

### Requirement: No lineup found
When no valid lineup can be built, the app SHALL say that no lineup fits the scene within the budget, suggest changing the scene or the difficulty, and keep the form input. When terrains were checked, it SHALL also suggest checking more terrains or none.

#### Scenario: No candidates
- **WHEN** the search returns no eligible creatures within the budget
- **THEN** the page says no lineup could be built for the scene within the budget, suggests broadening the scene or raising the difficulty, and keeps the input

#### Scenario: No candidates with terrain
- **WHEN** the search returns nothing with Arctic checked
- **THEN** the message also suggests checking more terrains or none

### Requirement: Recoverable service failures
When the embedding model cannot be reached, or a search index is missing or not ready, the app SHALL show an error that names the problem and how to fix it, keep the form input, and SHALL NOT show a partial result.

#### Scenario: Ollama down
- **WHEN** the DM submits a valid request and Ollama is not running
- **THEN** the page shows an error naming the model service, the form keeps the input, and no lineup is shown

#### Scenario: Index not ready
- **WHEN** the vector search index is still building
- **THEN** the page shows an error saying search is not ready yet and to try again shortly, and the form keeps the input

### Requirement: Reproducible requests
A generation request, including its checked terrains, SHALL be fully described by its URL, so reloading or sharing the URL repeats the same request, and the same request with the same catalog and embeddings SHALL show the same lineups.

#### Scenario: Reload
- **WHEN** the DM reloads a results page
- **THEN** the same lineups are shown in the same order

#### Scenario: Terrain in the URL
- **WHEN** the DM submits with Underwater and Coastal checked and then reloads
- **THEN** both terrains are still checked and the same terrain filter is applied

### Requirement: Command-line generation
A rake task SHALL run the same generation flow for given levels, difficulty, scene, and optional terrains, and print the budget, any terrain filter, and each lineup with its creatures, quantities, and totals, or the same errors the page would show.

#### Scenario: Acceptance run
- **WHEN** a developer runs the task with levels "5,5,5", Moderate, and the boat acceptance scene
- **THEN** it prints a 2,250 XP budget and at least one valid lineup of sea creatures within the budget

#### Scenario: Terrain from the command line
- **WHEN** a developer runs the task with the terrains "underwater coastal"
- **THEN** the output names the terrain filter and no lineup includes a creature without one of those habitats or `any`
