require "test_helper"

class Encounters::PickerComparisonTest < ActiveSupport::TestCase
  SHARK = "srd-2014--giant-shark"
  REEF = "srd-2014--reef-shark"
  KNIGHT = "srd-2014--knight"
  SCENE = Encounters::PickerComparison::Scene.new(title: "Boat", levels: "5 5 5", difficulty: "moderate",
    text: "Sea creatures attack a ship.", terrains: [])

  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
    @candidates = search_candidates(SHARK, REEF, KNIGHT)
    @io = StringIO.new
  end

  def compare(model)
    Encounters::PickerComparison.new(search: ->(**) { @candidates }, model: model, io: @io, clock: -> { 0.0 }).compare(SCENE)
    @io.string
  end

  def picks(proposals:, reason: nil, rejected: [], dropped: [])
    outcome = Encounters::ModelPicker::Outcome.new(proposals: proposals, rejected: rejected, dropped: dropped)
    Encounters::FallbackPicker::Picks.new(proposals: proposals, fallback_reason: reason, model_outcome: outcome)
  end

  test "prints rules and model lineups for the scene, with explanations, rejections, and drops" do
    proposal = Encounters::ModelPicker::Proposal.new(lead_id: SHARK,
      entries: [ { "id" => SHARK, "quantity" => 1, "role" => "lead" }, { "id" => REEF, "quantity" => 4, "role" => "support" } ],
      explanation: "A great shark and its kin.")
    output = compare(->(**) {
      picks(proposals: [ proposal ], rejected: [ Encounters::ModelPicker::Rejection.new(id: KNIGHT, reason: "Not at sea.") ],
        dropped: [ Encounters::ModelPicker::Dropped.new(lead_id: SHARK, codes: [ "duplicate_lead" ]) ])
    })

    assert_match "== Boat: levels 5, 5, 5, Moderate, 2,250 XP", output
    assert_match "-- RULES\n   1. 1 Giant Shark, 4 Reef Shark = 2,200 XP\n   2. 1 Knight, 5 Reef Shark = 1,200 XP\n", output
    assert_match "-- MODEL (0.0 s)\n   1. 1 Giant Shark, 4 Reef Shark = 2,200 XP\n      A great shark and its kin.\n", output
    assert_match "rejected Knight: Not at sea.", output
    assert_match "dropped Giant Shark lineup: duplicate_lead", output
  end

  test "reports when the model fell back" do
    output = compare(->(**) { picks(proposals: [], reason: "deadline") })

    assert_match "-- MODEL (0.0 s)\n   Fell back to rules: the model didn't respond in time.", output
  end

  test "the fixed scenes cover the boat, forest ambush, crypt, frozen pass, and tentacled sea monster" do
    titles = Encounters::PickerComparison::SCENES.map(&:title)

    assert_equal [ "Boat in rough seas", "Forest road ambush", "Crypt", "Frozen mountain pass", "Sea with a tentacled monster" ], titles
    assert Encounters::PickerComparison::SCENES.all? { |scene| Encounters::Request.new(levels: scene.levels, scene: scene.text, difficulty: scene.difficulty).valid? }
  end
end
