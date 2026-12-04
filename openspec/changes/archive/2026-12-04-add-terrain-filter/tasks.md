# Tasks

## 1. Search

- [x] 1.1 Add the `habitats` filter field to `monsters_vector_index` in `Catalog::SearchIndexes`. Verify with `search_indexes_test.rb`: the filter paths are exactly `challenge_rating`, `eligible`, `embedding_model`, `habitats`, and `xp`; an index provisioned without `habitats` is reported as `:updated` and ends with the filter.
- [x] 1.2 Add `habitats:` to `Catalog::MonsterSearch.vector`, which adds `habitats: { "$in" => habitats + [ "any" ] }` to the `$vectorSearch` filter when non-empty (design §1). Verify with `monster_search_test.rb` using fixed vectors: an Underdark-only record closest to the query is excluded when filtering on underwater and coastal while Giant Shark is returned; an `any`-only record is returned under an underwater filter; `habitats: []` and no argument apply no habitat filter.

## 2. Request and generator

- [x] 2.1 Add `terrains` to `Encounters::Request` (design §2): normalize to lowercase, deduplicate, put in canonical order, accept a single string, and validate against `Catalog::Descriptions::HABITATS - [ "any" ]`, naming unknown values. Verify with `request_test.rb`: `[ "Coastal", "underwater", "coastal" ]` becomes `[ "coastal", "underwater" ]`; `"coastal"` becomes `[ "coastal" ]`; `[ "sky" ]` is an error naming "sky"; `[ "any" ]` is an error; empty is valid.
- [x] 2.2 Pass `request.terrains` to the search as `habitats:` in `Encounters::Generator`, and update `DEFAULT_SEARCH` and the `GeneratorHelper` stub to accept and record `habitats:`. Verify with `generator_test.rb`: the search receives `habitats: [ "coastal", "underwater" ]` for those terrains and `[]` when there are none; existing generator tests still pass.

## 3. Page and command line

- [x] 3.1 Add the terrain fieldset to the form (unchecked by default, checked state kept from the URL), show "Terrain: …" in the results' budget line, and add the terrain suggestion to the no-lineup message when terrains were checked. Style the checkbox grid in `encounters.css`. Verify with `encounters_controller_test.rb`: the home page shows 12 unchecked terrain checkboxes; a request with `terrains[]=underwater&terrains[]=coastal` searches with those habitats, shows them checked and in the results line; `terrains[]=sky` returns 422 naming "sky"; an empty result with Arctic checked suggests checking more terrains.
- [x] 3.2 Add `TERRAIN` to `encounters:generate` (spaces or commas) and print the terrain line. Verify by hand: `TERRAIN="sky"` aborts naming "sky".

## 4. Apply, check, and document

- [x] 4.1 Run `bin/rails catalog:search_indexes` on the dev database. Verify it reports `monsters_vector_index: updated` and becomes queryable.
- [x] 4.2 Rerun the tentacle scene ("Sea creatures and a tentacled monster attack the party's boat in rough seas.", levels 5 5 5, Moderate) with `TERRAIN="underwater coastal"`. Verify that no lineup includes Roper, Otyugh, Grick, or Cockatrice, and that every candidate has underwater, coastal, or `any`. Run it with no terrain and verify the output matches the earlier unfiltered run (the Roper alternative is still there).
- [x] 4.3 Update the design doc (the terrain checkboxes in the generation flow's form and search steps, and the Roper example with before and after) and the README (the terrain field, `TERRAIN=`, and rerunning `catalog:search_indexes` after upgrading). Verify by reading both.
- [x] 4.4 Run `bin/rubocop`, `bin/rails test`, and `bin/brakeman`. Verify there are no offenses, failures, or warnings.

## Workflow follow-up

- Archive the change after review. This syncs the `monster-search` and `encounter-generation` deltas into the main specs.
