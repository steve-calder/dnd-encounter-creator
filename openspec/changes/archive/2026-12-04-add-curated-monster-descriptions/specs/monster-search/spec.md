# Spec Delta

## MODIFIED Requirements

### Requirement: Bounded compact results
Search SHALL return at most the requested number of results (default 10, maximum 25). Each result SHALL contain the catalog ID, name, source book, size and type, CR, XP, movement, habitats, trait names, and similarity score, and SHALL NOT include the full stat block, the curated description, or the embedding.

#### Scenario: Limit enforced
- **WHEN** a search asks for 100 results
- **THEN** at most 25 are returned

#### Scenario: Compact shape
- **WHEN** a search returns Giant Shark
- **THEN** its result includes `srd-2014--giant-shark`, "Giant Shark", "Free Basic Rules (2014)", CR 5, XP 1,800, its swim movement, the habitats underwater and coastal, its trait names, and a score, and has no embedding or action details
