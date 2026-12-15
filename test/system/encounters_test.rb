require "application_system_test_case"

class EncountersTest < ApplicationSystemTestCase
  setup do
    Catalog::Importer.new(dataset: Catalog::Dataset.load(srd_fixture_path), descriptions: descriptions_fixture).call
    stub_search(candidates("srd-2014--giant-shark", "srd-2014--reef-shark", "srd-2014--knight"))
  end

  test "the submit button shows a waiting label, and the form still submits" do
    visit root_path

    button = find("input[type=submit][value='Generate encounter']")
    assert_equal "Generating...", button["data-turbo-submits-with"]

    fill_in "levels", with: "5, 5, 5"
    fill_in "scene", with: "Three PCs on a boat face sea creatures in rough seas."
    button.click

    assert_selector "h3", text: "Recommended: Giant Shark lineup"
    assert_field "levels", with: "5, 5, 5"
  end
end
