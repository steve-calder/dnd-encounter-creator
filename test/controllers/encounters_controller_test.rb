require "test_helper"

class EncountersControllerTest < ActionDispatch::IntegrationTest
  SCENE = "Three PCs on a boat face sea creatures in rough seas."
  SEA = %w[ srd-2014--giant-shark srd-2014--reef-shark srd-2014--knight ].freeze

  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
  end

  def generate(levels: "5, 5, 5", scene: SCENE, difficulty: "moderate", terrains: nil)
    get encounter_path, params: { levels: levels, scene: scene, difficulty: difficulty, terrains: terrains }.compact
  end

  # 3.1 / 3.2: form

  test "home page shows the form with Moderate selected and a catalog link" do
    get root_path

    assert_response :success
    assert_select "h1", "Encounter generator"
    assert_select "form[action=?][method=get]", encounter_path
    assert_select "input[name=levels]"
    assert_select "textarea[name=scene]"
    assert_select "input[type=radio][name=difficulty][value=moderate][checked]"
    assert_select "input[type=checkbox][name='terrains[]']", count: 12
    assert_select "input[type=checkbox][name='terrains[]'][checked]", count: 0
    assert_select "nav a[href=?]", monsters_path, text: "Monster catalog"
    assert_select ".lineup", count: 0
  end

  # Terrain

  test "checked terrains filter the search, stay checked, and are shown with the results" do
    searches = stub_search(candidates(*SEA))
    generate(terrains: [ "underwater", "coastal" ])

    assert_response :success
    assert_equal [ [ SCENE, 2_250, [ "coastal", "underwater" ] ] ], searches
    assert_select "input[type=checkbox][value=underwater][checked]"
    assert_select "input[type=checkbox][value=coastal][checked]"
    assert_select "input[type=checkbox][checked]", count: 2
    assert_select ".budget", text: /Terrain: Coastal, Underwater/
  end

  test "an unknown terrain returns 422 naming it" do
    searches = stub_search(candidates(*SEA))
    generate(terrains: [ "sky" ])

    assert_response :unprocessable_entity
    assert_select ".field-error", text: /"sky" is not a known terrain/
    assert_empty searches
  end

  test "no lineup with terrain checked suggests checking more terrains" do
    stub_search([])
    generate(terrains: [ "arctic" ])

    assert_select ".notice-empty", text: /check more terrains \(or none\)/
  end

  test "no lineup without terrain does not mention terrains" do
    stub_search([])
    generate

    assert_select ".notice-empty", text: /terrains/, count: 0
  end

  test "invalid levels return 422 with the error and the input kept" do
    searches = stub_search(candidates(*SEA))
    generate(levels: "5, 21, 5", difficulty: "high")

    assert_response :unprocessable_entity
    assert_select ".field-error", text: /21 is not a valid level/
    assert_select "input[name=levels][value=?]", "5, 21, 5"
    assert_select "textarea[name=scene]", text: SCENE
    assert_select "input[type=radio][value=high][checked]"
    assert_select ".lineup", count: 0
    assert_empty searches, "no search for invalid input"
  end

  test "blank scene is rejected" do
    generate(scene: "  ")

    assert_response :unprocessable_entity
    assert_select ".field:has(textarea[name=scene]) .field-error", text: "Can't be blank"
  end

  # 3.3: results

  test "shows the budget, the recommended lineup first, and stat blocks" do
    searches = stub_search(candidates(*SEA))
    generate

    assert_response :success
    assert_equal [ [ SCENE, 2_250, [] ] ], searches
    assert_select ".budget strong", "2,250 XP"
    assert_select ".lineup", count: 2
    assert_select ".lineup:first-of-type h3", "Recommended: Giant Shark lineup"
    assert_select "#lineup-1 .lineup-table tbody tr", count: 2 do |rows|
      assert_select rows[0], "td", text: /Giant Shark/
      assert_select rows[0], ".badge-lead", "Lead"
      assert_select rows[1], "td.num", text: "4"
    end
    assert_select "#lineup-1 .lineup-total", text: /Total 2,200 \/ 2,250 XP/
    assert_select "#lineup-1 .stat-block", count: 2
    assert_select "#lineup-1 details.lineup-stat-blocks[open]"
    assert_select "#lineup-2 h3", "Alternative: Knight lineup"
    assert_select "#lineup-2 details.lineup-stat-blocks:not([open])"
    assert_select "details.candidates li", count: 3
  end

  # Model picker with rules fallback

  def model_picker(&model)
    Encounters::FallbackPicker.new(model: model, logger: Logger.new(IO::NULL))
  end

  test "model lineups show their explanation, with no fallback note and no rules lineups added" do
    proposal = Encounters::ModelPicker::Proposal.new(lead_id: "srd-2014--giant-shark",
      entries: [ { "id" => "srd-2014--giant-shark", "quantity" => 1, "role" => "lead" } ],
      explanation: "A lone giant shark circles the boat, drawn by the storm.")
    stub_search(candidates(*SEA), picker: model_picker { Encounters::ModelPicker::Outcome.new(proposals: [ proposal ], rejected: [], dropped: []) })
    generate

    assert_response :success
    assert_select ".lineup", count: 1
    assert_select "#lineup-1 h3", "Recommended: Giant Shark lineup"
    assert_select "#lineup-1 .lineup-explanation", "A lone giant shark circles the boat, drawn by the storm."
    assert_select ".notice-fallback", count: 0
  end

  test "deadline fallback: rules lineups with a note saying why" do
    stub_search(candidates(*SEA), picker: model_picker { raise Ollama::Timeout, "too slow" })
    generate

    assert_response :success
    assert_select ".notice-fallback", "Picked by rules: the model didn't respond in time."
    assert_select ".lineup", count: 2
    assert_select ".lineup-explanation", count: 0
  end

  test "generation model unavailable: rules lineups instead of an error, input kept" do
    stub_search(candidates(*SEA), picker: model_picker { raise Ollama::Error, "model \"gemma4:26b\" not found" })
    generate

    assert_response :success
    assert_select ".notice-fallback", "Picked by rules: the generation model couldn't be reached."
    assert_select ".lineup", count: 2
    assert_select "textarea[name=scene]", text: SCENE
  end

  test "a low-spend lineup says how much budget is unused" do
    stub_search(candidates(*SEA))
    generate

    # Knight + 5 Reef Sharks = 1,200 of 2,250 (53%).
    assert_select "#lineup-2 .shortfall", "1,050 XP of the budget unused."
    assert_select "#lineup-1 .shortfall", count: 0
  end

  test "the same URL gives the same lineups" do
    stub_search(candidates(*SEA))
    generate
    first = css_select(".lineup").map(&:to_html)
    generate

    assert_equal first, css_select(".lineup").map(&:to_html)
  end

  # 3.4: no lineup and service errors

  test "no candidates: says no lineup fits and keeps the input" do
    stub_search([])
    generate

    assert_response :success
    assert_select ".notice-empty", text: /No lineup fits this scene within 2,250 XP/
    assert_select ".notice-empty", text: /broader scene description or a higher difficulty/
    assert_select "textarea[name=scene]", text: SCENE
    assert_select ".lineup", count: 0
  end

  test "Ollama down: 503 with the model-service message and the input kept" do
    stub_search(raises: Ollama::Error.new("connection refused at http://localhost:11434 (model embeddinggemma)"))
    generate

    assert_response :service_unavailable
    assert_select ".notice-error", text: /Couldn't reach the embedding model. connection refused at http:\/\/localhost:11434/
    assert_select ".notice-error", text: /Start Ollama and try again/
    assert_select "input[name=levels][value=?]", "5, 5, 5"
    assert_select ".lineup", count: 0
  end

  test "search index not ready: 503 with its message" do
    stub_search(raises: Catalog::SearchUnavailable.new("Search index monsters_vector_index is not queryable yet (status BUILDING)."))
    generate

    assert_response :service_unavailable
    assert_select ".notice-error", text: /not queryable yet/
    assert_select "textarea[name=scene]", text: SCENE
    assert_select ".lineup", count: 0
  end
end
