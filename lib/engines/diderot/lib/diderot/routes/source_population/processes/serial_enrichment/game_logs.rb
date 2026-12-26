# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module SerialEnrichment
          class GameLogs < ::CartridgeCore::Entities::Stops::SpawnedProcess
            def self.spawn!(*args) = new.spawn!(*args)

            # Diderot::Routes::SourcePopulation::Processes::SerialEnrichment::GameLogs.spawn!(
            #   [216],
            #   ::Diderot::Providers::Sportsradar::Nba.new,
            # )
            # @param [Array<Int>] game_ids - target ids to be retrieved
            # @param [::Diderot::Providers::Base]
            def spawn!(game_ids, provider)
              provider.game_class.where(id: game_ids).find_each do |game|
                ActiveRecord::Base.transaction do
                  game_log_attributes = provider.pbp_attributes_for(game)
                  game_log = provider.game_log_class.find_or_create_by(**game_log_attributes.except(*%w(id)))
                  game.update(game_log_id: game_log.id)
                end

                provider.throttle!
              end
            end
          end
        end
      end
    end
  end
end
