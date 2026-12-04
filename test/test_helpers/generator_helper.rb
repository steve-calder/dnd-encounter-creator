# Replaces Encounters::Generator.default with one that uses a stub search, so
# controller and task tests never call Ollama. Restored after each test.
# Parallel test workers are separate processes, so the swap stays in one worker.
module GeneratorHelper
  extend ActiveSupport::Concern

  included do
    teardown { Encounters::Generator.default = nil }
  end

  # results: candidates to return, in rank order (or a Proc taking query:, max_xp:, habitats:).
  # Returns the list of searches made, as [query, max_xp, habitats] triples.
  def stub_search(results = [], raises: nil)
    searches = []
    search = lambda do |query:, max_xp:, habitats:|
      searches << [ query, max_xp, habitats ]
      raise raises if raises

      results.respond_to?(:call) ? results.call(query: query, max_xp: max_xp, habitats: habitats) : results
    end
    Encounters::Generator.default = Encounters::Generator.new(search: search)
    searches
  end

  # Eligible catalog records by ID, as search candidates in the given order.
  # Monster responds to id, name, and xp, which is all the picker needs.
  def candidates(*ids)
    records = Monster.in(_id: ids).index_by(&:id)
    ids.map { |id| records.fetch(id) }
  end
end
