module Encounters
  # Binds the model picker's checks to one validated request: the budget and
  # party size come from Rails, never from the model, and a lineup may use only
  # creatures the model has been shown (the scene shortlist plus anything its own
  # searches returned). The same check backs repair feedback, the
  # evaluate_lineup tool, and final validation inside the picker.
  #
  #   tools = Encounters::ModelTools.new(request: generation, budget: 2250, candidates: shortlist)
  #   tools.evaluate([ { "id" => "srd-2014--giant-shark", "quantity" => 1 } ]).to_h
  #   tools.call("evaluate_lineup", { "entries" => [ ... ] })   # a model tool call
  class ModelTools
    ENTRIES_PARAMETER = {
      type: "array",
      items: { type: "object", properties: { id: { type: "string" }, quantity: { type: "integer" } }, required: %w[ id quantity ] }
    }.freeze

    DEFINITIONS = {
      "evaluate_lineup" => {
        type: "function",
        function: {
          name: "evaluate_lineup",
          description: "Check a lineup against the encounter's XP budget and creature cap. Returns the total XP, budget, " \
            "remaining XP, creature count, creature cap, and any problems. Call it for every lineup before your final " \
            "answer and fix any problems it reports.",
          parameters: { type: "object", properties: { entries: ENTRIES_PARAMETER }, required: %w[ entries ] }
        }
      }
    }.freeze

    # A lineup check: LineupEvaluation's result plus unoffered_id problems.
    Check = Data.define(:evaluation, :unoffered) do
      def problems = unoffered + evaluation.problems
      def valid? = problems.empty?
      def to_h = evaluation.to_h.merge(valid: valid?, problems: problems.map(&:to_h))
    end

    attr_reader :request, :budget, :offered_ids

    def initialize(request:, budget:, candidates:)
      @request = request
      @budget = budget
      @offered_ids = Set.new
      offer(candidates)
    end

    # Records candidates as shown to the model, so lineups may use them.
    def offer(candidates)
      offered_ids.merge(candidates.map(&:id))
      candidates
    end

    # Ollama tool definitions for the named tools, in order.
    def definitions(names)
      names.map { |name| DEFINITIONS.fetch(name) }
    end

    # Runs one model tool call and returns its JSON-ready result. Arguments
    # other than the tool's own are ignored, so the model can't change the
    # budget or party.
    def call(name, arguments)
      arguments = parse_arguments(arguments)
      case name
      when "evaluate_lineup" then evaluate(arguments["entries"]).to_h
      else { error: "Unknown tool #{name.inspect}. Available tools: #{DEFINITIONS.keys.join(", ")}." }
      end
    end

    def evaluate(entries)
      Check.new(
        evaluation: LineupEvaluation.call(entries: entries, budget: budget, party_size: request.party_size),
        unoffered: unoffered_problems(entries)
      )
    end

    private
      def parse_arguments(arguments)
        arguments = JSON.parse(arguments) if arguments.is_a?(String)
        arguments.is_a?(Hash) ? arguments.stringify_keys : {}
      rescue JSON::ParserError
        {}
      end

      def unoffered_problems(entries)
        return [] unless entries.is_a?(Array)

        ids = entries.filter_map { |entry| entry["id"] || entry[:id] if entry.is_a?(Hash) }
        ids.select { |id| id.is_a?(String) && id.present? && !offered_ids.include?(id) }.uniq.map do |id|
          LineupEvaluation::Problem.new(code: "unoffered_id", id: id,
            message: "#{id} was not offered; use only creatures from the candidate list or your own searches.")
        end
      end
  end
end
