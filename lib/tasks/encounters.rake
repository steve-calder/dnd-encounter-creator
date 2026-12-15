namespace :encounters do
  # Environment variables, not rake arguments: rake splits arguments on commas,
  # which appear in both level lists and scene text.
  desc 'Generate lineups like the web page: bin/rails encounters:generate LEVELS="5 5 5" DIFFICULTY=moderate SCENE="..." [TERRAIN="underwater coastal"]'
  task generate: :environment do
    generation = Encounters::Request.new(levels: ENV.fetch("LEVELS", ""), scene: ENV.fetch("SCENE", ""),
      difficulty: ENV.fetch("DIFFICULTY", Encounters::Request::DEFAULT_DIFFICULTY), terrains: ENV.fetch("TERRAIN", "").split(/[\s,]+/))
    abort "Invalid request:\n#{generation.errors.full_messages.map { |message| "  - #{message}" }.join("\n")}" unless generation.valid?

    result = Encounters::Generator.default.call(generation)
    delimited = ->(number) { ActiveSupport::NumberHelper.number_to_delimited(number) }

    puts "Budget: #{delimited.(result.budget)} XP (#{generation.difficulty_key.to_s.capitalize}, levels #{generation.party_levels.join(", ")})"
    puts "Scene: #{generation.scene_text}"
    puts "Terrain: #{generation.terrains.map(&:capitalize).join(", ")} (plus creatures found anywhere)" if generation.terrains.any?
    puts "Picked by rules: #{Encounters::FallbackPicker.reason_message(result.fallback_reason)}." if result.fell_back?
    if result.lineups.empty?
      more_terrain = generation.terrains.any? ? ", or more terrains (or none)" : ""
      puts "\nNo lineup fits this scene within #{delimited.(result.budget)} XP. Try a broader scene or a higher difficulty#{more_terrain}."
    end

    result.lineups.each_with_index do |lineup, index|
      puts "\n#{index.zero? ? "Recommended" : "Alternative"}: #{lineup.lead.name} lineup"
      puts "  #{lineup.explanation}" if lineup.explanation.present?
      lineup.entries.each do |entry|
        puts format("  %2d x %-30s %-26s %6s XP each  %7s XP%s", entry.quantity, entry.monster.name, entry.monster.book,
          delimited.(entry.monster.xp), delimited.(entry.subtotal), entry.lead? ? "  (lead)" : "")
      end
      unused = lineup.shortfall? ? "  (#{delimited.(lineup.unused_xp)} XP unused)" : ""
      puts "  Total #{delimited.(lineup.total_xp)} / #{delimited.(lineup.budget)} XP#{unused}"
    end
  rescue Ollama::Error => e
    abort "Generation failed: couldn't reach the embedding model. #{e.message} Start Ollama and try again."
  rescue Catalog::SearchUnavailable => e
    abort "Generation failed: #{e.message}"
  end

  desc "Run the rules picker and the model picker on fixed scenes and print both (needs Ollama and the generation model)"
  task compare_pickers: :environment do
    Encounters::PickerComparison.new.run
  rescue Ollama::Error, Catalog::SearchUnavailable => e
    abort "Comparison failed: #{e.message}"
  end
end
