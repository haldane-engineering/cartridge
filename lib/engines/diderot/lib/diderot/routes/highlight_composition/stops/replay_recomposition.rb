# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Stops
        class ReplayRecomposition < ::Diderot::Routes::ApplicableStop
          include Diderot::Concerns::CommandTools::Python

          FAILED_COMPOSED_VIDEOS_THRESHOLD = 0.5

          def call
            downloaded_game_ids = state_get(:downloaded_game_ids)
            # successfully_composed_game_ids = downloaded_game_ids
            logs = provider.game_log_class.where(game_id: state_get(:downloaded_game_ids))
            composable_game_ids = logs.map(&:game_id) - (state_get(:composed_game_ids) || [])
            composable_game_actors = composable_game_ids.map(&method(:compose_game_replay!))
            # the spawned processes return an array of successfully composed scheduled executions
            composed_games_contexts = spawn_processes!(composable_game_actors, blocking: true).flatten

            successfully_composed_game_ids = composed_games_contexts.compact.map(&method(:game_id_from_execution_context))
            failed_videos = composable_game_ids - successfully_composed_game_ids
            min_composed_videos = (downloaded_game_ids.size * FAILED_COMPOSED_VIDEOS_THRESHOLD).to_i

            # only proceed if we half at least half of the videos ready for dispatch.
            return halt!(:highlight_composition_error) if failed_videos.size > min_composed_videos
             
            changeset_add(key: :composed_game_ids, value: successfully_composed_game_ids)
            changeset_add(key: :failed_games_in_composition, value: failed_videos)
          end

          private

          def compose_game_replay!(game_id)
            lambda do
              composition_params = route.context.parameters.slice(*%i(
                apply_sidechain_compression
                fractional_composition
              ))
                .merge({ game: provider.game_class.find_by(id: game_id), provider: provider })
              composition_context = ::Diderot::Routes::HighlightComposition::Services::ReplayCompositionService.call(**composition_params)
              defer_timeline_execution!(execution_context: { composed_game_ids: [game_id], game_id: game_id }, by: 2.seconds) if composition_context.success?
            end
          end

          def game_id_from_execution_context(scheduled_execution)
            scheduled_execution.serialized_context.did(:game_id)
          end
        end
      end
    end
  end
end
