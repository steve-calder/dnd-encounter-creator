# The generation page (the app's home). A GET with no parameters shows the empty
# form; a GET with levels, scene, and difficulty generates lineups, so every
# request is described by its URL. Bad input and service failures re-render the
# form with the DM's input kept.
class EncountersController < ApplicationController
  def show
    @generation = Encounters::Request.new(generation_params)
    return unless submitted?
    return render(:show, status: :unprocessable_entity) unless @generation.valid?

    @result = Encounters::Generator.default.call(@generation)
  rescue Ollama::Error => e
    unavailable("Couldn't reach the embedding model. #{e.message} Start Ollama and try again.")
  rescue Catalog::SearchUnavailable => e
    unavailable(e.message)
  end

  private
    def generation_params
      # terrains is a list from the checkboxes (terrains[]=...), or one value if hand-typed.
      params.permit(:levels, :scene, :difficulty, :terrains, terrains: []).to_h.compact_blank
    end

    def submitted?
      params.key?(:levels) || params.key?(:scene)
    end

    def unavailable(message)
      @error = message
      render :show, status: :service_unavailable
    end
end
