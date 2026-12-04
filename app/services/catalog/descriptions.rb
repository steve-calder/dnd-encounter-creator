module Catalog
  # Loads the curated creature descriptions (db/data/monster_descriptions.json):
  # hand-written behavior, habitat, and feature prose plus habitat tags, keyed by
  # creature name. Same-name variants (2014 and 2024) share one entry. The SRD
  # dataset itself stays verbatim; Catalog::Importer merges these in.
  class Descriptions
    DEFAULT_PATH = Rails.root.join("db/data/monster_descriptions.json")

    # Terrain categories from the 2024 Monster Manual, plus "any".
    HABITATS = %w[ any arctic coastal desert forest grassland hill mountain planar swamp underdark underwater urban ].freeze

    Entry = Data.define(:description, :habitats)

    class Invalid < StandardError; end

    def self.load(path = DEFAULT_PATH)
      document = JSON.parse(File.read(path))
      raise Invalid, "#{path}: not a descriptions document" unless document.is_a?(Hash) && document["creatures"].is_a?(Hash)

      new(document["creatures"], path: path)
    rescue JSON::ParserError => e
      raise Invalid, "#{path}: invalid JSON (#{e.message})"
    rescue Errno::ENOENT
      raise Invalid, "#{path}: file not found"
    end

    def initialize(creatures, path: nil)
      @entries = creatures.to_h { |name, entry| [ name, build_entry(name, entry, path) ] }.freeze
    end

    def names = @entries.keys

    # The entry for a creature name, or nil when it has none.
    def for(name) = @entries[name]

    private
      def build_entry(name, entry, path)
        description = entry["description"] if entry.is_a?(Hash)
        habitats = entry["habitats"] if entry.is_a?(Hash)

        raise Invalid, "#{path}: #{name}: description must be non-empty text" unless description.is_a?(String) && description.strip.present?
        unless habitats.is_a?(Array) && habitats.any? && (habitats - HABITATS).empty?
          raise Invalid, "#{path}: #{name}: habitats must be a non-empty list from #{HABITATS.join(", ")}"
        end

        Entry.new(description: description.strip, habitats: habitats.uniq)
      end
  end
end
