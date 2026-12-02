# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightDistribution
      module Processes
        class DistributionChannelDispatch
          include Diderot::Concerns::CommandTools::Python

          #   Diderot::Routes::HighlightDistribution::Processes::DistributionChannelDispatch.spawn!(
          #   Diderot::Nba::Game.find(54),
          #   :youtube,
          #   Diderot::Providers::Sportsradar::Nba.new,
          #   fractional_composition: true,
          #   fractional_distribution: true,
          #   apply_sidechain_compression: true,
          # )
          def self.spawn!(game, channel, provider, **opts)
            new.spawn!(game, channel, provider, **opts)
          end

          # @param [::Diderot::Nba::Game] game, the game to be uploaded
          # @param [Symbol] channel, one of %i(youtube tiktok instagram sheetmagick)
          # @provider [::Diderot::Providers::Base]
          def spawn!(game, channel, provider, **opts)
            ActiveRecord::Base.transaction do
              @game = game
              @channel = channel
              distribution_args = { resource: game, status: :initialized, league: game.league, platform_type: channel }
              @distribution = ::Diderot::PlatformDistribution.create!(**distribution_args)
              distribution_parameter_groups = provider.distribution_parameters_from_game(
                @game,
                **opts.slice(*%i(fractional_distribution apply_sidechain_compression)),
                channel:,
              )
              distribution_parameter_groups.each(&method(:distribute!))
            end
          end

          private

          def distribute!(distribution_params)
            url, err, status = pybin_exec(:"#{@channel}_uploader", stdin: distribution_params.to_json)
            @distribution.update!(status: :processing, metadata: distribution_params.to_json)
            raise ResourceUploadError, err unless status.success?

            @distribution.update!(status: :processed, url:)
          end

          class ResourceUploadError < StandardError; end
        end
      end
    end
  end
end
