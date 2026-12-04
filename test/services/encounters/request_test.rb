require "test_helper"

class Encounters::RequestTest < ActiveSupport::TestCase
  SCENE = "Sea creatures attack a boat in rough seas."

  def request(levels: "5, 5, 5", scene: SCENE, difficulty: "moderate", terrains: [])
    Encounters::Request.new(levels: levels, scene: scene, difficulty: difficulty, terrains: terrains)
  end

  def errors_on(attribute, **input)
    req = request(**input)
    assert_not req.valid?
    req.errors[attribute]
  end

  test "parses levels separated by commas or spaces" do
    assert_equal [ 5, 5, 5 ], request(levels: "5, 5, 5").party_levels
    assert_equal [ 3, 4, 12 ], request(levels: " 3 4,12 ").party_levels
    assert request.valid?
    assert_equal 3, request.party_size
  end

  test "defaults to Moderate" do
    assert_equal "moderate", Encounters::Request.new.difficulty
  end

  test "difficulty is case-insensitive" do
    assert request(difficulty: "HIGH").valid?
    assert_equal :high, request(difficulty: "HIGH").difficulty_key
  end

  test "rejects an out-of-range level and names it" do
    assert_equal [ "21 is not a valid level; use whole numbers from 1 to 20" ], errors_on(:levels, levels: "5 21")
  end

  test "rejects fractional and word levels without rounding" do
    assert_match "5.5", errors_on(:levels, levels: "5.5").first
    assert_match "five", errors_on(:levels, levels: "five, 0").first
    assert_nil request(levels: "5.5").party_levels
  end

  test "rejects an empty party" do
    assert_equal [ "must list at least one character level" ], errors_on(:levels, levels: " , ")
  end

  test "rejects more than 10 characters" do
    assert_match "at most 10", errors_on(:levels, levels: ([ 3 ] * 11).join(",")).first
  end

  test "rejects a blank or overlong scene" do
    assert_equal [ "can't be blank" ], errors_on(:scene, scene: "   ")
    assert_match "maximum is 1000", errors_on(:scene, scene: "a" * 1_001).first
    assert request(scene: "a" * 1_000).valid?
  end

  test "terrains are normalized, deduplicated, and in canonical order" do
    assert_equal [ "coastal", "underwater" ], Encounters::Request.new(terrains: [ "Coastal", "underwater", "coastal", "" ]).terrains
    assert_equal [ "coastal" ], Encounters::Request.new(terrains: "coastal").terrains
    assert_equal [], Encounters::Request.new.terrains
    assert Encounters::Request.new(levels: "5", scene: SCENE, terrains: [ "underwater", "coastal" ]).valid?
  end

  test "rejects unknown terrains and the any tag" do
    assert_equal [ "\"sky\" is not a known terrain" ], errors_on(:terrains, terrains: [ "sky", "coastal" ])
    assert_equal [ "\"any\" is not a known terrain" ], errors_on(:terrains, terrains: [ "any" ])
  end

  test "rejects an unknown difficulty" do
    assert_equal [ "must be Low, Moderate, or High" ], errors_on(:difficulty, difficulty: "Deadly")
  end
end
