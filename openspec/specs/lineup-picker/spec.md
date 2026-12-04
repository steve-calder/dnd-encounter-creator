# lineup-picker Specification

## Purpose

Turns a ranked list of scene-matching candidates and an XP budget into a primary
monster lineup and up to two alternatives, using deterministic rules: a lead
creature plus supporting creatures, filled toward the budget without exceeding it.

## Requirements

### Requirement: Deterministic picking
Given the same ranked candidates, budget, and party size, the picker SHALL always return the same lineups in the same order. It SHALL use no randomness and no language model.

#### Scenario: Repeated call
- **WHEN** the picker runs twice with identical inputs
- **THEN** both runs return identical lineups in identical order

### Requirement: One variant per creature
Before picking, the picker SHALL keep only the highest-ranked candidate of each creature name (case-insensitive), so a lineup never contains two variants of the same creature.

#### Scenario: Variants collapsed
- **WHEN** the candidates include Ape (2024) at rank 2 and Ape (2014) at rank 5
- **THEN** only Ape (2024) can appear in any lineup

### Requirement: Lead creature
A lead SHALL be a candidate whose XP is at least 25% of the budget. The picker SHALL consider leads in rank order. Each lineup SHALL contain exactly one copy of its lead, unless no supporting creature fits, in which case it SHALL add more copies of the lead while they fit.

#### Scenario: Weak candidates are not leads
- **WHEN** the budget is 2,250 XP and the candidates in rank order are Sea Hag (450 XP), Killer Whale (700 XP), and Water Elemental (1,800 XP)
- **THEN** the leads considered are Killer Whale and then Water Elemental, and Sea Hag is not a lead

#### Scenario: Lead alone fills with copies
- **WHEN** the budget is 2,250 XP, the party has 3 characters, and the only candidate is Killer Whale (700 XP)
- **THEN** the lineup is 3 Killer Whales (2,100 XP)

### Requirement: Supporting creatures
For each lead, the picker SHALL select up to two supporting creatures, taking candidates in rank order whose XP is no greater than the lead's and fits in the budget left after the lead. It SHALL add supporting creatures one copy at a time, alternating between them in rank order, while the next copy keeps the total within the budget and the creature count within its cap. A supporting creature that ends with no copies SHALL be dropped.

#### Scenario: Boat example
- **WHEN** the budget is 2,250 XP, the party has 3 characters, and the candidates in rank order are Sea Hag (450), Killer Whale (700), Merrow (450), Merfolk (25), Bandit Captain (450), Water Elemental (1,800), Reef Shark (100), and Sahuagin (100)
- **THEN** the Killer Whale lineup is 1 Killer Whale, 2 Sea Hags, and 1 Merrow, totaling 2,050 XP

#### Scenario: Unfilled support dropped
- **WHEN** the same inputs produce the Water Elemental lineup, where 450 XP remains after the lead
- **THEN** that lineup is 1 Water Elemental and 1 Sea Hag (2,250 XP), and Merrow is not listed

### Requirement: Budget ceiling and count cap
No lineup SHALL total more XP than the budget. No lineup SHALL contain more creatures in total than the creature cap defined by lineup evaluation (twice the party size, with a minimum of 2 and a maximum of 12). The picker SHALL use that shared cap rule rather than its own copy, so every lineup it proposes passes the evaluation's count check.

#### Scenario: Count cap stops filling
- **WHEN** the party has 2 characters, the budget is 1,000 XP, and the lead is a 300 XP creature with a 25 XP supporting creature
- **THEN** the lineup has at most 4 creatures in total, even though more of the supporting creature would fit the budget

#### Scenario: Picker output passes the count check
- **WHEN** any lineup the picker proposes is evaluated for the same party size
- **THEN** it reports no too-many-creatures problem

### Requirement: Fallback when no candidate can lead
When no candidate reaches 25% of the budget, the picker SHALL use the highest-ranked candidate as the lead and fill with it and up to two supporting creatures, alternating between all of them, under the same ceiling and cap. It SHALL then return that single lineup with no alternatives.

#### Scenario: Weak creatures for a strong party
- **WHEN** the budget is 3,300 XP, the party has 3 characters, and every candidate is worth 100 XP or less
- **THEN** the picker returns one lineup of at most 6 creatures led by the highest-ranked candidate

### Requirement: Primary lineup and alternatives
The picker SHALL build a lineup for each of up to the first 6 leads. The primary lineup SHALL be the first, in lead rank order, that spends at least 75% of the budget, or else the one that spends the most (the higher-ranked lead wins ties). Alternatives SHALL be the other lineups in lead rank order that spend at least 50% of the budget and differ from every earlier lineup, at most two.

#### Scenario: Primary and alternative for the boat example
- **WHEN** the picker runs on the boat example candidates
- **THEN** the primary lineup is led by Killer Whale (2,050 XP, 91%) and the alternative is led by Water Elemental (2,250 XP)

#### Scenario: No candidates
- **WHEN** the candidate list is empty
- **THEN** the picker returns no lineups
