require "test_helper"

class Encounters::FallbackPickerTest < ActiveSupport::TestCase
  SHARK = "srd-2014--giant-shark"
  REEF = "srd-2014--reef-shark"

  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
    @request = Encounters::Request.new(levels: "5 5 5", scene: "Sea creatures attack a ship.", difficulty: "Moderate")
    @candidates = search_candidates(SHARK, REEF)
    @log = StringIO.new
  end

  def model_proposal
    Encounters::ModelPicker::Proposal.new(lead_id: SHARK, entries: [ { "id" => SHARK, "quantity" => 1, "role" => "lead" } ],
      explanation: "A lone shark.")
  end

  def outcome(*proposals) = Encounters::ModelPicker::Outcome.new(proposals: proposals, rejected: [], dropped: [])

  def picks(model, candidates: @candidates)
    Encounters::FallbackPicker.new(model: model, logger: Logger.new(@log)).call(request: @request, candidates: candidates, budget: 2_250)
  end

  test "uses the model's lineups when it returns any, without adding rules lineups" do
    result = picks(->(**) { outcome(model_proposal) })

    assert_equal [ "model" ], result.proposals.map(&:source)
    assert_nil result.fallback_reason
    assert_equal [ model_proposal ], result.model_outcome.proposals
  end

  test "falls back to rules when the model returns no valid lineup" do
    result = picks(->(**) { outcome })

    assert_equal "no_valid_lineup", result.fallback_reason
    assert_equal [ "rules" ], result.proposals.map(&:source).uniq
    assert_equal SHARK, result.proposals.first.lead_id
    assert_match "used the rules picker: no_valid_lineup", @log.string
  end

  test "falls back when the generation model is unavailable" do
    result = picks(->(**) { raise Ollama::Error, "model \"gemma4:26b\" not found" })

    assert_equal "model_unavailable", result.fallback_reason
    assert result.proposals.any?
    assert_match "not found", @log.string
  end

  test "falls back on a read timeout as a deadline" do
    assert_equal "deadline", picks(->(**) { raise Ollama::Timeout, "slow" }).fallback_reason
  end

  test "falls back when the run hits its turn limit or deadline" do
    assert_equal "turn_limit", picks(->(**) { raise Encounters::ModelPicker::Stopped, "turn_limit" }).fallback_reason
    assert_equal "deadline", picks(->(**) { raise Encounters::ModelPicker::Stopped, "deadline" }).fallback_reason
  end

  test "no candidates skip the model and give no lineups and no fallback" do
    called = false
    result = picks(->(**) { called = true }, candidates: [])

    assert_not called
    assert_empty result.proposals
    assert_nil result.fallback_reason
  end

  test "reason messages" do
    assert_equal "the model didn't respond in time", Encounters::FallbackPicker.reason_message("deadline")
    assert_equal "the generation model couldn't be reached", Encounters::FallbackPicker.reason_message("model_unavailable")
  end

  test "through the generator, an embedding failure still reaches the caller" do
    generator = Encounters::Generator.new(search: ->(**) { raise Ollama::Error, "embedding down" },
      picker: Encounters::FallbackPicker.new(model: ->(**) { flunk "model should not run" }))

    assert_raises(Ollama::Error) { generator.call(@request) }
  end

  test "through the generator, the fallback reason reaches the result" do
    generator = Encounters::Generator.new(search: ->(**) { @candidates },
      picker: Encounters::FallbackPicker.new(model: ->(**) { raise Ollama::Timeout, "slow" }, logger: Logger.new(@log)))
    result = generator.call(@request)

    assert_equal "deadline", result.fallback_reason
    assert result.lineups.any?
    assert result.lineups.none?(&:model?)
  end
end
