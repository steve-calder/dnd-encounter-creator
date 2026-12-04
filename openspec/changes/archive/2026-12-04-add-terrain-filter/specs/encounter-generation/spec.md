# Spec Delta

## MODIFIED Requirements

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

### Requirement: No lineup found
When no valid lineup can be built, the app SHALL say that no lineup fits the scene within the budget, suggest changing the scene or the difficulty, and keep the form input. When terrains were checked, it SHALL also suggest checking more terrains or none.

#### Scenario: No candidates
- **WHEN** the search returns no eligible creatures within the budget
- **THEN** the page says no lineup could be built for the scene within the budget, suggests broadening the scene or raising the difficulty, and keeps the input

#### Scenario: No candidates with terrain
- **WHEN** the search returns nothing with Arctic checked
- **THEN** the message also suggests checking more terrains or none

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
