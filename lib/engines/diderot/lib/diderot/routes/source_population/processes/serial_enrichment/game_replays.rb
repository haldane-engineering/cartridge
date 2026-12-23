# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module SerialEnrichment
          class GameReplays < ::CartridgeCore::Entities::Stops::SpawnedProcess
            def self.spawn!(*args) = new.spawn!(*args)

            # @param [Array<Int>] game_ids - target ids to be retrieved
            # @param [::Diderot::Providers::Base]
            def spawn!(game_ids, provider)
              available_games = provider.game_class.where(id: game_ids)
              retrieve_urls = lambda { |game|
                ->(_, _) {
                  provider.replay_url_retriever.(:replay).call(game)
                  changeset_concat(key: :downloaded_game_ids, value: [game.id])
                }
              }
              @reconciler.concurrently_execute_with_reconciliation!(available_games.map(&retrieve_urls), true)
            end
          end
        end
      end
    end
  end
end
