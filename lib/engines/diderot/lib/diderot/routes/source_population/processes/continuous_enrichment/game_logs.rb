# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module ContinuousEnrichment
          class GameLogs < ::CartridgeCore::Entities::Stops::SpawnedProcess
            def self.spawn!(**args) = new.spawn!(**args)

            # @param [::Diderot::Nba::Game] game - the target game
            # @param [::Diderot::Providers::Base] provider - contains the classes for game state inference.
            # @param [Symbol] desired_state, return to caller when the desired state is reahched
            # @param [Proc] oncomplete callback when the game status is changed
            def spawn!(game:, provider:, desired_state:, oncomplete: ->(_) {})
              loop do
                if provider.match_game_state?(desired_state, game)
                  upsert_game_log!(game)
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
