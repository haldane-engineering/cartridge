# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightDistribution
      module Processes
        class DistributionChannelDispatch
          include Diderot::Concerns::CommandTools::Python

          def self.spawn!(*args) = new.spawn!(*args)

          # @param [::Diderot::Nba::Game] game, the game to be uploaded
          # @param [Symbol] channel, one of %i(youtube tiktok instagram sheetmagick)
          # @provider [::Diderot::Providers::Base]
          def spawn!(game, channel, provider)
            ActiveRecord::Base.transaction do
              @game = game
              @channel = channel
              distribution_args = { resource: game, status: :initialized, league: game.league, platform_type: channel }
              @distribution = ::Diderot::PlatformDistribution.create!(**distribution_args)
              distribution_parameter_groups = provider.distribution_parameters_from_game(
                @game,
                channel:,
                fractional_distribution: route.context.parameters[:fractional_distribution],
              )
              distribution_parameter_groups.each(&method(:distribute!))
            end
          end

          private

          def distribute!(distribution_params)
            @distribution.reload!
            dist_metadata = @distribution.metadata.merge("#{distribution_params[:index]}": distribution_params.to_json)
            @distribution.update!(status: :processing, metadata: dist_metadata)
            url, err, status = pybin_exec(:"#{@channel}_uploader", stdin: distribution_params.to_json)
            raise ResourceUploadError, err unless status.success?

            @distribution.update!(status: :processed, url:)
          end

          class ResourceUploadError < StandardError; end
        end
      end
    end
  end
end
