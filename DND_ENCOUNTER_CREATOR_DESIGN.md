# D&D Encounter Creator

## Goal and scope

A DM enters the party's character levels, describes the scene in plain English, selects Low, Moderate, or High difficulty, and gets a recommended, thematically appropriate monster lineup plus up to two alternatives, each built around a different lead creature. Each entry shows a quantity, source book, and full catalog stat block. Show total XP and the target budget. The project runs locally and provides hands-on experience with vector search and retrieval-augmented generation (RAG).

Generation comes in two stages. **v1** picks the lineup with deterministic rules over the vector search results, with no language model. **v2** replaces only the picker with a local language model that proposes a lineup from the same candidates and explains its thematic fit. The form, budget, search, validation, and result page stay the same.

The scene, party composition, and encounter objective guide monster selection. Party size and levels determine the XP budget. The app generates no scene mechanics, maps, or initiative tracker.

## Local architecture

- **Rails** handles the form, catalog import, encounter rules, model orchestration, and result rendering. Run Rails on the host for v1.
- **MongoDB** runs in Docker Compose with a persistent volume. Start with the self-contained `mongodb/mongodb-atlas-local` image, which includes vector search and runs on the local machine. Pin an image tag after verifying it on the development machine.
- **Ollama** runs locally and serves the embedding model. v2 adds a tool-capable generation model; verify it can handle a multi-turn tool loop before building on it.
- **Model tools.** v2 exposes search and validation to the model as tools that Rails calls in-process through the shared services. Everything runs locally after the models and container image are downloaded. The monster catalog ships in the repo.

## Catalog and retrieval

The catalog is limited to the System Reference Document (SRD): the 379 records from the Free Basic Rules (2014) and Free Basic Rules (2024) in the [monster JSON](https://github.com/nick-aschenbach/dnd-data/blob/649f7f964b20835852bff3659aa36875dd7c35df/data/monsters.json), pinned at commit `649f7f9` (SHA-256 `cee51930…`). These are the only records in that dataset with complete stat blocks. The other 11,084 records carry only lore and a challenge rating, which is often malformed, and even Monster Manual entries there are lore only. The selected records ship in the repo as `db/data/srd_monsters.json`, copied verbatim, with a header recording their upstream revision and checksum. The import reads only this file and needs no network. A dev-only script, `script/extract_srd_monsters.rb`, regenerates the file reproducibly from the pinned upstream. To widen the catalog, edit the script's `BOOKS` list and regenerate the file. Eligibility rules already exclude incomplete records.

Preserve each source record under a stable ID, including the original stat block content and source. Normalize available name, type, movement, CR, and XP fields. Keep same-name variants as distinct records and show which source was selected. Proposed v1 behavior is to use at most one version of a creature in a lineup. If XP is missing but CR maps unambiguously to XP, derive it and track its provenance. Keep records with unresolved XP or incomplete stat blocks in the catalog, but report and exclude them from generation.

Embed a short search document per record from available fields such as description, type, movement, and habitat. Store the embedding model identity and input hash. Use the same model for query and catalog embeddings, and skip unchanged records on reimport. Use structured filters for eligibility and XP, then rank candidates by vector similarity. The picker works from compact retrieved summaries and IDs (in v2, these are the model's RAG context). Fetch full stat blocks directly from MongoDB after validating the lineup.

Embeddings use the local Ollama model `embeddinggemma` (768 dimensions). Rails owns both search indexes (`bin/rails catalog:search_indexes`): `monsters_vector_index` filters on `eligible`, `xp`, `challenge_rating`, `embedding_model`, and `habitats`, and `monsters_text_index` backs the keyword baseline. The source data has no habitat field, and only 47 of 379 records have lore. To fill that gap, `db/data/monster_descriptions.json` holds a curated, original description of each creature (behavior, habitat, distinctive features, typical scenes) and habitat tags from a fixed list (the 2024 terrain categories plus `any`). Entries are keyed by creature name, so 2014 and 2024 variants share one. The importer merges them into each record without changing the verbatim dataset. They lead the search document, and the content hash covers them, so editing an entry re-imports and re-embeds only that creature. The import report lists creatures that have no entry.

**Vector vs. keyword comparison** (`bin/rails catalog:compare_search`, max 2,250 XP, top 8 each):

- *Forest road ambush:* vector is clearly better. Vector returned Wolf, Goblin, Dire Wolf, Hobgoblin, Werewolf, and Gnoll; keyword drifted to Air Elemental, Ochre Jelly, and Octopus.
- *Frozen mountain pass:* vector is better. Vector returned Winter Wolf, Ice Mephit, Giant Elk, and White Dragon Wyrmling; keyword returned Giant Wolf Spider, Veteran, and Hunter Shark. Vector still had noise (Nightmare, Giant Fire Beetle). With curated descriptions, the noise is gone and Polar Bear joins the list; keyword still drifts (Gelatinous Cube, Violet Fungus).
- *Crypt* and *volcanic cave:* both methods are good, and vector is more consistent. Vector filled the crypt with undead only, and added Red Dragon Wyrmling, Hell Hound, and Steam Mephit to the cave.
- *Boat in rough seas* (the full acceptance prompt): vector found Sea Hag, Reef Shark, and Merfolk, but party words ("fighter, wizard, druid") pulled in Bandit Captain, Green Hag, and a Green Dragon Wyrmling. Keyword was worse: it matched "druid" and "wizard" to Druid, Acolyte, and Priest. A short scene query ("sea creatures attacking a ship") returned almost only aquatic creatures. So generation should search with the scene alone, not with party details. With curated descriptions, even the raw prompt returns 7 aquatic creatures in the top 8 (Sea Hag, Killer Whale, Merrow, Merfolk, Water Elemental, Reef Shark, Sahuagin); only Bandit Captain remains from the party words. The generation form keeps the party and the scene in separate fields, so the search query is the scene text only.
- Scores are compressed (vector scores about 0.64–0.73), so neighboring ranks are only weakly separated. Broad terrains such as plains and cities were weak without habitat data. The curated descriptions and habitat tags address this; re-run this comparison after embedding them.

## Generation flow

1. **Form.** The DM enters one level (1–20) per character, a scene description, optional terrains, and a difficulty. Terrains are checkboxes for the habitat tags (all but `any`), unchecked by default. Party size and levels come from typed fields, not from prose, so no extraction or clarification step is needed. Classes and the encounter objective, if the DM mentions them, belong in the scene text.
2. **Budget.** Rails calculates a 2024 5e XP budget. For the requested difficulty, sum the per-character budgets for the party. The 2024 rules multiply the table value by party size and give no guidance for mixed levels, so summing individual budgets for mixed-level parties is a v1 design assumption. `Encounters::XpBudget` implements this. The budget is a ceiling.
3. **Search.** Vector search with the scene text returns a bounded shortlist of eligible candidates whose individual XP fits the budget (`Catalog::MonsterSearch`). When terrains are checked, it returns only creatures with at least one checked habitat or the `any` tag. The filter runs inside `$vectorSearch` (a `habitats` filter field on `monsters_vector_index`), so the whole shortlist is on-terrain. Habitat tags otherwise only shape the embedding, which can't stop a strong wording match: a sea scene with "a tentacled monster" ranked the Underdark Roper 11th (score 0.699 against 0.752 for the top result, by matching its tendrils), and the picker made it the lead of an alternative lineup. With Underwater and Coastal checked, the Roper, Otyugh, Grick, and Cockatrice drop out and a Water Elemental lineup takes the Roper's place.
4. **Pick.** Choose a lineup from the shortlist.
   - **v1 (rules):** `Encounters::RulePicker`, deterministic, so the same input gives the same lineups. It searches with a limit of 25 and keeps the highest-ranked variant of each creature name. A *lead* is a candidate worth at least 25% of the budget; leads are tried in rank order, up to 6, one copy each. Each lead gets up to 2 *supporting* creatures: the highest-ranked remaining candidates no stronger than the lead that fit in the budget left after it. Supports are added one copy at a time, taking turns, while the total stays within the budget and the creature count within twice the party size (minimum 2, maximum 12). With no supports, copies of the lead fill instead. If no candidate can lead, the top candidate leads and joins the fill, with no alternatives. The *recommended* lineup is the first, in lead rank order, to spend at least 75% of the budget (else the highest spender); *alternatives* are up to 2 other lineups that spend at least 50% and differ from those already chosen. Ranking stays thematic: leads and supports always come from the top of the search results, and the spend thresholds only decide which lineup to show first.
   - **v2 (model):** a local Ollama model receives the candidate summaries and the budget, and calls `search_monsters` and `evaluate_lineup` as in-process tools within a bounded loop. It aims to spend close to the budget while preserving thematic fit, and returns a short explanation of that fit. Rails binds evaluation to the validated party and difficulty, so the model cannot change the budget.
5. **Validate.** Rails revalidates the final lineup with `Encounters::LineupEvaluation`: IDs exist, quantities are positive integers, records are eligible, at most one variant per creature, total XP (Σ monster XP × quantity) is within budget, and the creature count is within the cap (twice the party size, minimum 2, maximum 12). Validation owns the cap rule (`LineupEvaluation.creature_cap`), and every picker uses it. Never trust a picker's output, rule-based or model, without this check. Its feedback is a list of problems, each with a stable code (`empty_lineup`, `invalid_entry`, `unknown_id`, `invalid_quantity`, `ineligible`, `duplicate_entry`, `multiple_variants`, `over_budget`, `too_many_creatures`), the catalog ID when there is one, and a message a picker can act on. It also reports total, remaining XP, creature count, and cap, so a picker can see how much room is left.
6. **Render.** Show each selected creature with its quantity and source book, the total XP against the budget (noting any material shortfall), and one stat block per distinct record. If no valid lineup can be built from the candidates, say so and keep the input for editing. Report model, database, and index failures as recoverable errors that keep the form input.

The v2 tools:

| Tool | Input | Output |
| --- | --- | --- |
| `search_monsters` | Semantic query, maximum individual XP | Bounded shortlist of candidate IDs, names, sources, XP, habitats, and trait names |
| `evaluate_lineup` | Catalog IDs and positive integer quantities | Total XP, budget, remaining XP, and validation feedback |

## Acceptance example

> Three level-5 PCs are on a boat and encountering a challenge of sea creatures in rough seas. The PCs are a fighter, wizard, and druid. The goal is to survive en route to their destination.

In the form, this is a party of three level-5 characters and the scene text above. With **Moderate** selected, the budget is **2,250 XP**. Low is 1,500 XP and High is 3,300 XP. The creatures should plausibly threaten the party aboard or alongside the boat. The result includes the selected creatures, counts, source stat blocks, and validated XP total. Rough seas guide selection and introduce no storm mechanic.

**v1 result** (`bin/rails encounters:generate LEVELS="5 5 5" DIFFICULTY=moderate SCENE="<the prompt above>"`): recommended 1 Killer Whale, 2 Sea Hags, and 1 Merrow (2,050 XP); alternatives 1 Water Elemental and 1 Sea Hag, and 1 Giant Shark and 1 Sea Hag (2,250 XP each). Other v1 runs: a forest road ambush for four level-3 characters gave Dire Wolf, Goblins, and Wolves (Low, 550 of 600 XP) and Werewolf, Goblins, and Dire Wolves (High, 1,500 of 1,600 XP); a crypt for levels 7, 6, and 7 gave Mummy, Ghouls, and Ghasts (Low, 2,000 of 2,100 XP) and Wraith, Ghouls, and Ghasts (High, 3,300 of 4,800 XP). Known v1 limits: at High difficulty the creature cap can stop the fill well short of the budget (the crypt at High leaves 1,500 XP unused, which the page reports), and search noise can lead an alternative (Will-o'-Wisp and Winter Wolf for the forest ambush).

Verify that unknown IDs, invalid quantities, and over-budget proposals fail validation. Verify that a repeated import preserves record counts and skips unchanged embeddings. Compare vector and keyword search on the boat prompt and a few distinct scenes to assess whether vector retrieval improves the candidate shortlist.

## Build order

1. Inspect the pinned dataset, commit the curated SRD subset, and import it. Render a catalog stat block in Rails.
2. Implement and test the 2024 XP calculator against the boat example.
3. Generate embeddings locally, create the vector index, and inspect candidate rankings.
4. Build the generation screen with the v1 rule-based picker: party form, budget, scene search, lineup selection, validation, and the result page with stat blocks. Run the acceptance example and failure cases end to end.
5. v2: replace the picker with a local Ollama model using in-process `search_monsters` and `evaluate_lineup` tools, and add the thematic-fit explanation. First verify the chosen model handles a multi-turn tool loop. Keep the v1 picker as a fallback when the model is unavailable or fails to produce a valid lineup.

## References

- [Monster catalog repository](https://github.com/nick-aschenbach/dnd-data)
- [2024 D&D encounter-building rules](https://www.dndbeyond.com/sources/dnd/br-2024/dms-toolbox)
- [MongoDB local vector search with Docker Compose](https://www.mongodb.com/docs/search/self-managed/current/installation/quick-start/)
