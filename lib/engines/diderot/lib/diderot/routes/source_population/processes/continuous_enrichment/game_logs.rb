# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module ContinuousEnrichment
          class GameLogs < ::CartridgeCore::Entities::Stops::SpawnedProcess
            include ::CartridgeCore::Services::Concerns::Tracing

            def self.spawn!(**args) = new.spawn!(**args)

            # Diderot::Routes::SourcePopulation::Processes::ContinuousEnrichment::GameLogs.spawn!(
            #   game: ::Diderot::Nba::Game.find(171),
            #   provider: ::Diderot::Providers::Sportsradar::Nba.new,
            #   desired_state: :inprogress,
            # )
            # @param [::Diderot::Nba::Game] game - the target game
            # @param [::Diderot::Providers::Base] provider - contains the classes for game state inference.
            # @param [Symbol] desired_state, return to caller when the desired state is reahched
            # @param [Proc] oncomplete callback when the game status is changed
            def spawn!(game:, provider:, desired_state:, oncomplete: ->(_) {})
              loop do
                unless provider.match_game_state?(desired_state, game.reload)
                  upsert_game_log!(game, provider)
                    .tap(&->(log) { oncomplete.(log) })
                  provider.throttle!(buffer: 2.minutes)
                end
                break
              end
            end

            private

            def upsert_game_log!(game, provider)
              ActiveRecord::Base.transaction do
                game_log = provider.game_log_class.find_or_create_by(game_id: game.id)
                log_attributes = provider.pbp_attributes_for(game)
                trace!("current_log_status: #{log_attributes["status"]}")

                if game_log.status != log_attributes['status']
                  game_log.update(**log_attributes.except(*%w(id)))
                  game.update(game_log_id: game_log.id)
                end
              end
            end
          end
        end
      end
    end
  end
end
