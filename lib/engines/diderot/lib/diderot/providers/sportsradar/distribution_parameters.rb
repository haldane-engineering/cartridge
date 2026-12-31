# frozen_string_literal: true

module Diderot
  module Providers
    module Sportsradar
      module DistributionParameters
        module Youtube
          YT_KEYS = %i(file_path thumbnail_path title description category keywords privacy_status).freeze

          class << self
            def game_specific_keys = %i(file_path thumbnail_path title description)
            def league_specific_keys = Youtube::YT_KEYS - game_specific_keys
            def name = :youtube

            def intersectional_parameters_for(game, provider)
              game = ::Nba::Distributions::Youtube::GameDecorator.decorate(game, context: { provider: })
              Youtube.league_specific_keys.index_with(&->(key) {
                game.league.metadata.fetch("distributions.youtube.#{key}", [])
              }).merge(
                description:    game.description,
                keywords:       [
                  *game.keywords,
                ].join(', '),
              )
            end
          end

          Fractional = Struct.new(*YT_KEYS, keyword_init: true) do
            class << self
              FRACTIONAL_FRAGMENT_TITLE = 'Playback'

              def extract!(game, **opts)
                provider, apply_sidechain_compression = opts.values_at(*%i(provider apply_sidechain_compression))
                [*(1..provider.composition_attributes[:fraction_count])].map do |fraction|
                  params = Youtube.intersectional_parameters_for(game, provider).merge(
                    title: title_components(game:, fraction:, provider:).join(' '),
                    file_path: output_path_for(game, fraction, apply_sidechain_compression:),
                    thumbnail_path: "#{game.assets_directory}/fractions/#{fraction}/thumb.png",
                  )
                  new(**params)
                end
              end

              def title_components(game:, fraction:, provider:)
                # composed title - Playback 1H: Detroit Pistons vs Washington Wizards | November 3rd, 2026
                [
                  game.metadata.fetch('fractional_context_title', FRACTIONAL_FRAGMENT_TITLE),
                  "#{fraction.ordinalize} #{provider.composition_attributes[:fraction_label]}:", # 1H, 4Q, 2Q e.t.c
                  game.participants.map(&:full_name).join(' vs '),
                  '|',
                  provider.format_gametime.call(game.scheduled_at).strftime('%B %-d, %Y'),
                ]
              end

              def output_path_for(game, fraction, apply_sidechain_compression:)
                leaf_node = apply_sidechain_compression ? 'compressed.mp4' : "#{game.full_identifier}.mp4"
                "#{game.assets_directory}/fractions/#{fraction}/dest/#{leaf_node}"
              end
            end
          end

          Holistic = Struct.new(*YT_KEYS, keyword_init: true) do
            class << self
              def title_components(game, provider)
                [
                  game.participants.map(&:full_name).join(' vs '),
                  game.metadata['special_context_title'], # e.g Nba finals will have special context 'Nba Finals Game 1'
                  "| #{provider.format_gametime.call(game.scheduled_at).strftime("%B %-d, %Y")}", # since
                ].join(' ')
              end

              def extract!(game, **opts)
                provider = opts[:provider]
                params = Youtube.intersectional_parameters_for(game, provider).merge(
                  file_path: output_path_for(game, **opts.slice(*%i(apply_sidechain_compression))),
                  title: title_components(game, provider),
                  thumbnail_path: "#{game.assets_directory}/cover.jpg",
                )
                [new(**params)]
              end

              def output_path_for(game, **opts)
                apply_sidechain_compression = opts.fetch(:apply_sidechain_compression, false)
                leaf_node = apply_sidechain_compression ? 'compressed.mp4' : "#{game.full_identifier}.mp4"
                "#{game.assets_directory}/dest/#{leaf_node}"
              end
            end
          end
        end
      end
    end
  end
end
