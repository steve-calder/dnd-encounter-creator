module Encounters
  # Runs the rules picker and the model picker on the same search results for a
  # fixed set of scenes and prints both, to judge whether the model earns its
  # cost: its lineups, explanations, the candidates it rejected, and whether it
  # fell back to rules. Used by bin/rails encounters:compare_pickers.
  class PickerComparison
    Scene = Data.define(:title, :levels, :difficulty, :text, :terrains)

    SCENES = [
      Scene.new(title: "Boat in rough seas", levels: "5 5 5", difficulty: "moderate", terrains: [],
        text: "Three level-5 PCs are on a boat and encountering a challenge of sea creatures in rough seas. " \
          "The PCs are a fighter, wizard, and druid. The goal is to survive en route to their destination."),
      Scene.new(title: "Forest road ambush", levels: "3 3 3 3", difficulty: "high", terrains: [],
        text: "Wolves and goblins ambush travelers on a narrow forest road at dusk."),
      Scene.new(title: "Crypt", levels: "7 6 7", difficulty: "high", terrains: [],
        text: "Undead rise from a crypt beneath a ruined chapel as the party searches the tombs."),
      Scene.new(title: "Frozen mountain pass", levels: "5 5 5", difficulty: "moderate", terrains: [],
        text: "A blizzard sweeps a frozen mountain pass while something hunts the party in the snow."),
      Scene.new(title: "Sea with a tentacled monster", levels: "5 5 5", difficulty: "moderate", terrains: [],
        text: "Out at sea, a tentacled monster rises beside the ship while its smaller kin climb the hull.")
    ].freeze

    def initialize(search: Generator::DEFAULT_SEARCH, rules: RulePicker, model: FallbackPicker.new, io: $stdout,
      clock: ModelPicker::MONOTONIC_CLOCK)
      @search = search
      @rules = rules
      @model = model
      @io = io
      @clock = clock
    end

    def run(scenes = SCENES)
      scenes.each { |scene| compare(scene) }
    end

    def compare(scene)
      request = Request.new(levels: scene.levels, scene: scene.text, difficulty: scene.difficulty, terrains: scene.terrains)
      budget = XpBudget.for(levels: request.party_levels, difficulty: request.difficulty)
      candidates = @search.call(query: request.scene_text, max_xp: budget, habitats: request.terrains)

      @io.puts "== #{scene.title}: levels #{request.party_levels.join(", ")}, #{scene.difficulty.capitalize}, #{delimited(budget)} XP"
      @io.puts "   #{scene.text}"
      @io.puts "   Terrain: #{request.terrains.join(", ")}" if request.terrains.any?

      @io.puts "-- RULES"
      print_lineups(@rules.call(request: request, candidates: candidates, budget: budget), request, budget)

      started = @clock.call
      picks = @model.call(request: request, candidates: candidates, budget: budget)
      @io.puts format("-- MODEL (%.1f s)", @clock.call - started)
      if picks.fallback_reason
        @io.puts "   Fell back to rules: #{FallbackPicker.reason_message(picks.fallback_reason)}."
      else
        print_lineups(picks.proposals, request, budget)
      end
      print_outcome(picks.model_outcome, candidates)
      @io.puts
    end

    private
      def print_lineups(proposals, request, budget)
        @io.puts "   (no lineups)" if proposals.empty?
        proposals.each_with_index do |proposal, index|
          evaluation = LineupEvaluation.call(entries: proposal.entries, budget: budget, party_size: request.party_size)
          creatures = evaluation.entries.map { |entry| "#{entry.quantity} #{entry.name}" }.join(", ")
          status = evaluation.valid? ? "" : "  INVALID: #{evaluation.problems.map(&:code).join(", ")}"
          @io.puts "   #{index + 1}. #{creatures} = #{delimited(evaluation.total_xp)} XP#{status}"
          @io.puts "      #{proposal.explanation}" if proposal.explanation.present?
        end
      end

      def print_outcome(outcome, candidates)
        return unless outcome

        names = candidates.to_h { |candidate| [ candidate.id, candidate.name ] }
        outcome.rejected.each { |rejection| @io.puts "   rejected #{names.fetch(rejection.id, rejection.id)}: #{rejection.reason}" }
        outcome.dropped.each { |dropped| @io.puts "   dropped #{names.fetch(dropped.lead_id, dropped.lead_id.inspect)} lineup: #{dropped.codes.join(", ")}" }
      end

      def delimited(number) = ActiveSupport::NumberHelper.number_to_delimited(number)
  end
end
