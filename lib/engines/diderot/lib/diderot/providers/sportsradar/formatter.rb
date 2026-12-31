# frozen_string_literal: true

module Diderot
  module Providers
    module Sportsradar
      class Formatter
        def initialize(configuration)
          @configuration = configuration
        end

        def box_score_attributes_from_json(box_score_json)
          persistable_keys = %w(name market id scoring leaders assists alias points)
          team_box_scores = box_score_json.slice(*%w(home away))
          team_box_scores.entries.map(&->((k, v)) { [k, v.slice(*persistable_keys)] }).to_h
        end

        def team_attributes_from_json(team_json)
          external_id = team_json.delete(configuration.settings.dig(:identifier_key))
          persistable_json = team_json.slice(*::Diderot::Nba::Team.attribute_names).compact
          persistable_json.merge(external_id:, league_id: ::Diderot::Leagues::Nba.league_id)
        end

        def player_attributes_from_json(player_json)
          external_id = player_json.delete(configuration.settings.dig(:identifier_key))
          persistable_json = player_json.slice(*::Diderot::Nba::Player.attribute_names).compact
          persistable_json.merge(external_id:, league_id: ::Diderot::Leagues::Nba.league_id)
        end

        def game_attributes_from_json(game_json)
          game_json.slice(*Diderot::Nba::Game.attribute_names).compact.merge(
            scheduled_at: game_json['scheduled'],
            external_id: game_json['id'],
            external_reference_id: game_json['sr_id'],
            away_timezone: game_json.dig(*%w(time_zones away)),
            home_timezone: game_json.dig(*%w(time_zones home)),
            season_type: game_json.dig(*%w(season type)),
            season_year: game_json.dig(*%w(season year)),
            venue_name: game_json.dig(*%w(venue name)),
            home_team_id: internal_team_id_for(game_json.dig(*%w(home id))),
            away_team_id: internal_team_id_for(game_json.dig(*%w(away id))),
            league_id: ::Diderot::Leagues::Nba.league_id,
            metadata: { special_context_title: 'FULL GAME HIGHLIGHTS' },
          )
        end

        def game_log_attributes_from_json(game_log_json, game)
          external_id = game_log_json.delete(configuration.settings.dig(:identifier_key))
          match_relevant_events = ->(event) {
            configuration.settings.dig(:persistable_game_log_event_types).include?(event['event_type'])
          }
          game_events = game_log_json.dig('periods').flat_map.with_index do |period, index|
            period['events'].map(&->(event) { event.merge(period: index) })
          end.flatten

          game_log_json.slice(*Diderot::Nba::GameLog.attribute_names).merge(
            game_id: game.id,
            raw_json: game_log_json.merge(events: game_events.select(&match_relevant_events)),
            external_id:,
          )
        end

        def internal_team_id_for(external_team_id) = ::Diderot::Nba::Team.find_by!(external_id: external_team_id).id

        private

        attr_reader :configuration
      end
    end
  end
end
