# Spec Delta

## ADDED Requirements

### Requirement: Creature count cap
Evaluating a lineup SHALL require the party size. A lineup whose creature count (the sum of quantities of entries with a known ID and a valid quantity) exceeds twice the party size, with a minimum cap of 2 and a maximum of 12, SHALL be invalid with a too-many-creatures problem that states the count and the cap. A count equal to the cap SHALL be valid.

#### Scenario: Over the cap
- **WHEN** a lineup of 9 Acolytes is evaluated for a party of 3 against a budget of 2,250
- **THEN** the lineup is invalid with a too-many-creatures problem stating 9 creatures against a cap of 6

#### Scenario: Exactly at the cap
- **WHEN** a lineup of 6 Acolytes is evaluated for a party of 3 against a budget of 2,250
- **THEN** the lineup is valid

#### Scenario: Cap bounds
- **WHEN** the party has 1 character, or 10 characters
- **THEN** the cap is 2, or 12, respectively

#### Scenario: Unresolvable entries are not counted
- **WHEN** a lineup has 1 Giant Shark and an unknown ID with quantity 30, evaluated for a party of 3
- **THEN** the lineup reports an unknown-ID problem, a creature count of 1, and no too-many-creatures problem

## MODIFIED Requirements

### Requirement: Lineup totals
Evaluating a lineup SHALL report its total XP as the sum of each resolvable entry's catalog XP times its quantity, the budget it was evaluated against, the remaining XP (budget minus total, which is negative when over budget), the creature count, and the creature cap for the party.

#### Scenario: Totals for a valid lineup
- **WHEN** a lineup of 1 Giant Shark (1,800 XP) and 9 Acolytes (50 XP each) is evaluated against a budget of 2,250 for a party of 5
- **THEN** the total is 2,250, the remaining XP is 0, the creature count is 10, the cap is 10, and the lineup is valid

#### Scenario: Totals still reported when invalid
- **WHEN** a lineup contains 1 Giant Shark and an unknown ID, evaluated against 2,250
- **THEN** the total is 1,800, counting only the resolvable entry, and the lineup is invalid

### Requirement: Machine-readable feedback
Each problem SHALL include a stable code, the catalog ID it concerns (when there is one), and a human-readable message, so callers can show it to a DM or return it to a model to revise the lineup. The codes SHALL be `empty_lineup`, `invalid_entry`, `unknown_id`, `invalid_quantity`, `ineligible`, `duplicate_entry`, `multiple_variants`, `over_budget`, and `too_many_creatures`. A valid lineup SHALL report no problems.

#### Scenario: Several problems reported together
- **WHEN** a lineup has an unknown ID, an invalid quantity, and is over budget
- **THEN** the result lists all three problems, each with its code, ID where applicable, and message

#### Scenario: Count and budget problems together
- **WHEN** a lineup of 10 Knights (700 XP each) is evaluated for a party of 3 against 2,250
- **THEN** the result lists both an over-budget problem and a too-many-creatures problem
