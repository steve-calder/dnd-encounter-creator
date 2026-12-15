module Encounters
  # Runs one generation request end to end: budget from the party, vector search
  # with the scene text only (capped at the budget, limited to the chosen terrains), lineup proposals from the
  # picker, validation of every proposal, then the full catalog records for the
  # lineups that pass. Shared by EncountersController and encounters:generate.
  #
  # Ollama::Error and Catalog::SearchUnavailable propagate; callers turn them
  # into recoverable errors. Search and picker are injected so tests (and the v2
  # model picker) can replace them.
  #
  # A picker returns proposals (each with lead_id, entries, source, and
  # explanation), either as a list or as an object with #proposals and
  # #fallback_reason when it fell back from the model to the rules.
  class Generator
    SEARCH_LIMIT = Catalog::MonsterSearch::MAX_LIMIT
    # A shown lineup spending less than this share of the budget says how much is unused.
    SHORTFALL_SPEND = 0.75

    LineupEntry = Data.define(:monster, :quantity, :role) do
      def lead? = role == "lead"
      def subtotal = monster.xp * quantity
    end

    Lineup = Data.define(:lead, :entries, :evaluation, :source, :explanation) do
      def model? = source == "model"
      def total_xp = evaluation.total_xp
      def budget = evaluation.budget
      def unused_xp = evaluation.remaining_xp
      def spend = total_xp.fdiv(budget)
      def shortfall? = spend < SHORTFALL_SPEND
      def monsters = entries.map(&:monster)
    end

    Result = Data.define(:budget, :candidates, :lineups, :fallback_reason) do
      def fell_back? = fallback_reason.present?
    end

    DEFAULT_SEARCH = lambda do |query:, max_xp:, habitats:|
      Catalog::MonsterSearch.vector(query: query, max_xp: max_xp, habitats: habitats, limit: SEARCH_LIMIT)
    end

    class << self
      attr_writer :default

      # The generator controllers and tasks use; tests may replace it.
      def default
        @default ||= new(picker: FallbackPicker.new)
      end
    end

    def initialize(search: DEFAULT_SEARCH, picker: RulePicker, logger: Rails.logger)
      @search = search
      @picker = picker
      @logger = logger
    end

    def call(request)
      raise ArgumentError, "invalid request: #{request.errors.full_messages.to_sentence}" unless request.valid?

      budget = XpBudget.for(levels: request.party_levels, difficulty: request.difficulty)
      candidates = @search.call(query: request.scene_text, max_xp: budget, habitats: request.terrains)
      picks = @picker.call(request: request, candidates: candidates, budget: budget)
      proposals = picks.respond_to?(:proposals) ? picks.proposals : picks
      fallback_reason = picks.respond_to?(:fallback_reason) ? picks.fallback_reason : nil

      valid = proposals.filter_map { |proposal| evaluate(proposal, budget, request.party_size) }
      records = Monster.in(_id: valid.flat_map { |proposal, _| proposal.entries.map { |entry| entry["id"] } }.uniq).index_by(&:id)

      lineups = valid.map { |proposal, evaluation| lineup(proposal, evaluation, records) }
      Result.new(budget: budget, candidates: candidates, lineups: lineups, fallback_reason: fallback_reason)
    end

    private
      def evaluate(proposal, budget, party_size)
        evaluation = LineupEvaluation.call(entries: proposal.entries, budget: budget, party_size: party_size)
        return [ proposal, evaluation ] if evaluation.valid?

        @logger.warn("Encounters::Generator dropped an invalid lineup led by #{proposal.lead_id}: #{evaluation.problems.map(&:code).join(", ")}")
        nil
      end

      def lineup(proposal, evaluation, records)
        entries = proposal.entries.map do |entry|
          LineupEntry.new(monster: records.fetch(entry["id"]), quantity: entry["quantity"], role: entry["role"])
        end
        Lineup.new(lead: entries.find(&:lead?)&.monster, entries: entries, evaluation: evaluation,
          source: proposal.source, explanation: proposal.explanation)
      end
  end
end
