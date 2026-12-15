require "test_helper"

class Encounters::GenerationConfigTest < ActiveSupport::TestCase
  test "defaults" do
    config = Encounters::GenerationConfig.current({})

    assert_equal "gemma4:26b", config.model
    assert_equal 42, config.seed
    assert_equal 8, config.max_turns
    assert_equal 60, config.deadline_seconds
    assert_equal 2, config.repair_rounds
    assert_equal "http://localhost:11434", config.ollama_url
  end

  test "environment overrides" do
    config = Encounters::GenerationConfig.current(
      "GENERATION_MODEL" => "qwen3:14b", "GENERATION_SEED" => "7", "GENERATION_MAX_TURNS" => "4",
      "GENERATION_DEADLINE" => "30", "GENERATION_REPAIR_ROUNDS" => "0", "OLLAMA_URL" => "http://ollama:11434"
    )

    assert_equal [ "qwen3:14b", 7, 4, 30, 0, "http://ollama:11434" ],
      [ config.model, config.seed, config.max_turns, config.deadline_seconds, config.repair_rounds, config.ollama_url ]
  end

  test "rejects invalid numbers" do
    assert_raises(ArgumentError) { Encounters::GenerationConfig.current("GENERATION_MAX_TURNS" => "0") }
    assert_raises(ArgumentError) { Encounters::GenerationConfig.current("GENERATION_DEADLINE" => "1.5") }
    assert_raises(ArgumentError) { Encounters::GenerationConfig.current("GENERATION_SEED" => "-1") }
  end
end
