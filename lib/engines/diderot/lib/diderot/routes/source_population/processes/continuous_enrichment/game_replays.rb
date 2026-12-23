# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module ContinuousEnrichment
          class GameReplays < ::CartridgeCore::Entities::Stops::SpawnedProcess
            def self.spawn!(*args) = new.spawn!(*args)

            # @param [Array<Int>] game_ids - target ids to be retrieved
            # @param [::Diderot::Providers::Base] provider - contains the classes for game state inference.
            # @param [Symbol] desired_state, return to caller when the desired state is reahched
            # @param [Proc] oncomplete callback when the game status is changed
            def spawn!(game_id, provider, desired_state, oncomplete)
              loop do
                if provider.match_game_state?(desired_state, game_id)
                  upsert_game_log!(provider.game_class.find(game_id))
                    .tap(&->(log) { oncomplete.(log) })
                  break
                end
                provider.throttle!(buffer: 10.minutes)
              end
            end

            private

            def upsert_game_log!(game)
              ActiveRecord::Base.transaction do
                game_log = provider.game_log_class.find_or_create_by(game_id: game.id)
                game_log.update(**provider.pbp_attributes_for(game))
                game.update(game_log_id: game_log.id)
              end
            end
          end
        end
      end
    end
  end
end
