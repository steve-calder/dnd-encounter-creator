require "test_helper"
require "rake"

class EncountersTaskTest < ActiveSupport::TestCase
  SCENE = "Three PCs on a boat face sea creatures in rough seas."
  SEA = %w[ srd-2014--giant-shark srd-2014--reef-shark srd-2014--knight ].freeze

  setup do
    Rails.application.load_tasks if Rake::Task.tasks.empty?
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
  end

  def run_generate(levels: "5 5 5", scene: SCENE, difficulty: "moderate")
    env = { "LEVELS" => levels, "SCENE" => scene, "DIFFICULTY" => difficulty, "TERRAIN" => "" }
    saved = env.keys.index_with { |key| ENV[key] }
    env.each { |key, value| ENV[key] = value }
    task = Rake::Task["encounters:generate"]
    task.reenable
    output, = capture_io { task.invoke }
    output
  ensure
    saved&.each { |key, value| ENV[key] = value }
  end

  def model_picker(&model)
    Encounters::FallbackPicker.new(model: model, logger: Logger.new(IO::NULL))
  end

  test "prints the budget and each rules lineup with no fallback note" do
    stub_search(candidates(*SEA))
    output = run_generate

    assert_match "Budget: 2,250 XP (Moderate, levels 5, 5, 5)", output
    assert_match "Recommended: Giant Shark lineup", output
    assert_no_match "Picked by rules", output
  end

  test "prints a model lineup's explanation" do
    proposal = Encounters::ModelPicker::Proposal.new(lead_id: "srd-2014--giant-shark",
      entries: [ { "id" => "srd-2014--giant-shark", "quantity" => 1, "role" => "lead" } ], explanation: "A lone shark circles the boat.")
    stub_search(candidates(*SEA), picker: model_picker { Encounters::ModelPicker::Outcome.new(proposals: [ proposal ], rejected: [], dropped: []) })
    output = run_generate

    assert_match "Recommended: Giant Shark lineup\n  A lone shark circles the boat.\n", output
  end

  test "fallback from the command line prints the rules lineups and the note with its reason" do
    stub_search(candidates(*SEA), picker: model_picker { raise Ollama::Error, "model \"gemma4:26b\" not found" })
    output = run_generate

    assert_match "Picked by rules: the generation model couldn't be reached.", output
    assert_match "Recommended: Giant Shark lineup", output
    assert_match "Alternative: Knight lineup", output
  end
end
