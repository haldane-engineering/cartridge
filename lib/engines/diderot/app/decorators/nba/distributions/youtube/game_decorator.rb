# frozen_string_literal: true

module Nba
  module Distributions
    module Youtube
      class GameDecorator < SimpleDecorator
        using CartridgeCore::Refinements::StringRefinement
        # decorates ::Diderot::Nba::Game
        delegate_all

        COPYRIGHT_DISCLAIMER = <<~STR.chomp
          This video was edited to follow youtube's fair use guidelines:
          Copyright Disclaimer under Section 107 of the copyright act 1976, allowance is
          made for fair use for purposes such as criticism, comment, news reporting, scholarship, and research.
        STR

        def keywords
          @keywords ||= begin
            team_parts = participants.flat_map(&->(t) { [t.market, t.name] })
            vs_parts = "#{away_team.full_name} vs #{home_team.full_name}"
            [*team_parts, vs_parts, *impactful_player_tags]
          end
        end

        def description
          @description ||= <<~STR.chomp
            #{preamble_tags.join(", ")}

            Experimental workflow orchestration with Malleable shared-state.
            by https://haldaneengineering.com

            See workflow definition here
            https://github.com/haldane-engineering/cartridge/blob/main/lib/engines/diderot/lib/diderot/workflows/timelines.yml


            #{COPYRIGHT_DISCLAIMER}
          STR
        end

        private

        def preamble_tags
          @preamble_tags ||= [
            '#Highlights',
            *impactful_player_tags.map(&:highlight),
            *participants.map { [_1.full_name.highlight, "#{_1.full_name}Highlights".highlight] },
          ]
        end

        def impactful_player_tags
          @impactful_player_tags ||= begin
            impactful_player_ids = context.provider.infer_most_impactful_players(object)
            player_parts = context.provider.player_class.where(external_id: impactful_player_ids)
            player_parts = player_parts.map(&->(player) { [player.full_name] })
            player_parts.flatten
          end
        end
      end
    end
  end
end
