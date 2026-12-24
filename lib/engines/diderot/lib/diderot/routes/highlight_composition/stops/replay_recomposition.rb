# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Stops
        class ReplayRecomposition < ::Diderot::Routes::ApplicableStop
          include Diderot::Concerns::CommandTools::Python

          STOP_CTX_ARGS = %i(apply_sidechain_compression composition)
          FAILED_COMPOSED_VIDEOS_THRESHOLD = 0.5

          def call
            downloaded_game_ids = state_get(:downloaded_game_ids)
            # successfully_composed_game_ids = downloaded_game_ids
            logs = provider.game_log_class.where(game_id: downloaded_game_ids)
            composable_game_ids = logs.map(&:game_id) - (state_get(:composed_game_ids) || []).uniq
            composable_game_actors = composable_game_ids.map(&method(:compose_game_replay!))
            # the spawned processes return an array of successfully composed scheduled executions
            spawn_processes!(composable_game_actors, blocking: true)
            # TODO: - ensure stop applicator is able to process spawned processes
            changeset_concat(key: :composed_game_ids, value: [])
          end

          private

          def compose_game_replay!(game_id)
            lambda do |_, _|
              composition_args = { game: provider.game_class.find_by(id: game_id), provider: provider }
              composition_params = route.context.parameters.slice(*STOP_CTX_ARGS).merge(**composition_args)
              composition_context = ::Diderot::Routes::HighlightComposition::Services::ReplayCompositionService.call(**composition_params)
              execution_context = { composed_game_ids: [game_id], game_id: game_id }
              # serially process each composition context i.e when composition is done -> enqueue to distribution.
              defer_timeline_execution!(execution_context:, by: 2.seconds) if composition_context.success?
            end
          end

          def game_id_from_execution_context(scheduled_execution)
            scheduled_execution.serialized_context.dig(:game_id)
          end
        end
      end
    end
  end
end
