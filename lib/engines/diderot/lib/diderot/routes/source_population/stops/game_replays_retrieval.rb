# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Stops
        class GameReplaysRetrieval < Diderot::Routes::ApplicableStop
          
          def call
            # TODO: this stop should take a parameter specifying with replay source should be engaged
            # retrieve_source: :replay || :stream -> provider selects as fit.
            changeset_add(key: :downloaded_game_ids, value: available_game_ids)
            # available_games = provider.game_class.where(id: available_game_ids)
            # retrieve_urls = lambda { |game|
            #   ->(_, _) {
            #     provider.replay_url_retriever.call(game, provider:)
            #     changeset_concat(key: :downloaded_game_ids, value: [game.id])
            #   }
            # }
            # spawn_processes!(available_games.map(&retrieve_urls), blocking: true)
            # changeset_add(key: :available_game_ids, value: available_game_ids)
          end
        end
      end
    end
  end
end
