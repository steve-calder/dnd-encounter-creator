module Encounters
  # v1 lineup picker: turns ranked search candidates into a recommended lineup and
  # up to two alternatives with fixed rules, no language model. Pure and
  # deterministic: the same candidates, budget, and party size always give the
  # same proposals. Callers must still validate every proposal
  # (Encounters::LineupEvaluation); the picker is not trusted.
  #
  # Each lineup has one lead creature (worth at least LEAD_SHARE of the budget)
  # plus up to MAX_SUPPORTS supporting creatures no stronger than the lead,
  # filled one copy at a time, in turn, while the total stays within the budget
  # and the creature count within the shared cap (LineupEvaluation.creature_cap).
  #
  #   Encounters::RulePicker.call(request: generation, candidates: results, budget: 2250)
  #   # => [ Proposal(lead_id: "srd-2014--killer-whale", entries: [ { "id" => ..., "quantity" => 1, "role" => "lead" }, ... ]), ... ]
  module RulePicker
    LEAD_SHARE = 0.25
    MAX_SUPPORTS = 2
    MAX_LEADS = 6
    PRIMARY_SPEND = 0.75
    ALTERNATIVE_SPEND = 0.5
    MAX_ALTERNATIVES = 2

    Proposal = Data.define(:lead_id, :entries, :total_xp, :spend) do
      def source = "rules"
      def explanation = nil
      def signature = entries.map { |entry| [ entry["id"], entry["quantity"] ] }.sort
    end

    module_function

    # request: the validated generation request; only its party size is used.
    # candidates: ranked best first; each responds to id, name, and xp.
    def call(request:, candidates:, budget:)
      party_size = request.party_size
      pool = usable(candidates, budget)
      return [] if pool.empty?

      cap = LineupEvaluation.creature_cap(party_size)
      leads = pool.select { |candidate| candidate.xp >= LEAD_SHARE * budget }.first(MAX_LEADS)
      return [ build(pool.first, pool, budget, cap, fallback: true) ] if leads.empty?

      choose(leads.map { |lead| build(lead, pool, budget, cap, fallback: false) })
    end

    # Drops candidates that can never fit, then keeps the highest-ranked variant
    # of each creature name.
    def usable(candidates, budget)
      candidates
        .select { |candidate| candidate.xp.is_a?(Integer) && candidate.xp.positive? && candidate.xp <= budget }
        .uniq { |candidate| candidate.name.to_s.downcase }
    end

    def build(lead, pool, budget, cap, fallback:)
      quantities = {}.compare_by_identity
      quantities[lead] = 1
      total = lead.xp
      supports = pool
        .reject { |candidate| candidate.equal?(lead) }
        .select { |candidate| candidate.xp <= lead.xp && candidate.xp <= budget - lead.xp }
        .first(MAX_SUPPORTS)
      supports.each { |support| quantities[support] = 0 }

      rotation = fallback || supports.empty? ? [ lead, *supports ] : supports
      loop do
        added = false
        rotation.each do |creature|
          next if total + creature.xp > budget || quantities.values.sum >= cap

          quantities[creature] += 1
          total += creature.xp
          added = true
        end
        break unless added
      end

      entries = quantities.filter_map do |creature, quantity|
        { "id" => creature.id, "quantity" => quantity, "role" => creature.equal?(lead) ? "lead" : "support" } if quantity.positive?
      end
      Proposal.new(lead_id: lead.id, entries: entries, total_xp: total, spend: total.fdiv(budget))
    end

    # Recommended first: the first lineup (in lead rank order) that spends at least
    # PRIMARY_SPEND, else the one that spends most (higher rank wins ties). Then
    # up to MAX_ALTERNATIVES others, in lead order, that spend at least
    # ALTERNATIVE_SPEND and differ from every lineup already chosen.
    def choose(lineups)
      primary = lineups.find { |lineup| lineup.spend >= PRIMARY_SPEND } ||
        lineups.each_with_index.min_by { |lineup, index| [ -lineup.spend, index ] }.first

      chosen = [ primary ]
      lineups.each do |lineup|
        break if chosen.size > MAX_ALTERNATIVES
        next if lineup.equal?(primary) || lineup.spend < ALTERNATIVE_SPEND
        next if chosen.any? { |other| other.signature == lineup.signature }

        chosen << lineup
      end
      chosen
    end
  end
end
