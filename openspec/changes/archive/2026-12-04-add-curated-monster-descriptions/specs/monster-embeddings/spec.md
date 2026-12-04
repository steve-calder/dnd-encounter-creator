# Spec Delta

## MODIFIED Requirements

### Requirement: Search document per record
Each catalog record SHALL have a deterministic plain-text search document built from its name, size, creature type, curated description, habitats, movement modes, senses, trait and action names with short descriptions, and lore. The curated description and habitats SHALL come immediately after the name, size, and type, so they are never what length limits cut. It SHALL contain no markup and be at most 2,000 characters.

#### Scenario: Giant Shark document
- **WHEN** the search document is built for Giant Shark (2014)
- **THEN** it contains "Giant Shark", "Huge beast", the swim movement, "Blood Frenzy", "Water Breathing", "Bite", and its lore about deep oceans

#### Scenario: Curated description leads
- **WHEN** the search document is built for Giant Shark (2014) with its curated description and the habitats underwater and coastal
- **THEN** the line after "Giant Shark. Huge beast, Unaligned." is the curated description, followed by "Habitats: Underwater, Coastal." and then the movement line

#### Scenario: Description survives long traits
- **WHEN** a record with a curated description has trait text long enough to exceed 2,000 characters
- **THEN** its search document still contains the description and habitats, and is at most 2,000 characters

#### Scenario: Deterministic and bounded
- **WHEN** the search document is built twice for the same record, including a record with long trait text
- **THEN** both results are identical and neither exceeds 2,000 characters
