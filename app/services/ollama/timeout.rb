module Ollama
  # Ollama accepted the request but didn't answer within the read timeout.
  class Timeout < Error; end
end
