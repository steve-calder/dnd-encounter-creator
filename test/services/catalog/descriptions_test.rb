require "test_helper"

class Catalog::DescriptionsTest < ActiveSupport::TestCase
  def write_descriptions(document)
    file = Tempfile.new([ "descriptions", ".json" ])
    file.write(JSON.generate(document))
    file.close
    @tempfiles = [ *@tempfiles, file ]
    file.path
  end

  teardown { @tempfiles&.each(&:unlink) }

  def entry(description: "A creature.", habitats: [ "forest" ])
    { "description" => description, "habitats" => habitats }
  end

  test "loads entries by creature name" do
    descriptions = Catalog::Descriptions.load(descriptions_fixture_path)
    shark = descriptions.for("Giant Shark")

    assert_match "open-ocean predator", shark.description
    assert_equal [ "underwater", "coastal" ], shark.habitats
    assert_nil descriptions.for("Frog")
  end

  test "the committed descriptions cover exactly the dataset's creatures" do
    descriptions = Catalog::Descriptions.load
    names = Catalog::Dataset.load.monsters.map { |raw| raw["name"] }.uniq

    assert_equal names.sort, descriptions.names.sort
  end

  test "rejects a document without a creatures object" do
    path = write_descriptions("Giant Shark" => entry)

    error = assert_raises(Catalog::Descriptions::Invalid) { Catalog::Descriptions.load(path) }
    assert_includes error.message, "not a descriptions document"
  end

  test "rejects a blank description" do
    path = write_descriptions("creatures" => { "Frog" => entry(description: "  ") })

    error = assert_raises(Catalog::Descriptions::Invalid) { Catalog::Descriptions.load(path) }
    assert_includes error.message, "Frog: description must be non-empty text"
  end

  test "rejects habitats outside the vocabulary" do
    [ [], [ "sky" ], "forest" ].each do |habitats|
      path = write_descriptions("creatures" => { "Frog" => entry(habitats: habitats) })

      error = assert_raises(Catalog::Descriptions::Invalid) { Catalog::Descriptions.load(path) }
      assert_includes error.message, "Frog: habitats must be a non-empty list"
    end
  end
end
