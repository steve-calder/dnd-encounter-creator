require "test_helper"

class Encounters::RulePickerTest < ActiveSupport::TestCase
  Candidate = Data.define(:id, :name, :xp)

  def candidate(name, xp, book: "2014")
    Candidate.new(id: "srd-#{book}--#{name.parameterize}", name: name, xp: xp)
  end

  # The boat prompt's vector top 8 at 2,250 XP (design doc comparison).
  def boat_candidates
    [
      candidate("Sea Hag", 450), candidate("Killer Whale", 700), candidate("Merrow", 450), candidate("Merfolk", 25),
      candidate("Bandit Captain", 450), candidate("Water Elemental", 1_800), candidate("Reef Shark", 100), candidate("Sahuagin", 100)
    ]
  end

  def pick(candidates, budget: 2_250, party_size: 3)
    request = Encounters::Request.new(levels: ([ 5 ] * party_size).join(" "), scene: "A scene.")
    Encounters::RulePicker.call(request: request, candidates: candidates, budget: budget)
  end

  def lineup(proposal)
    proposal.entries.map { |entry| [ entry["id"].delete_prefix("srd-2014--"), entry["quantity"], entry["role"] ] }
  end

  test "boat example: Killer Whale lineup is recommended" do
    primary = pick(boat_candidates).first

    assert_equal "srd-2014--killer-whale", primary.lead_id
    assert_equal [ [ "killer-whale", 1, "lead" ], [ "sea-hag", 2, "support" ], [ "merrow", 1, "support" ] ], lineup(primary)
    assert_equal 2_050, primary.total_xp
  end

  test "boat example: Water Elemental alternative drops the unfilled support" do
    proposals = pick(boat_candidates)

    assert_equal 2, proposals.size
    assert_equal [ [ "water-elemental", 1, "lead" ], [ "sea-hag", 1, "support" ] ], lineup(proposals.second)
    assert_equal 2_250, proposals.second.total_xp
  end

  test "candidates under the lead share are not leads" do
    proposals = pick([ candidate("Sea Hag", 450), candidate("Killer Whale", 700), candidate("Water Elemental", 1_800) ])

    assert_equal [ "srd-2014--killer-whale", "srd-2014--water-elemental" ], proposals.map(&:lead_id)
  end

  test "a lead with no supports fills with copies of itself" do
    proposals = pick([ candidate("Killer Whale", 700) ])

    assert_equal [ [ [ "killer-whale", 3, "lead" ] ] ], proposals.map { |proposal| lineup(proposal) }
    assert_equal 2_100, proposals.first.total_xp
  end

  test "creature count cap stops filling before the budget" do
    proposal = pick([ candidate("Ogre", 300), candidate("Kobold", 25) ], budget: 1_000, party_size: 2).first

    assert_equal [ [ "ogre", 1, "lead" ], [ "kobold", 3, "support" ] ], lineup(proposal)
    assert_equal 4, proposal.entries.sum { |entry| entry["quantity"] }
  end

  test "proposals stay within the shared creature cap" do
    many = [ candidate("Ogre", 300), candidate("Kobold", 25), candidate("Rat", 10) ]

    [ 1, 3, 10 ].each do |party_size|
      pick(many, budget: 5_000, party_size: party_size).each do |proposal|
        assert_operator proposal.entries.sum { |entry| entry["quantity"] }, :<=, Encounters::LineupEvaluation.creature_cap(party_size)
      end
    end
  end

  test "fallback: weak candidates for a strong party give one lineup led by the top candidate" do
    weak = [ candidate("Reef Shark", 100), candidate("Sahuagin", 100), candidate("Merfolk", 25), candidate("Crab", 10) ]
    proposals = pick(weak, budget: 3_300, party_size: 3)

    assert_equal 1, proposals.size
    assert_equal "srd-2014--reef-shark", proposals.first.lead_id
    # The lead joins the alternating fill, so it gets the extra turn; the cap (6) stops it.
    assert_equal [ [ "reef-shark", 3, "lead" ], [ "sahuagin", 2, "support" ], [ "merfolk", 1, "support" ] ], lineup(proposals.first)
  end

  test "only the highest-ranked variant of a creature is used" do
    proposals = pick([ candidate("Gorilla", 700), candidate("Ape", 100, book: "2024"), candidate("Ape", 100, book: "2014") ])
    ids = proposals.flat_map { |proposal| proposal.entries.map { |entry| entry["id"] } }

    assert_includes ids, "srd-2024--ape"
    assert_not_includes ids, "srd-2014--ape"
  end

  test "no candidates, or none that fit, give no lineups" do
    assert_equal [], pick([])
    assert_equal [], pick([ candidate("Adult Black Dragon", 11_500) ])
  end

  test "primary falls back to the highest spend when none reaches 75%" do
    # Cap 2. Ogre leads: 2 Ogres = 1,800 (60%). Troll leads: Troll + Ogre = 1,900 (63%).
    proposals = pick([ candidate("Ogre", 900), candidate("Troll", 1_000) ], budget: 3_000, party_size: 1)

    assert_equal [ "srd-2014--troll", "srd-2014--ogre" ], proposals.map(&:lead_id)
  end

  test "alternatives need half the budget and must differ from earlier lineups" do
    candidates = [ candidate("Giant", 1_000), candidate("Wolf", 600), candidate("Mule", 600) ]
    proposals = pick(candidates, budget: 2_400, party_size: 3)

    assert proposals.drop(1).all? { |proposal| proposal.spend >= 0.5 }
    assert_equal proposals.size, proposals.map(&:signature).uniq.size
    assert_operator proposals.size, :<=, 3
  end

  test "deterministic" do
    assert_equal pick(boat_candidates), pick(boat_candidates)
  end
end
