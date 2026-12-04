# Spec Delta

## ADDED Requirements

### Requirement: Curated creature descriptions
The repository SHALL include a committed file of curated creature descriptions, separate from the SRD dataset and keyed by creature name. Each entry SHALL have non-empty description text and one or more habitat tags. The SRD dataset file SHALL remain a verbatim copy of the upstream records.

#### Scenario: Every creature described
- **WHEN** the committed descriptions file is compared with the committed dataset
- **THEN** it has exactly one entry for each distinct creature name in the dataset (332), and no other entries

#### Scenario: Dataset stays verbatim
- **WHEN** a record is imported with a curated description
- **THEN** its stored original source data still equals the dataset entry it came from

### Requirement: Habitat vocabulary
Habitat tags SHALL come from a fixed list: `any`, `arctic`, `coastal`, `desert`, `forest`, `grassland`, `hill`, `mountain`, `planar`, `swamp`, `underdark`, `underwater`, `urban`.

#### Scenario: Unknown habitat rejected
- **WHEN** an entry in the descriptions file has the habitat tag `sky`
- **THEN** the import aborts before writing any record and names the creature and the allowed tags

#### Scenario: Blank description rejected
- **WHEN** an entry in the descriptions file has a blank description
- **THEN** the import aborts before writing any record and names the creature

#### Scenario: Missing file rejected
- **WHEN** the descriptions file does not exist
- **THEN** the import aborts before writing any record and names the missing file

### Requirement: Descriptions merged by name
The import SHALL attach each curated entry's description and habitats to every catalog record with that creature name, including all same-name variants. A record with no entry SHALL have no description and an empty habitat list, and SHALL keep its eligibility.

#### Scenario: Variants share a description
- **WHEN** "Ape" has a curated entry and appears in both `Free Basic Rules (2014)` and `Free Basic Rules (2024)`
- **THEN** both Ape records carry that entry's description and habitats

#### Scenario: Creature without an entry
- **WHEN** a creature such as "Frog" has no curated entry
- **THEN** its record has no description and no habitats, and its eligibility is unchanged

### Requirement: Description edits update only that creature
A record's change detection SHALL cover its curated entry as well as its source data. Editing one creature's entry SHALL update only that creature's records on the next import.

#### Scenario: Edited description
- **WHEN** Giant Shark's curated description is edited and the catalog is re-imported
- **THEN** the report shows 1 updated record and the Giant Shark record holds the new description

## MODIFIED Requirements

### Requirement: Import report
Each import run SHALL produce a report with the dataset's upstream commit and checksum, counts of created, updated, and unchanged records, and counts of eligible and ineligible records (ineligible grouped by reason). The report SHALL also list the creature names that have no curated entry and the curated entries that match no creature.

#### Scenario: Report after first import
- **WHEN** the committed dataset is imported into an empty catalog
- **THEN** the report shows the upstream commit, 379 created, 372 eligible, and 7 ineligible

#### Scenario: Description coverage reported
- **WHEN** the catalog is imported with a descriptions file that lacks "Frog" and includes an entry for "Kraken", which is not in the dataset
- **THEN** the report lists "Frog" as having no curated description and "Kraken" as matching no creature
