# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        module ContinuousEnrichment
          class GameReplays < ::CartridgeCore::Entities::Stops::SpawnedProcess
            def self.spawn!(*args) = new.spawn!(*args)

            # Diderot::Routes::SourcePopulation::Processes::ContinuousEnrichment::GameReplays.spawn!(
            #   ::Diderot::Nba::Game.find(182),
            #   ::Diderot::Providers::Sportsradar::Nba.new,
            # )
            # @param [Array<Integer>] game_ids - target ids to be retrieved
            # @param [::Diderot::Providers::Base] provider - contains the classes for game state inference.
            def spawn!(game, provider)
              # Continuous enrichment dispatches one blocking governor process
              # the governor process dispatches two worker processes, while keeping reference
              # to their pool. It periodically checks for the game log state from the db
              # / and breaks out of the loop if game state is complete or closed. the log enrichment also takes a
              # callback to terminate the pool if it reaches the desired log state.
              log_polling_args = { game: game, provider:, desired_state: provider.pbp_states[:complete] }
              log_polling_args = log_polling_args.merge(oncomplete: ->(_) {
                @reconciler.shutdown!
              })
              logpoll_subprocess = -> { Processes::ContinuousEnrichment::GameLogs.spawn!(**log_polling_args) }
              stream_subprocess = -> { provider.replay_url_retriever.(:stream).call(game) }

              # block until the game is completed. The logpoll subprocess shuts down the pool, and we return to the caller
              @reconciler.concurrently_execute_with_reconciliation!([logpoll_subprocess, stream_subprocess], true)
            end
          end
        end
      end
    end
  end
end
