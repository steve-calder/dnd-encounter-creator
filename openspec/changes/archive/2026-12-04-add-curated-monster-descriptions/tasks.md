# Tasks

This change was implemented before it was written up. Every task below was
verified in the working tree: `bin/rubocop` passed and `bin/rails test` ran 137
tests with no failures, along with the local import, embed, and comparison runs
recorded in 3.2.

## 1. Descriptions file and loader

- [x] 1.1 Add `Catalog::Descriptions` (loads `db/data/monster_descriptions.json` by name, checks for non-empty text and tags from the fixed habitat list, and raises `Invalid` for a malformed or missing file). Verify with `test/services/catalog/descriptions_test.rb`: the fixture loads; a document without `creatures`, a blank description, and an empty, unknown, or non-list `habitats` are each rejected with the creature named.
- [x] 1.2 Write `db/data/monster_descriptions.json`: one entry per creature name (332), with original prose of 45–90 words, no digits, and 1–4 habitat tags where `any` stands alone. Verify with the descriptions test that the committed file covers exactly the dataset's distinct names, and with a script check of the word counts, digits, and tags.
- [x] 1.3 Add `test/fixtures/files/monster_descriptions_sample.json` (every fixture creature except Frog) and `descriptions_fixture` helpers in `SrdFixture`. Verify that the tests in later groups load it.

## 2. Import, search document, and results

- [x] 2.1 Have `Catalog::Normalizer.call(raw, description:)` set `description` and `habitats`, and have its content hash cover the entry (`VERSION` 3). Add the fields to `Monster`. Verify with the normalizer test that the hash changes when an entry is added and that habitats default to `[]`.
- [x] 2.2 Put the description and a `Habitats:` line after the header in `Catalog::SearchDocument`. Verify with the search document tests: the order is exact for Giant Shark, and the description survives trait text over the length limit.
- [x] 2.3 Have `Catalog::Importer` take `descriptions:` (default: the committed file) and add `undescribed` and `unused_descriptions` to `ImportReport` and its text output. Have `catalog:import` abort cleanly on `Descriptions::Invalid`. Verify with importer tests: entries are merged into both Ape variants, Frog has no entry, an edited entry updates 1 record, and an unknown entry is reported.
- [x] 2.4 Add `habitats` to the `MonsterSearch` projection and `Candidate`. Verify with the compact-shape assertion in `monster_search_test.rb`.
- [x] 2.5 Show the description and habitats on the monster page, keeping source lore. Verify that the monsters controller tests pass.
- [x] 2.6 Update the catalog and comparison sections of the design doc and the README's search document description. Verify by reading them.

## 3. Integration

- [x] 3.1 Run `bin/rubocop` and `bin/rails test`. Verify there are no offenses or failures.
- [x] 3.2 Run `bin/rails catalog:import`, `bin/rails catalog:embed`, and `bin/rails catalog:compare_search` against local Ollama. Verify that the import updates 379 records with no description gaps, the embed run embeds 379, and the boat prompt's vector top 8 holds 7 aquatic creatures.

## Workflow follow-up

- Review a sample of descriptions, then commit.
- Archive the change. This syncs the `monster-catalog`, `monster-embeddings`, and `monster-search` deltas into the main specs.
