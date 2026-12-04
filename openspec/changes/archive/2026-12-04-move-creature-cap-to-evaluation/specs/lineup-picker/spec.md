# Spec Delta

## MODIFIED Requirements

### Requirement: Budget ceiling and count cap
No lineup SHALL total more XP than the budget. No lineup SHALL contain more creatures in total than the creature cap defined by lineup evaluation (twice the party size, with a minimum of 2 and a maximum of 12). The picker SHALL use that shared cap rule rather than its own copy, so every lineup it proposes passes the evaluation's count check.

#### Scenario: Count cap stops filling
- **WHEN** the party has 2 characters, the budget is 1,000 XP, and the lead is a 300 XP creature with a 25 XP supporting creature
- **THEN** the lineup has at most 4 creatures in total, even though more of the supporting creature would fit the budget

#### Scenario: Picker output passes the count check
- **WHEN** any lineup the picker proposes is evaluated for the same party size
- **THEN** it reports no too-many-creatures problem
