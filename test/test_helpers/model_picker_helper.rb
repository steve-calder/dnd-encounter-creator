# A scripted stand-in for Ollama::Client#chat, so model picker tests never call
# a real model. Each reply is used once, in order: a Hash is returned as the
# assistant message, a String or other value becomes the message content (JSON
# for non-strings), an Exception is raised, and a Proc is called with the
# request's keyword arguments and its result handled the same way.
class FakeChatClient
  attr_reader :calls

  def initialize(*replies)
    @replies = replies
    @calls = []
  end

  def chat(**request)
    @calls << JSON.parse(JSON.generate(request), symbolize_names: true)
    reply = @replies.shift
    raise "FakeChatClient: no reply scripted for call #{@calls.size}" if reply.nil?

    reply = reply.call(**request) if reply.respond_to?(:call)
    raise reply if reply.is_a?(Exception)
    return reply.deep_stringify_keys if reply.is_a?(Hash) && (reply.key?(:role) || reply.key?("role"))

    { "role" => "assistant", "content" => reply.is_a?(String) ? reply : JSON.generate(reply) }
  end
end

module ModelPickerHelper
  # Search candidates (compact summaries) for fixture monsters, in rank order.
  def search_candidates(*ids)
    records = Monster.in(_id: ids).index_by(&:id)
    ids.map do |id|
      record = records.fetch(id)
      Catalog::MonsterSearch::Candidate.new(id: record.id, name: record.name, book: record.book,
        size_type: [ record.size, record.creature_type ].compact.join(" "), challenge_rating: record.challenge_rating_display,
        xp: record.xp, movement: record.speed, habitats: Array(record.habitats), traits: Array(record.traits).map { |t| t["name"] }, score: 0.7)
    end
  end

  # A structured response: lineups as [ lead_id, { id => quantity }, explanation ].
  def lineups_response(*lineups, rejected: [])
    {
      lineups: lineups.map do |lead_id, quantities, explanation|
        { lead_id: lead_id, entries: quantities.map { |id, quantity| { id: id, quantity: quantity } }, explanation: explanation }
      end,
      rejected: rejected.map { |id, reason| { id: id, reason: reason } }
    }
  end

  def generation_config(**overrides)
    Encounters::GenerationConfig.current({}).with(**overrides)
  end
end
