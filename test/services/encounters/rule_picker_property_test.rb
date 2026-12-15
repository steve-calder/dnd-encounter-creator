require "test_helper"

# Every proposal the picker makes, across a grid of parties and difficulties,
# must pass the same validation Rails applies before showing a lineup.
class Encounters::RulePickerPropertyTest < ActiveSupport::TestCase
  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
    # Eligible fixture records in a fixed "rank" order, with both Ape variants
    # adjacent so variant collapsing is exercised.
    order = %w[ srd-2014--giant-shark srd-2014--ape srd-2024--ape srd-2014--knight srd-2014--reef-shark
                srd-2014--acolyte srd-2014--frog srd-2014--adult-black-dragon ]
    records = Monster.in(_id: order).index_by(&:id)
    @candidates = order.map { |id| records.fetch(id) }
  end

  test "every proposal is valid, within the cap, and uses one variant per creature" do
    checked = 0

    (1..6).each do |party_size|
      (1..20).each do |level|
        Encounters::XpBudget::DIFFICULTIES.each do |difficulty|
          budget = Encounters::XpBudget.for(levels: [ level ] * party_size, difficulty: difficulty)
          request = Encounters::Request.new(levels: ([ level ] * party_size).join(" "), scene: "A scene.", difficulty: difficulty.to_s)
          proposals = Encounters::RulePicker.call(request: request, candidates: @candidates, budget: budget)

          proposals.each do |proposal|
            context = "party #{party_size}x#{level} #{difficulty} (#{budget} XP), lead #{proposal.lead_id}"
            result = Encounters::LineupEvaluation.call(entries: proposal.entries, budget: budget, party_size: party_size)

            assert result.valid?, "#{context}: #{result.problems.map(&:message).join("; ")}"
            assert_equal proposal.total_xp, result.total_xp, context
            assert_operator proposal.entries.sum { |entry| entry["quantity"] }, :<=, Encounters::LineupEvaluation.creature_cap(party_size), context
            assert_equal 1, proposal.entries.count { |entry| entry["role"] == "lead" }, context
            checked += 1
          end
        end
      end
    end

    assert_operator checked, :>, 300
  end
end
