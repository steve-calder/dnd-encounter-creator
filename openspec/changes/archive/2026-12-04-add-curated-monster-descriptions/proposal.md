# Proposal

## Why

Step 3's search comparison left one follow-up open: the source data has no
habitat field, and only 47 of 379 records have lore, so thematic signal came
mostly from names, types, and traits. Broad terrains (plains, cities) ranked
poorly, and party words in the boat prompt pulled in Bandit Captain, Green Hag,
and Green Dragon Wyrmling. Each record's upstream `description` is mostly Roll20
boilerplate plus the stat block repeated as prose, so it adds nothing useful.

## What Changes

- Add a committed, hand-curated file, `db/data/monster_descriptions.json`, with
  one entry per creature name (332 names cover all 379 records). Each entry has
  a description in original prose (behavior, habitat, distinctive features,
  typical scenes, and no game numbers) and 1–4 habitat tags from a fixed list:
  the 2024 terrain categories plus `any`. The 2014 and 2024 variants of a
  creature share one entry.
- The import merges each entry into the matching records as `description` and
  `habitats`. The SRD dataset file stays verbatim, and its provenance and
  extraction are unchanged.
- The content hash covers the curated entry, so editing one description updates
  and re-embeds only that creature.
- The import validates the file (well-formed entries, known habitat tags) and
  aborts before writing if it is invalid. The report lists creatures that have
  no entry and entries that match no creature.
- The search document places the description and habitats right after the
  header, ahead of the movement, traits, and actions, which can be truncated.
- Search results include habitats, which step 4's `search_monsters` tool can
  pass to the model.
- The monster page shows the description and habitats alongside any source lore.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `monster-catalog`: adds curated descriptions and habitat tags, their
  validation, and their effect on change detection. Extends the import report.
- `monster-embeddings`: the search document includes the curated description
  and habitats, ahead of the structured fields.
- `monster-search`: compact results include habitats.

## Impact

- New: `Catalog::Descriptions`, `db/data/monster_descriptions.json`, a test
  fixture with a few sample descriptions, and tests.
- Changed: `Catalog::Normalizer` (VERSION 3, new fields, content hash),
  `Catalog::SearchDocument`, `Catalog::Importer`, `Catalog::ImportReport`,
  `Catalog::MonsterSearch::Candidate`, `Monster`, the monster show view, and the
  `catalog:import` task.
- One-time: the next `catalog:import` updates all 379 records, and the next
  `catalog:embed` re-embeds all of them. No index changes. No new dependencies.
- Docs: the design doc's catalog and comparison sections, and the README.
