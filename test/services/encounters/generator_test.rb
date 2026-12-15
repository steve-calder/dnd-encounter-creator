require "test_helper"

class Encounters::GeneratorTest < ActiveSupport::TestCase
  SCENE = "Three PCs on a boat face sea creatures in rough seas."
  Proposal = Encounters::RulePicker::Proposal

  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
    @request = Encounters::Request.new(levels: "5, 5, 5", scene: "  #{SCENE}  ", difficulty: "Moderate")
  end

  def generator(results, picker: Encounters::RulePicker, logger: Rails.logger)
    @searches = []
    search = ->(query:, max_xp:, habitats:) { @searches << [ query, max_xp, habitats ]; results.respond_to?(:call) ? results.call : results }
    Encounters::Generator.new(search: search, picker: picker, logger: logger)
  end

  test "searches with the scene text only, capped at the budget" do
    result = generator([]).call(@request)

    assert_equal 2_250, result.budget
    assert_equal [ [ SCENE, 2_250, [] ] ], @searches
  end

  test "passes the chosen terrains to the search as habitats" do
    request = Encounters::Request.new(levels: "5 5 5", scene: SCENE, terrains: [ "underwater", "coastal" ])
    generator([]).call(request)

    assert_equal [ [ SCENE, 2_250, [ "coastal", "underwater" ] ] ], @searches
  end

  test "returns validated lineups with full catalog records" do
    result = generator(candidates("srd-2014--giant-shark", "srd-2014--reef-shark", "srd-2014--knight")).call(@request)
    primary = result.lineups.first

    assert_equal "Giant Shark", primary.lead.name
    assert_equal [ [ "Giant Shark", 1, "lead" ], [ "Reef Shark", 4, "support" ] ], primary.entries.map { |e| [ e.monster.name, e.quantity, e.role ] }
    assert_equal 2_200, primary.total_xp
    assert_equal 50, primary.unused_xp
    assert primary.evaluation.valid?
    assert_equal "126 (11d12+55)", primary.lead.hit_points_display, "full record loaded for the stat block"
    assert_equal "Knight", result.lineups.second.lead.name
  end

  test "an invalid proposal is dropped and logged; valid ones remain" do
    over = Proposal.new(lead_id: "srd-2014--giant-shark", entries: [ { "id" => "srd-2014--giant-shark", "quantity" => 2, "role" => "lead" } ], total_xp: 3_600, spend: 1.6)
    ok = Proposal.new(lead_id: "srd-2014--knight", entries: [ { "id" => "srd-2014--knight", "quantity" => 1, "role" => "lead" } ], total_xp: 700, spend: 0.31)
    picker = ->(**) { [ over, ok ] }
    log = StringIO.new

    result = generator([], picker: picker, logger: Logger.new(log)).call(@request)

    assert_equal [ "Knight" ], result.lineups.map { |lineup| lineup.lead.name }
    assert_match "dropped an invalid lineup led by srd-2014--giant-shark: over_budget", log.string
  end

  test "rules lineups are marked as rules, with no explanation and no fallback" do
    result = generator(candidates("srd-2014--giant-shark", "srd-2014--reef-shark")).call(@request)

    assert_equal [ "rules" ], result.lineups.map(&:source).uniq
    assert result.lineups.none?(&:model?)
    assert_nil result.lineups.first.explanation
    assert_nil result.fallback_reason
    assert_not result.fell_back?
  end

  test "carries a model proposal's source and explanation, and a picker's fallback reason" do
    model_proposal = Data.define(:lead_id, :entries, :source, :explanation)
      .new(lead_id: "srd-2014--knight", entries: [ { "id" => "srd-2014--knight", "quantity" => 1, "role" => "lead" } ],
        source: "model", explanation: "A lone knight bars the gangplank.")
    picks = Data.define(:proposals, :fallback_reason)

    lineup = generator([], picker: ->(**) { [ model_proposal ] }).call(@request).lineups.sole
    assert lineup.model?
    assert_equal "A lone knight bars the gangplank.", lineup.explanation

    result = generator([], picker: ->(**) { picks.new(proposals: [ model_proposal ], fallback_reason: "deadline") }).call(@request)
    assert_equal "deadline", result.fallback_reason
    assert result.fell_back?
  end

  test "the picker receives the request" do
    received = nil
    generator([], picker: ->(request:, **) { received = request; [] }).call(@request)

    assert_same @request, received
  end

  test "no candidates give no lineups" do
    assert_empty generator([]).call(@request).lineups
  end

  test "search failures propagate" do
    assert_raises(Ollama::Error) { generator(-> { raise Ollama::Error, "down" }).call(@request) }
    assert_raises(Catalog::SearchUnavailable) { generator(-> { raise Catalog::SearchUnavailable, "building" }).call(@request) }
  end

  test "rejects an invalid request" do
    assert_raises(ArgumentError) { generator([]).call(Encounters::Request.new(levels: "", scene: SCENE)) }
  end

  test "default can be replaced and is restored after each test" do
    searches = stub_search([])
    Encounters::Generator.default.call(@request)

    assert_equal [ [ SCENE, 2_250, [] ] ], searches
  end
end
