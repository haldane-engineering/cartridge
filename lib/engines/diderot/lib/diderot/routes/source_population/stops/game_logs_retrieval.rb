# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Stops
        class GameLogsRetrieval < ::Diderot::Routes::ApplicableStop
          GAME_RETRIEVAL_BUFFER = 5.seconds

          def call
            # before this stop is run -> it has to check that this is present in state
            # ensure that this is defined in the orchestration.yml, available game ids is populated
            # by the preceeding step (AvailableGamesRetrieval)
            streaming? ? stream_logs! : Processes::SerialEnrichment::GameLogs.spawn!(available_game_ids, provider)
            changeset_concat(
              key: :game_log_ids,
              value: provider.game_log_class.where(game_id: available_game_ids).ids,
            )
          end

          private

          def stream_logs!
            # There will always be a singular entry in the route state for streaming context.
            # i.e the scheduled game from the scheduled execution state.
            actors = provider.game_class.where(id: available_game_ids).map(&->(game) {
              log_polling_args = { game:, provider:, desired_state: provider.pbp_states[:inprogress] }
              ->(_, _) { Processes::ContinuousEnrichment::GameLogs.spawn!(**log_polling_args) }
            })
            spawn_processes!(actors, blocking: true)
          end
        end
      end
    end
  end
end
