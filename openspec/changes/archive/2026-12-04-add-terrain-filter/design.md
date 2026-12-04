# Design

## Context

Every `Monster` already has `habitats` (an array of tags from
`Catalog::Descriptions::HABITATS`, which also includes `any`), set by the importer
from the curated descriptions. `Catalog::MonsterSearch.vector` filters in
`$vectorSearch` on `eligible`, `xp`, and `embedding_model`, which are filter
fields on `monsters_vector_index`, defined in `Catalog::SearchIndexes`. On
`mongodb-atlas-local` a definition change to the vector index means drop and
recreate under the same name, which `SearchIndexes.ensure!` already does.
`Encounters::Generator` calls an injected `search` callable with `query:` and
`max_xp:`. The request lives in the URL as a GET. See proposal.md for the Roper
example.

## Goals / Non-Goals

**Goals:**

- The DM can restrict candidates to the terrains that fit the scene, so
  off-terrain creatures never reach the picker.
- The filter runs inside `$vectorSearch` (structured filters first, as the
  project's retrieval rule requires), so the top 25 are all on-terrain rather
  than filtered down after ranking.
- Unchecked means unchanged: no terrain checked gives exactly today's behavior.

**Non-Goals:**

- Inferring terrain from the scene text. That's a possible later convenience,
  for example pre-checking boxes from keywords, but the DM's choice stays
  authoritative.
- Changing the picker, the habitat tags, or their vocabulary.
- Habitat filtering for keyword search (`MonsterSearch.keyword`). It's only the
  comparison baseline.

## Decisions

### 1. Filter in the index with `$in`, always including `any`

Add `{ "type" => "filter", "path" => "habitats" }` to the vector index.
`MonsterSearch.vector(..., habitats: [...])` adds
`habitats: { "$in" => habitats + [ "any" ] }` to the `$vectorSearch` filter
when the list is non-empty. A `$vectorSearch` filter on an array field matches
when any element matches, which gives the "at least one checked habitat or
`any`" rule directly. Creatures tagged `any` (most undead, constructs, and
summons) fit almost any scene by their own descriptions, so excluding them would
be a surprise.

*Alternative:* filter in Ruby after search. It's simpler, with no index change,
but the 25 results would be ranked before filtering. The Roper-like noise would
fill slots, and a narrow terrain could leave only a handful of candidates. It
also breaks the project's filters-first retrieval rule.

### 2. `terrains[]` in the URL, normalized in the request

The checkboxes submit `terrains[]=underwater&terrains[]=coastal`.
`Encounters::Request` gains a `terrains` attribute (an array of strings),
normalized to lowercase, deduplicated, and put in the canonical order of
`HABITATS`, so the same choices always produce the same search filter. The
selectable terrains are `HABITATS - [ "any" ]`: `any` is a creature tag, not a
place. Unknown values (only possible by editing the URL) are a validation error
on `terrains`, naming them. A single non-array value, such as `?terrains=coastal`,
is accepted as a one-element list.

### 3. Generator passes terrains through. The search callable takes `habitats:`

`DEFAULT_SEARCH` becomes `->(query:, max_xp:, habitats:)`, which calls
`MonsterSearch.vector(..., habitats:)`. `Generator#call` passes
`request.terrains`. The test helper's stub search accepts `habitats:` and records
it, so tests can assert what was filtered.

### 4. Form and results

A `<fieldset>` "Terrain (optional)" holds 12 checkboxes in a compact grid, with
the hint "Check the terrains that fit the scene. Leave all unchecked to search
every terrain. Creatures found anywhere always qualify." The results' budget line
adds "Terrain: Underwater, Coastal" when a filter is applied. The no-lineup
message adds "or check more terrains (or none)" when terrains were checked.

### 5. Rake task

`TERRAIN="underwater coastal"` (spaces or commas) maps to `terrains`. The output
prints a "Terrain:" line when terrains are set.

## Risks / Trade-offs

- [Habitat tags are curated text and can be wrong or too narrow, so a fitting
  creature can be filtered out] → The filter is opt-in, the tags are reviewable in
  `db/data/monster_descriptions.json`, and a fix is a one-line edit plus
  `catalog:import` (the content hash covers it).
- [Rebuilding the vector index makes search unavailable for a few seconds after
  `catalog:search_indexes`] → The existing "not ready" error covers it, and the
  task waits until the index is queryable.
- [A narrow terrain plus a low budget can leave no candidates] → The no-lineup
  message suggests checking more terrains or none.
- [The DM must think to check terrain, and the Roper case still happens with
  none checked] → Accepted. Inferring terrain is a Non-Goal for now, and the
  hint on the form points the DM to the checkboxes.

## Migration Plan

Deploy, then run `bin/rails catalog:search_indexes`. It recreates
`monsters_vector_index` with the new filter and waits until it's queryable. No
re-import or re-embedding is needed. Test worker databases are re-provisioned
automatically by `SearchIndexHelper` (`ensure!` sees the changed definition). To
roll back, revert and run `catalog:search_indexes` again.
