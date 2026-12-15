module Encounters
  # The default picker: asks the model picker first and falls back to the rules
  # picker for the whole page when the model produces no valid lineup, can't be
  # reached, or runs out of turns or time. Model and rules lineups never mix.
  #
  # Search embeds the scene before any picker runs, so an Ollama::Error raised
  # here came from the generation model, not the embedding model; embedding
  # failures still reach the caller as recoverable errors.
  #
  # Returns Picks: the proposals, the fallback reason (nil when the model's
  # lineups are used), and the model's Outcome when there was one.
  class FallbackPicker
    Picks = Data.define(:proposals, :fallback_reason, :model_outcome)

    REASONS = {
      "no_valid_lineup" => "the model didn't propose a valid lineup",
      "model_unavailable" => "the generation model couldn't be reached",
      "turn_limit" => "the model used up its turns without finishing",
      "deadline" => "the model didn't respond in time"
    }.freeze

    def self.reason_message(reason) = REASONS.fetch(reason.to_s, reason.to_s.humanize(capitalize: false))

    def initialize(model: ModelPicker, rules: RulePicker, logger: Rails.logger)
      @model = model
      @rules = rules
      @logger = logger
    end

    def call(request:, candidates:, budget:)
      return Picks.new(proposals: [], fallback_reason: nil, model_outcome: nil) if candidates.empty?

      outcome = @model.call(request: request, candidates: candidates, budget: budget)
      return Picks.new(proposals: outcome.proposals, fallback_reason: nil, model_outcome: outcome) if outcome.proposals.any?

      fallback("no_valid_lineup", request, candidates, budget, outcome: outcome)
    rescue ModelPicker::Stopped => e
      fallback(e.reason, request, candidates, budget, detail: e.message)
    rescue Ollama::Timeout => e
      fallback("deadline", request, candidates, budget, detail: e.message)
    rescue Ollama::Error => e
      fallback("model_unavailable", request, candidates, budget, detail: e.message)
    end

    private
      def fallback(reason, request, candidates, budget, outcome: nil, detail: nil)
        @logger.warn("Encounters::FallbackPicker used the rules picker: #{reason}#{" (#{detail})" if detail}")
        proposals = @rules.call(request: request, candidates: candidates, budget: budget)
        Picks.new(proposals: proposals, fallback_reason: reason, model_outcome: outcome)
      end
  end
end
