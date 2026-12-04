module Encounters
  # A DM's generation request as entered in the form: character levels as text
  # ("5, 5, 5"), a scene description, optional terrains (habitat tags), and a
  # difficulty. Parses and validates the input without rounding or guessing;
  # errors are attached per attribute so the form can show them inline.
  class Request
    include ActiveModel::Model
    include ActiveModel::Attributes

    MAX_CHARACTERS = 10
    MAX_SCENE_LENGTH = 1_000
    DEFAULT_DIFFICULTY = "moderate"
    # Habitat tags a DM can choose; "any" is a creature tag, not a place.
    TERRAINS = (Catalog::Descriptions::HABITATS - [ "any" ]).freeze

    attribute :levels, :string, default: ""
    attribute :scene, :string, default: ""
    attribute :difficulty, :string, default: DEFAULT_DIFFICULTY

    validate :validate_levels, :validate_scene, :validate_difficulty, :validate_terrains

    # Lowercased, deduplicated, and in canonical order, so the same choices always
    # give the same search filter. Accepts a single string or a list.
    def terrains=(value)
      chosen = Array(value).map { |terrain| terrain.to_s.strip.downcase }.compact_blank.uniq
      known, unknown = chosen.partition { |terrain| TERRAINS.include?(terrain) }
      @terrains = TERRAINS.select { |terrain| known.include?(terrain) } + unknown
    end

    def terrains = @terrains || []

    # Character levels as integers, or nil when any entry is not a whole number.
    def party_levels
      entries = level_entries
      entries.map { |entry| Integer(entry, 10) } if entries.all? { |entry| entry.match?(/\A\d+\z/) }
    end

    def party_size = level_entries.size

    def scene_text = scene.to_s.strip

    def difficulty_key = XpBudget.difficulty_key(difficulty)

    private
      def level_entries
        levels.to_s.split(/[\s,]+/).compact_blank
      end

      def validate_levels
        entries = level_entries
        return errors.add(:levels, "must list at least one character level") if entries.empty?
        if entries.size > MAX_CHARACTERS
          return errors.add(:levels, "can list at most #{MAX_CHARACTERS} characters, got #{entries.size}")
        end

        invalid = entries.reject { |entry| entry.match?(/\A\d+\z/) && XpBudget::TABLE.key?(entry.to_i) }
        return if invalid.empty?

        errors.add(:levels, "#{invalid.to_sentence} #{invalid.one? ? "is not a valid level" : "are not valid levels"}; " \
          "use whole numbers from 1 to 20")
      end

      def validate_scene
        if scene_text.empty?
          errors.add(:scene, "can't be blank")
        elsif scene_text.length > MAX_SCENE_LENGTH
          errors.add(:scene, "is too long (#{scene_text.length} characters; the maximum is #{MAX_SCENE_LENGTH})")
        end
      end

      def validate_terrains
        unknown = terrains - TERRAINS
        return if unknown.empty?

        errors.add(:terrains, "#{unknown.map(&:inspect).to_sentence} #{unknown.one? ? "is not a known terrain" : "are not known terrains"}")
      end

      def validate_difficulty
        difficulty_key
      rescue XpBudget::InvalidDifficulty
        errors.add(:difficulty, "must be Low, Moderate, or High")
      end
  end
end
