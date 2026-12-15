require "test_helper"

class Encounters::ModelPickerTest < ActiveSupport::TestCase
  SHARK = "srd-2014--giant-shark"
  REEF = "srd-2014--reef-shark"
  KNIGHT = "srd-2014--knight"
  ACOLYTE = "srd-2014--acolyte"
  APE = "srd-2014--ape"
  SCENE = "Three level-5 PCs are on a boat facing sea creatures in rough seas."

  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
    @request = Encounters::Request.new(levels: "5 5 5", scene: SCENE, difficulty: "Moderate")
    @candidates = search_candidates(SHARK, REEF, KNIGHT, ACOLYTE)
    @log = StringIO.new
  end

  # One-shot (C0) by default: no tools, no repair rounds, and a clock that never moves.
  def pick(*replies, candidates: @candidates, config: generation_config(repair_rounds: 0), clock: -> { 0.0 }, tools: [])
    @client = FakeChatClient.new(*replies)
    picker = Encounters::ModelPicker.new(client: @client, config: config, logger: Logger.new(@log), clock: clock, tools: tools)
    picker.call(request: @request, candidates: candidates, budget: 2_250)
  end

  def summary(proposal)
    proposal.entries.map { |entry| [ entry["id"], entry["quantity"], entry["role"] ] }
  end

  # 4.1: prompt and request options

  test "sends the scene, party, budget, cap, and shortlist rows in rank order, with no stat blocks" do
    pick(lineups_response)
    call = @client.calls.sole
    system, user = call[:messages]

    assert_equal "system", system[:role]
    assert_match "thematic fit only", system[:content]
    assert_match "no rules, mechanics, maps, initiative, or tactics", system[:content]
    assert_match "Scene: #{SCENE}", user[:content]
    assert_match "Party: 3 characters, levels 5, 5, 5. Difficulty: Moderate.", user[:content]
    assert_match "XP budget: 2250. Creature cap: 6.", user[:content]

    rows = user[:content].lines.grep(/\Asrd-/)
    assert_equal [ SHARK, REEF, KNIGHT, ACOLYTE ], rows.map { |row| row.split(" | ").first }
    assert_match(/\A#{SHARK} \| Giant Shark \| Huge beast \| 5 \| 1800 \| /, rows.first)
    assert_no_match(/Armor Class|Hit Points|hit_points|0\.7/, user[:content], "no stat blocks or similarity scores")
  end

  test "asks for structured output with temperature 0, the seed, and thinking off" do
    pick(lineups_response)
    call = @client.calls.sole

    assert_equal "gemma4:26b", call[:model]
    assert_equal({ temperature: 0, seed: 42 }, call[:options])
    assert_equal false, call[:think]
    assert_equal %w[ lineups rejected ], call.dig(:format, :required)
    assert_nil call[:tools]
    assert_equal 60, call[:timeout]
  end

  # 4.2: parsing

  test "returns up to three valid lineups, recommended first, with leads marked and explanations" do
    outcome = pick(lineups_response(
      [ SHARK, { SHARK => 1, REEF => 4 }, "A great shark and its smaller kin circle the hull." ],
      [ KNIGHT, { KNIGHT => 2, ACOLYTE => 3 }, "Pirates board." ],
      rejected: [ [ ACOLYTE, "Not a sea creature." ] ]
    ))

    assert_equal [ SHARK, KNIGHT ], outcome.proposals.map(&:lead_id)
    assert_equal [ [ SHARK, 1, "lead" ], [ REEF, 4, "support" ] ], summary(outcome.proposals.first)
    assert_equal "A great shark and its smaller kin circle the hull.", outcome.proposals.first.explanation
    assert_equal [ "model" ], outcome.proposals.map(&:source).uniq
    assert_equal [ [ ACOLYTE, "Not a sea creature." ] ], outcome.rejected.map { |r| [ r.id, r.reason ] }
    assert_empty outcome.dropped
  end

  test "drops malformed lineups" do
    response = lineups_response([ SHARK, { SHARK => 1 }, "Fine." ])
    response[:lineups] += [
      { lead_id: KNIGHT, entries: [ { id: KNIGHT, quantity: 1 } ], explanation: "  " },
      { lead_id: REEF, entries: [ { id: ACOLYTE, quantity: 1 } ], explanation: "Lead missing from entries." },
      "not a lineup"
    ]
    outcome = pick(response)

    assert_equal [ SHARK ], outcome.proposals.map(&:lead_id)
    assert_equal [ [ KNIGHT, [ "malformed_lineup" ] ], [ REEF, [ "malformed_lineup" ] ], [ nil, [ "malformed_lineup" ] ] ],
      outcome.dropped.map { |d| [ d.lead_id, d.codes ] }
  end

  test "an unreadable response gives no lineups" do
    outcome = pick("not json")

    assert_empty outcome.proposals
    assert_match "unreadable response from gemma4:26b", @log.string
  end

  test "a lineup repeating an earlier lead is dropped" do
    outcome = pick(lineups_response([ SHARK, { SHARK => 1 }, "One." ], [ SHARK, { SHARK => 1, REEF => 2 }, "Two." ]))

    assert_equal [ [ SHARK, 1, "lead" ] ], outcome.proposals.sole.entries.map { |e| [ e["id"], e["quantity"], e["role"] ] }
    assert_equal [ "duplicate_lead" ], outcome.dropped.sole.codes
  end

  test "keeps at most three lineups" do
    outcome = pick(lineups_response(
      [ SHARK, { SHARK => 1 }, "1" ], [ KNIGHT, { KNIGHT => 1 }, "2" ], [ REEF, { REEF => 1 }, "3" ], [ ACOLYTE, { ACOLYTE => 1 }, "4" ]
    ))

    assert_equal [ SHARK, KNIGHT, REEF ], outcome.proposals.map(&:lead_id)
  end

  # 4.3: validation and offered IDs

  test "a real catalog ID that was never offered is dropped as unoffered" do
    outcome = pick(lineups_response([ APE, { APE => 2 }, "Apes on deck." ], [ SHARK, { SHARK => 1 }, "Shark." ]))

    assert_equal [ SHARK ], outcome.proposals.map(&:lead_id)
    assert_equal [ APE, [ "unoffered_id" ] ], [ outcome.dropped.sole.lead_id, outcome.dropped.sole.codes ]
  end

  test "lineups that fail validation are dropped with their problem codes" do
    outcome = pick(lineups_response(
      [ SHARK, { SHARK => 1, KNIGHT => 1 }, "Over budget." ],
      [ ACOLYTE, { ACOLYTE => 9 }, "Too many." ],
      [ KNIGHT, { KNIGHT => 1, ACOLYTE => 2 }, "Fine." ]
    ))

    assert_equal [ KNIGHT ], outcome.proposals.map(&:lead_id)
    assert_equal [ [ SHARK, [ "over_budget" ] ], [ ACOLYTE, [ "too_many_creatures" ] ] ], outcome.dropped.map { |d| [ d.lead_id, d.codes ] }
  end

  test "Ollama errors propagate" do
    assert_raises(Ollama::Error) { pick(Ollama::Error.new("model not found")) }
  end

  # 6.1: repair rounds

  test "an over-budget lineup is sent back with its feedback and the corrected lineup is returned in its place" do
    outcome = pick(
      lineups_response([ SHARK, { SHARK => 1, KNIGHT => 1 }, "Shark and knight." ], [ KNIGHT, { KNIGHT => 1 }, "Knight." ]),
      lineups_response([ SHARK, { SHARK => 1, REEF => 4 }, "Shark and its kin." ]),
      config: generation_config(repair_rounds: 2)
    )

    assert_equal [ SHARK, KNIGHT ], outcome.proposals.map(&:lead_id), "the repaired lineup keeps first place"
    assert_equal [ [ SHARK, 1, "lead" ], [ REEF, 4, "support" ] ], summary(outcome.proposals.first)
    assert_equal "Shark and its kin.", outcome.proposals.first.explanation
    assert_empty outcome.dropped

    repair = @client.calls.second[:messages]
    assert_equal %w[ system user assistant user ], repair.map { |message| message[:role] }
    feedback = repair.last[:content]
    assert_match "Lineup led by #{SHARK}:", feedback
    assert_match "\"code\":\"over_budget\"", feedback
    assert_match "\"remaining_xp\":-250", feedback
    assert_no_match "Lineup led by #{KNIGHT}", feedback, "only failing lineups are sent back"
  end

  test "unoffered IDs are part of the repair feedback" do
    pick(lineups_response([ APE, { APE => 2 }, "Apes." ]), lineups_response, config: generation_config(repair_rounds: 1))

    assert_match "\"code\":\"unoffered_id\"", @client.calls.second[:messages].last[:content]
  end

  test "a lineup still invalid after the last repair round is dropped" do
    over = lineups_response([ SHARK, { SHARK => 2 }, "Two sharks." ])
    outcome = pick(over, over, over, config: generation_config(repair_rounds: 2))

    assert_empty outcome.proposals
    assert_equal 3, @client.calls.size
    assert_equal [ SHARK, [ "over_budget" ] ], [ outcome.dropped.sole.lead_id, outcome.dropped.sole.codes ]
  end

  test "no repair request when every lineup is valid" do
    pick(lineups_response([ KNIGHT, { KNIGHT => 1 }, "Knight." ]), config: generation_config(repair_rounds: 2))

    assert_equal 1, @client.calls.size
  end

  test "a model failure during repair keeps the lineups that are already valid" do
    outcome = pick(
      lineups_response([ KNIGHT, { KNIGHT => 1 }, "Knight." ], [ SHARK, { SHARK => 2 }, "Two sharks." ]),
      Ollama::Timeout.new("slow"),
      config: generation_config(repair_rounds: 2)
    )

    assert_equal [ KNIGHT ], outcome.proposals.map(&:lead_id)
    assert_match "stopped repairing lineups: slow", @log.string
  end

  # 6.2: deadline

  test "each request's timeout is the time left before the deadline" do
    now = 0.0
    clock = -> { now }
    first = ->(**) { now = 25.0; lineups_response([ SHARK, { SHARK => 2 }, "Two sharks." ]) }
    pick(first, lineups_response([ SHARK, { SHARK => 1 }, "One shark." ]),
      config: generation_config(repair_rounds: 1, deadline_seconds: 60), clock: clock)

    assert_equal [ 60, 35 ], @client.calls.map { |call| call[:timeout] }
  end

  test "the run stops at the deadline and reports it when no lineup is valid" do
    now = 0.0
    first = ->(**) { now = 61.0; lineups_response([ SHARK, { SHARK => 2 }, "Two sharks." ]) }
    error = assert_raises(Encounters::ModelPicker::Stopped) do
      pick(first, config: generation_config(repair_rounds: 2, deadline_seconds: 60), clock: -> { now })
    end

    assert_equal "deadline", error.reason
    assert_equal 1, @client.calls.size
  end

  test "the deadline during repair keeps the valid lineups" do
    now = 0.0
    first = ->(**) { now = 61.0; lineups_response([ KNIGHT, { KNIGHT => 1 }, "Knight." ], [ SHARK, { SHARK => 2 }, "Two." ]) }
    outcome = pick(first, config: generation_config(repair_rounds: 2, deadline_seconds: 60), clock: -> { now })

    assert_equal [ KNIGHT ], outcome.proposals.map(&:lead_id)
    assert_equal [ "over_budget" ], outcome.dropped.sole.codes
  end

  # 4.4: logging

  test "logs rejected candidates and dropped lineups with their problem codes" do
    pick(lineups_response([ SHARK, { SHARK => 2 }, "Two sharks." ], rejected: [ [ KNIGHT, "Land-bound." ] ]))

    assert_match "rejected #{KNIGHT} (Land-bound.)", @log.string
    assert_match "dropped a lineup led by \"#{SHARK}\": over_budget", @log.string
  end
end
