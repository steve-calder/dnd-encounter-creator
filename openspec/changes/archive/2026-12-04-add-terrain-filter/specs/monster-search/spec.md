# Spec Delta

## MODIFIED Requirements

### Requirement: Search indexes provisioned idempotently
A provisioning task SHALL create the vector index `monsters_vector_index` (cosine similarity on `embedding` with `EMBEDDING_DIMENSIONS` dimensions, plus filters on `eligible`, `xp`, `challenge_rating`, `embedding_model`, and `habitats`) and the full-text index `monsters_text_index` in the current database. It SHALL update an index whose definition differs and leave a matching index unchanged.

#### Scenario: Fresh database
- **WHEN** provisioning runs against a database with no search indexes
- **THEN** both indexes exist and become queryable

#### Scenario: Stale definition updated
- **WHEN** `monsters_vector_index` exists with 1,536 dimensions and a filter on `environment`
- **THEN** provisioning updates it to 768 dimensions with the five required filters, without deleting the collection or its documents

#### Scenario: Index without the habitat filter
- **WHEN** `monsters_vector_index` exists with every required filter except `habitats`
- **THEN** provisioning reports it as updated and the new definition includes the `habitats` filter

#### Scenario: Already current
- **WHEN** provisioning runs twice
- **THEN** the second run reports both indexes as unchanged

### Requirement: Filtered vector search
Vector search SHALL embed the query with the configured model and return only records that are eligible, whose XP is at most the given maximum (when given), whose embedding was produced by the same model, and, when a list of habitats is given, that have at least one of those habitats or the `any` habitat. Results SHALL be ordered by descending similarity.

#### Scenario: Ranking by similarity
- **WHEN** the query vector is closest to Giant Shark's embedding
- **THEN** Giant Shark is the first result

#### Scenario: Ineligible records excluded
- **WHEN** an ineligible record's embedding is the closest match to the query
- **THEN** that record does not appear in the results

#### Scenario: Maximum XP applied
- **WHEN** the maximum individual XP is 1,000
- **THEN** no result has XP above 1,000, so Giant Shark (1,800) is excluded even if it is the closest match

#### Scenario: Other models excluded
- **WHEN** a record's embedding was produced by a different model than the configured one
- **THEN** that record does not appear in the results

#### Scenario: Habitat filter
- **WHEN** the habitats are underwater and coastal, and an Underdark-only record's embedding is the closest match to the query
- **THEN** that record does not appear, and Giant Shark (underwater, coastal) does

#### Scenario: Any-habitat records always qualify
- **WHEN** the habitats are underwater and a record is tagged only `any`
- **THEN** that record can appear in the results

#### Scenario: No habitats means no habitat filter
- **WHEN** no habitats are given, or the list is empty
- **THEN** records are not filtered by habitat
