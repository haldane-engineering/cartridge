# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module DiscreteEnrichment
          class GameReplays < ::CartridgeCore::Entities::Stops::SpawnedProcess
            def self.spawn!(*args) = new.spawn!(*args)

            # @param [Array<Int>] game_ids - target ids to be retrieved
            # @param [::Diderot::Providers::Base]
            def spawn!(game_ids, provider)
            end
          end
        end
      end
    end
  end
end
