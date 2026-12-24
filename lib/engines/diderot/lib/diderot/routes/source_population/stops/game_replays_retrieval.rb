# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Stops
        class GameReplaysRetrieval < Diderot::Routes::ApplicableStop
          def call
            # TODO: this stop should take a parameter specifying with replay source should be engaged
            # retrieve_source: :replay || :stream -> provider selects as fit.
            # changeset_add(key: :downloaded_game_ids, value: available_game_ids)
            streaming? ? stream_replays! : Processes::SerialEnrichment::GameReplays.spawn!(available_game_ids, provider)
            changeset_add(key: :downloaded_game_ids, value: available_game_ids)
          end

          private

          def stream_replays!
            spawn_processes!(
              provider.game_class.where(id: available_game_ids).map(&->(game) {
                ->(_, _) { Processes::ContinuousEnrichment::GameReplays.spawn!(game, provider) }
              }),
              blocking: true,
            )
          end
        end
      end
    end
  end
end
