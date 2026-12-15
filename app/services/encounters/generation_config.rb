module Encounters
  # Settings for the v2 model picker: which local Ollama model proposes lineups,
  # its sampling seed, and the bounds on one run (model turns, overall deadline
  # in seconds, and repair rounds). Read from the environment; services take a
  # config argument (default GenerationConfig.current) so tests can pass their own.
  GenerationConfig = Data.define(:model, :seed, :max_turns, :deadline_seconds, :repair_rounds, :ollama_url) do
    def self.current(env = ENV)
      new(
        model: env.fetch("GENERATION_MODEL", "gemma4:26b"),
        seed: integer(env, "GENERATION_SEED", "42", minimum: 0),
        max_turns: integer(env, "GENERATION_MAX_TURNS", "8", minimum: 1),
        deadline_seconds: integer(env, "GENERATION_DEADLINE", "60", minimum: 1),
        repair_rounds: integer(env, "GENERATION_REPAIR_ROUNDS", "2", minimum: 0),
        ollama_url: env.fetch("OLLAMA_URL", "http://localhost:11434")
      )
    end

    def self.integer(env, name, default, minimum:)
      value = env.fetch(name, default)
      return value.to_i if value.match?(/\A\d+\z/) && value.to_i >= minimum

      raise ArgumentError, "#{name} must be a whole number of at least #{minimum}, got #{value.inspect}"
    end
    private_class_method :integer
  end
end
