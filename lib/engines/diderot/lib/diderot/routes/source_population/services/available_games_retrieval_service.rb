# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Services
        class AvailableGamesRetrievalService < BaseService
          def self.call(*args) = new.call(*args)

          # @param [Date] the date in context
          # @param [Diderot::Providers::Base] the provider for formatting and retrieving the resources.
          # @return [Array<Diderot::Nba::Game>]
          def call(date, provider)
            safely_execute do
              games_json = provider.fetch_scheduled_games(date)
              games_json = games_json.map(&->(game) {
                provider.formatter.game_attributes_from_json(game).except(*%w(id))
              })
              games_json.map(&->(g_attributes) { provider.game_class.find_or_create_by!(**g_attributes) })
            end
          end
        end
      end
    end
  end
end
