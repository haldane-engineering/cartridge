# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightDistribution
      module Stops
        class DistributionChannelsExport < ::Diderot::Routes::ApplicableStop
          include Diderot::Concerns::CommandTools::Python

          def call
            available_games = provider.game_class.where(id: state_get(:composed_game_ids))
            # wait for all cover images to be generated
            # We should move the cover image generation to a pre-stop hook. A check most likely, but that seems to
            # functionally differ from what's being described here.
            execute_cover_image_generation = ->(game) { ->(_, _) { Processes::CoverImageGeneration.spawn!(game, provider) } }
            spawn_processes!(
              available_games.map(&execute_cover_image_generation),
              blocking: true,
            ) if available_games.present?
            execution_processes = available_games.map(&->(game) {
              ->(_, _) {
                provider.distribution_channels.each do |channel|
                  _, _ = provider.distribution_parameters_from_game(game, **route.context.parameters.merge(channel:))
                  Processes::DistributionChannelDispatch.spawn!(game, channel, provider, **route.context.parameters)
                rescue Processes::DistributionChannelDispatch::ResourceUploadError => err
                  halt!(:video_distribution_error, err)
                end
              }
            })
            spawn_processes!(execution_processes, blocking: true) if execution_processes.present?
            changeset_concat(key: :distributed_game_ids, value: [])
          end
        end
      end
    end
  end
end
