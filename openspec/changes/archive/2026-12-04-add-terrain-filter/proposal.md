# Proposal

## Why

A sea scene that mentioned "a tentacled monster" produced an alternative lineup
led by a Roper, an Underdark cave dweller. Vector search matched "tentacled" to
the Roper's tendrils. Its score (0.699) was nearly identical to the sea
creatures' scores (top 0.752), and the picker made it a lead because it was one
of the few strong creatures in the top 25. Every creature already has curated
habitat tags, but they only influence the embedding and never exclude anything.
The same search also returned Otyugh, Grick, and Cockatrice for that sea scene.

## What Changes

- Add optional terrain checkboxes to the generation form, one per habitat tag
  (arctic, coastal, desert, forest, grassland, hill, mountain, planar, swamp,
  underdark, underwater, urban). When any are checked, search returns only
  creatures with at least one checked habitat or the `any` tag. When none are
  checked, there is no terrain filter, which is today's behavior.
- Add `habitats` as a filter field on `monsters_vector_index`, and let vector
  search take an optional list of habitats. Running `catalog:search_indexes`
  applies the index change. It drops and recreates the vector index, because
  `mongodb-atlas-local` can't update one in place.
- Carry the chosen terrains in the request URL. Validate that they are known
  tags, show them with the results, and mention terrain in the "no lineup"
  message when a terrain filter was applied.
- `encounters:generate` accepts `TERRAIN="underwater coastal"`.
- Document the terrain filter and the Roper example in the design doc and the
  README.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `monster-search`: the vector index adds a `habitats` filter, and vector search
  takes an optional habitat list (match any, plus `any`).
- `encounter-generation`: the form, validation, search, reproducible URL,
  no-lineup message, and command-line task all gain terrain.

## Impact

- Changed: `Catalog::SearchIndexes` (one more filter field),
  `Catalog::MonsterSearch.vector` (the `habitats:` option), `Encounters::Request`
  (the `terrains` attribute), `Encounters::Generator` (passes terrains to the
  search), the encounter form and results views, `encounters.css`, the
  `encounters:generate` task, and the related tests.
- One-time: after deploying, run `bin/rails catalog:search_indexes`. Until the
  rebuilt vector index is queryable, generation shows the existing "search not
  ready" error. No re-import or re-embedding is needed, because records already
  store `habitats`.
- `lineup-picker` is unchanged: it only sees the filtered candidates.
- No new dependencies.
