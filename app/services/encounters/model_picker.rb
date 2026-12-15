module Encounters
  # v2 lineup picker: a local Ollama model proposes up to three lineups from the
  # scene, the party, and the scene's search shortlist, each with a short
  # explanation of its thematic fit. Rails checks every lineup (ModelTools) and
  # keeps only valid ones; the model is never trusted with XP, IDs, or counts.
  #
  # Lineups that fail the check go back to the model with the check's feedback
  # for up to config.repair_rounds rounds; a corrected lineup takes the place of
  # the one it fixes, so the recommended lineup stays first. Every request's
  # timeout is the time left before config.deadline_seconds.
  #
  # Returns an Outcome: the valid proposals (recommended first), the candidates
  # the model rejected and why, and the lineups dropped with their problem codes.
  # When the first request fails, or the deadline passes before any lineup is
  # valid, Ollama::Error or Stopped propagates so the caller can fall back to the
  # rules picker; once a lineup is valid, later failures only end the repairs.
  #
  #   Encounters::ModelPicker.call(request: generation, candidates: shortlist, budget: 2250)
  class ModelPicker
    MAX_LINEUPS = 3
    MAX_TRAITS = 4

    Proposal = Data.define(:lead_id, :entries, :explanation) do
      def source = "model"
    end
    Rejection = Data.define(:id, :reason)
    Dropped = Data.define(:lead_id, :codes)
    Outcome = Data.define(:proposals, :rejected, :dropped)

    # The run hit a bound before producing lineups; reason is "turn_limit" or "deadline".
    class Stopped < StandardError
      attr_reader :reason

      def initialize(reason, message = nil)
        @reason = reason
        super(message || "model picker stopped: #{reason}")
      end
    end

    ENTRY_SCHEMA = {
      type: "object",
      properties: { id: { type: "string" }, quantity: { type: "integer" } },
      required: %w[ id quantity ]
    }.freeze

    RESPONSE_SCHEMA = {
      type: "object",
      properties: {
        lineups: {
          type: "array", maxItems: MAX_LINEUPS,
          items: {
            type: "object",
            properties: { lead_id: { type: "string" }, entries: { type: "array", items: ENTRY_SCHEMA }, explanation: { type: "string" } },
            required: %w[ lead_id entries explanation ]
          }
        },
        rejected: {
          type: "array",
          items: { type: "object", properties: { id: { type: "string" }, reason: { type: "string" } }, required: %w[ id reason ] }
        }
      },
      required: %w[ lineups rejected ]
    }.freeze

    INSTRUCTIONS = <<~TEXT.freeze
      You build D&D 5e (2024 rules) combat encounters for a Dungeon Master.
      Pick monsters ONLY from the candidate table, by id. Rules:
      - Total XP (the sum of XP times quantity) must not exceed the XP budget. Aim for 75 to 100 percent of it.
      - The total number of creatures must not exceed the creature cap.
      - Use at most one creature with the same name.
      - Each lineup has one lead creature (lead_id, which must also be one of its entries), and different lineups have different leads.
      - Prefer creatures that fit the scene: where it happens, whether they can plausibly reach the party, and the encounter's goal.
        The candidates are in search-rank order, but the ranking is noisy; leave out creatures that do not fit.
      Return up to #{MAX_LINEUPS} lineups, best first. Give each a one to three sentence explanation of why the creatures fit the scene
      and each other. Describe thematic fit only: no rules, mechanics, maps, initiative, or tactics.
      Also list tempting candidates you rejected because they do not fit, each with a short reason.
    TEXT

    TOOL_INSTRUCTIONS = <<~TEXT.freeze
      You can call tools. Call evaluate_lineup for every lineup before your final answer, fix any problems it reports,
      and use its remaining XP to get close to the budget. When every lineup passes, say that you are done.
    TEXT

    FINALIZE = "Give your final answer now as JSON: only lineups that passed evaluate_lineup, best first, each with its " \
      "explanation, plus the candidates you rejected."

    # No tools yet: the app runs C1 (one structured request plus Rails repair).
    # D1 turns on evaluate_lineup once its tests and comparison are done.
    DEFAULT_TOOLS = [].freeze

    def self.call(**) = new.call(**)

    MONOTONIC_CLOCK = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }

    # tools: names of the model tools to offer (see ModelTools::DEFINITIONS); with
    # none, the model answers in one structured request and only Rails repairs.
    def initialize(client: nil, config: GenerationConfig.current, logger: Rails.logger, clock: MONOTONIC_CLOCK, tools: DEFAULT_TOOLS)
      @client = client || Ollama::Client.new(base_url: config.ollama_url)
      @config = config
      @logger = logger
      @clock = clock
      @tool_names = tools
    end

    def call(request:, candidates:, budget:)
      @started_at = clock.call
      @turns = 0
      tools = ModelTools.new(request: request, budget: budget, candidates: candidates)
      messages = [
        { role: "system", content: @tool_names.any? ? "#{INSTRUCTIONS}\n#{TOOL_INSTRUCTIONS}" : INSTRUCTIONS },
        { role: "user", content: scene_prompt(request, budget, candidates) }
      ]
      content = @tool_names.any? ? converse(messages, tools) : answer(messages)
      lineups, rejected, dropped = parse(content)
      log_rejected(rejected)

      slots = lineups.map { |lineup| [ lineup, tools.evaluate(lineup[:entries]) ] }
      repair(slots, messages, tools)

      proposals = slots.filter_map do |lineup, check|
        Proposal.new(lead_id: lineup[:lead_id], entries: lineup[:entries], explanation: lineup[:explanation]) if check.valid?
      end
      dropped += slots.reject { |_, check| check.valid? }.map { |lineup, check| Dropped.new(lead_id: lineup[:lead_id], codes: check.problems.map(&:code)) }
      dropped.each { |entry| logger.warn("Encounters::ModelPicker dropped a lineup led by #{entry.lead_id.inspect}: #{entry.codes.join(", ")}") }
      Outcome.new(proposals: proposals, rejected: rejected, dropped: dropped)
    end

    private
      attr_reader :client, :config, :logger, :clock

      # One structured-output request; the reply is appended to the conversation.
      def answer(messages)
        content = chat(messages, format: RESPONSE_SCHEMA)["content"]
        messages << { role: "assistant", content: content.to_s }
        content
      end

      # Tool turns until the model stops calling tools, then one finalize request
      # for the structured answer. A request never carries both tools and a
      # format: with both, the model ignores the tools (spike, design.md).
      def converse(messages, tools)
        definitions = tools.definitions(@tool_names)
        loop do
          reply = chat(messages, tools: definitions)
          calls = Array(reply["tool_calls"])
          messages << { role: "assistant", content: reply["content"].to_s, tool_calls: calls.presence }.compact
          break if calls.empty?

          calls.each do |call|
            name = call.dig("function", "name")
            messages << { role: "tool", tool_name: name, content: JSON.generate(tools.call(name, call.dig("function", "arguments"))) }
          end
        end
        messages << { role: "user", content: FINALIZE }
        answer(messages)
      end

      def chat(messages, format: nil, tools: nil)
        remaining = config.deadline_seconds - (clock.call - @started_at)
        raise Stopped.new("deadline", "model picker passed its #{config.deadline_seconds} s deadline") unless remaining.positive?
        raise Stopped.new("turn_limit", "model picker used all #{config.max_turns} turns") if @turns >= config.max_turns

        @turns += 1
        client.chat(model: config.model, messages: messages, format: format, tools: tools, think: false,
          options: { temperature: 0, seed: config.seed }, timeout: remaining)
      end

      # Sends failing lineups back with their check feedback, up to the configured
      # number of rounds, and puts each corrected lineup in the slot it fixes.
      def repair(slots, messages, tools)
        config.repair_rounds.times do
          failing = slots.each_index.reject { |index| slots[index][1].valid? }
          break if failing.empty?

          messages << { role: "user", content: repair_prompt(failing.map { |index| slots[index] }) }
          corrected, = parse(answer(messages))
          corrected.each do |lineup|
            index = failing.find { |i| slots[i][0][:lead_id] == lineup[:lead_id] } || failing.first
            break unless index

            failing.delete(index)
            next if slots.each_with_index.any? { |(other, _), i| i != index && other[:lead_id] == lineup[:lead_id] }

            slots[index] = [ lineup, tools.evaluate(lineup[:entries]) ]
          end
        end
      rescue Stopped, Ollama::Error => e
        raise if slots.none? { |_, check| check.valid? }

        logger.warn("Encounters::ModelPicker stopped repairing lineups: #{e.message}")
      end

      def repair_prompt(failing)
        feedback = failing.map { |lineup, check| "Lineup led by #{lineup[:lead_id]}:\n#{JSON.generate(check.to_h)}" }
        <<~TEXT
          These lineups failed the check. Fix each one so it has no problems: stay within the XP budget and the creature cap,
          use only ids from the candidates, and keep the same lead if you can. Reply in the same JSON shape with only the
          corrected lineups, each with its explanation; rejected may be empty.

          #{feedback.join("\n\n")}
        TEXT
      end

      def scene_prompt(request, budget, candidates)
        <<~TEXT
          Scene: #{request.scene_text}
          Party: #{request.party_size} characters, levels #{request.party_levels.join(", ")}. Difficulty: #{request.difficulty_key.to_s.capitalize}.
          XP budget: #{budget}. Creature cap: #{LineupEvaluation.creature_cap(request.party_size)}.

          Candidates:
          #{candidate_table(candidates)}
        TEXT
      end

      def candidate_table(candidates)
        rows = candidates.map do |candidate|
          [ candidate.id, candidate.name, candidate.size_type, candidate.challenge_rating, candidate.xp, candidate.movement,
            Array(candidate.habitats).join(", "), Array(candidate.traits).first(MAX_TRAITS).join(", ") ].join(" | ")
        end
        [ "id | name | size and type | CR | XP | movement | habitats | traits", *rows ].join("\n")
      end

      # Normalized lineups (at most MAX_LINEUPS, distinct leads), rejections, and
      # lineups dropped as malformed or repeating a lead. Entry values are kept as
      # given so validation reports bad IDs or quantities instead of coercing them.
      def parse(content)
        data = JSON.parse(content.to_s)
        raise JSON::ParserError, "not an object" unless data.is_a?(Hash)

        lineups = []
        dropped = []
        Array(data["lineups"]).each do |raw|
          lineup = normalize(raw)
          if lineup.nil?
            dropped << Dropped.new(lead_id: raw.is_a?(Hash) ? raw["lead_id"] : nil, codes: [ "malformed_lineup" ])
          elsif lineups.any? { |kept| kept[:lead_id] == lineup[:lead_id] }
            dropped << Dropped.new(lead_id: lineup[:lead_id], codes: [ "duplicate_lead" ])
          else
            lineups << lineup
          end
        end
        [ lineups.first(MAX_LINEUPS), rejections(data["rejected"]), dropped ]
      rescue JSON::ParserError => e
        logger.warn("Encounters::ModelPicker got an unreadable response from #{config.model}: #{e.message}")
        [ [], [], [] ]
      end

      def normalize(raw)
        return unless raw.is_a?(Hash) && raw["entries"].is_a?(Array) && raw["lead_id"].is_a?(String)
        return unless raw["explanation"].is_a?(String) && raw["explanation"].strip.present?

        entries = raw["entries"].map do |entry|
          next entry unless entry.is_a?(Hash)

          { "id" => entry["id"], "quantity" => entry["quantity"], "role" => entry["id"] == raw["lead_id"] ? "lead" : "support" }
        end
        return unless entries.any? { |entry| entry.is_a?(Hash) && entry["role"] == "lead" }

        { lead_id: raw["lead_id"], entries: entries, explanation: raw["explanation"].strip }
      end

      def rejections(raw)
        Array(raw).filter_map do |rejection|
          next unless rejection.is_a?(Hash) && rejection["id"].is_a?(String)

          Rejection.new(id: rejection["id"], reason: rejection["reason"].to_s.strip)
        end
      end

      def log_rejected(rejected)
        return if rejected.empty?

        logger.info("Encounters::ModelPicker rejected #{rejected.map { |rejection| "#{rejection.id} (#{rejection.reason})" }.join("; ")}")
      end
  end
end
