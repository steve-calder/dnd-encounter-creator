# Design

## Context

The SRD dataset (`db/data/srd_monsters.json`) is a verbatim copy of a pinned
upstream file, with a recorded checksum, and `script/extract_srd_monsters.rb`
regenerates it. Hand edits to that file would break its provenance and be lost
on the next extraction. The normalizer already strips the Roll20 boilerplate
and the repeated stat block from the upstream `description` to produce `lore`,
which only 47 records end up with. See proposal.md for why richer descriptions
are needed.

## Goals / Non-Goals

**Goals:**

- Curated thematic text and habitat tags for every creature, reviewable as data
  in git.
- No change to the dataset's verbatim and checksum guarantees.
- An edit to one creature re-imports and re-embeds only that creature.

**Non-Goals:**

- Filtering search by habitat. Tags only feed the embedding and the result
  summaries for now. A habitat filter on the vector index can come later if
  ranking alone falls short.
- Generating descriptions at import time with a model. The text is written
  once, reviewed, and committed.
- Replacing source lore. It stays and is shown where it exists.

## Decisions

**Separate file keyed by creature name, not by record ID.** The 2014 and 2024
variants differ in stats, not in behavior or habitat, so a single entry per name
(332) avoids writing near-duplicates for 379 records. Alternative: key entries by
stable record ID, which allows the variants to diverge. That isn't needed yet,
and per-ID overrides could be added later without changing the file format for
other entries.

**Merge in the normalizer, not afterward.** `Normalizer.call(raw, description:)`
takes the creature's entry, so the search document and content hash are built
from one set of attributes in one pure step. The content hash now covers both
the source record and the entry (`VERSION` 3). Alternative: patch records after
the import. That would split change detection across two places and could let
the stored search document drift from the hash.

**Fail closed on a bad file, report coverage gaps.** A malformed file, an
unknown habitat tag, a blank description, or a missing file aborts the import
before any write. This matches the dataset integrity check. A creature without
an entry, or an entry without a creature, is listed in the report but does not
fail the import, so the catalog can grow before its descriptions are written. A
test checks that the committed file covers exactly the committed dataset's names.

**Description first in the search document.** The search document is cut at
2,000 characters, and long stat blocks (dragons, spellcasters) can exceed that.
The description and habitats go right after the header, so truncation removes
trait text before thematic text. Source lore stays last.

**Fixed habitat vocabulary.** The 2024 Monster Manual's terrain categories plus
`any`, checked when the file loads. A closed set keeps tags consistent for a
future filter and lets typos fail fast. Writers use `any` alone. During curation,
`any` mixed with specific tags was normalized to the specific tags.

**Results carry habitats but not the description.** Search results stay compact
for the step 4 tool. Habitats are short and help the model judge fit. The
description is too long to include for every candidate.

## Risks / Trade-offs

- [Curated prose shapes retrieval more than the source data does] → The
  descriptions are reviewable in git, and `catalog:compare_search` measures the
  effect. After embedding them, the boat prompt's top 8 went from 5 aquatic
  creatures to 7, and the noise in the frozen-pass results disappeared.
- [Text could echo published, non-SRD wording] → Entries were written as
  original prose with no game numbers. Spot-check them during review.
- [Name-keyed entries can't tell variants apart] → Acceptable for the SRD. Add
  per-ID overrides if a variant ever needs different text.
- [Bumping VERSION updates and re-embeds all 379 records once] → A one-time
  local cost of a few minutes with `embeddinggemma`.

## Migration Plan

Run `bin/rails catalog:import`, then `bin/rails catalog:embed`. Search indexes
are unchanged. To roll back, revert the change and run the same two tasks.
