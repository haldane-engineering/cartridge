# frozen_string_literal: true

module Diderot
  module Providers
    module Sportsradar
      class Nba < ::Diderot::Providers::Base
        include Concerns::ExternalRequestCacheable

        CONFIG_KEYS = %i(
          team_class
          player_class
          team_membership_class
          game_class
          settings
          timezone
          images_provider
          decorators
          game_log_class
          replay_url_retriever
          events_prefix_gap
          events_suffix_gap
          game_clock_attributes
          composition_attributes
          resource_assets_manager
          approximate_game_length
          request_error_classes
          distributable_teams
          provision_player_photo
          format_gametime
          exec_request_buffer
          pbp_states
        ).freeze

        DISTRIBUTION_CHANNELS = %i(youtube).index_with(&:itself)
        PBP_STATES = %i(created complete inprogress closed).index_with(&:itself)
        HIGHLIGHTABLE_EVENT_TYPES = {
          holistic:   %w(twopointmade threepointmade technicalfoul block freethrowmade),
          fractional: %w(
            twopointmade
            threepointmade
            freethrowmade
            freethrowmiss
            block
            flagrantone
            flagranttwo
            technicalfoul
            twopointmiss
            threepointmiss
          ),
        }.freeze
        EVENT_TYPES_DURATION = { holistic: 3, fractional: 3 }
        DISTRIBUTABLE_TEAMS = %w(Warriors Lakers Knicks 76ers Spurs Celtics)
        # DISTRIBUTABLE_TEAMS = %w(Warriors)

        # rubocop:disable Style/ClassMethodsDefinitions,
        def self.league
          @league ||= ::Diderot::Leagues::Nba.first
        end

        # rubocop:enable Style/ClassMethodsDefinitions
        def fetch_teams
          response = exec_request(URI("#{configuration.settings.dig(:base_url)}/league/teams.json"))
          JSON.parse(response).dig('teams')
        end

        def fetch_team_players(team)
          path = "teams/#{team.external_id}/profile.json"
          response = exec_request(URI("#{configuration.settings.dig(:base_url)}/#{path}"))
          JSON.parse(response)['players']
        end

        def fetch_scheduled_games(date)
          formatted_date = date.strftime('%Y/%m/%d')
          response = exec_request(URI("#{configuration.settings.dig(:base_url)}/games/#{formatted_date}/schedule.json"))
          JSON.parse(response)['games']
        end

        def fetch_game_play_by_play(game)
          response = exec_request(URI("#{configuration.settings.dig(:base_url)}/games/#{game.external_id}/pbp.json"))
          JSON.parse(response)
        end

        def fetch_game_box_score(game)
          response = exec_request(URI("#{configuration.settings.dig(:base_url)}/games/#{game.external_id}/boxscore.json"))
          JSON.parse(response)
        end

        def fetch_player_information(player)
          response = exec_request(URI("#{configuration.settings.dig(:base_url)}/players/#{player.external_id}/profile.json"))
          JSON.parse(response)
        end

        def pbp_attributes_for(game)
          game_pbp = fetch_game_play_by_play(game)
          game_log_attributes = formatter.game_log_attributes_from_json(game_pbp, game)
          game_box_score = fetch_game_box_score(game)
          box_score_attributes = formatter.box_score_attributes_from_json(game_box_score)
          game_log_attributes.merge(box_score: box_score_attributes).except(*%w(id))
        end

        Diderot::Routes::SourcePopulation::Processes::SerialEnrichment::GameLogs.spawn!(
          [182],
          ::Diderot::Providers::Sportsradar::Nba.new,
        )

        def generate_highlight_fragments(fragment_class:, game_logs:, timestamps:)
          # preselect the events: the preselection should return a list of Fragment objects
          # for nba highlights, I imagine we add a padding: 10 seconds after the previous event.
          # and 5 seconds into the next. These numbers should be configurable.
          # The current implementation naively adds 5 seconds pre and 3 seconds post event, which might work for now
          # but to make the highlights more fleshy, I imagine we want to change this. TODO: Add padding to start and end
          # each fragment
          events = game_logs['events'].select(&->(event) { highlightable_event_types.include?(event['event_type']) })
          events.map do |event|
            event = blocked_shot?(event) ? event.merge('event_type' => 'block') : event
            fragment = fragment_class.new(**event.slice(*%w(description period event_type)))
            time_fragment = timestamps[fragment.period].find(&->(t_fragment) {
              t_fragment.game_clock == event['clock']
            })
            next fragment.fail! unless time_fragment

            start = time_fragment.real_video_time.to_i - configuration.events_prefix_gap
            composition_group = infer_composition_group_for_event(event)
            stop = time_fragment.real_video_time.to_i + EVENT_TYPES_DURATION[composition_group]
            fragment.assign_attributes!(
              start:,
              stop:,
              status: :success,
              id: SecureRandom.hex(8),
              real_video_time: time_fragment.real_video_time.to_i,
            )
          end
        end

        # @param [Diderot::Nba::Game] game - well, the game in context
        # @return [Array<String>] the sportsradar id of the highest scorers
        def infer_most_impactful_players(game)
          # Again this is a naive implementation of this algorithm (IMHO). We're (simply) getting the player
          # who's scored the most points. I expounded on a better approach in the cover image generation process.
          # Anyway, we've been proovided the (scoring, assists and rebound) leaders by sportsradar in the boxscore attribute.
          # see https://developer.sportradar.com/basketball/reference/nba-game-boxscore
          point_leaders = game.game_log.box_score.slice(*%w(away home)).values.pluck(*%w(leaders points)).flatten
          point_leaders = point_leaders.map(&->(entry) { entry.dig('points', 0, 'id') if entry.is_a?(Hash) })
          point_leaders.compact # ID from sportsradar
        end

        def infer_composition_group_for_event(event)
          HIGHLIGHTABLE_EVENT_TYPES.entries.find(&->((_, event_types)) {
            event_types.include?(event['event_type'])
          }).first
        end

        def infer_and_transform_blocks(shot_misses)
          shot_misses.select(&method(:blocked_shot?)).map { _1.merge('event_type' => 'block') }
        end

        def blocked_shot?(event)
          # See https://developer.sportradar.com/basketball/reference/nba-faq#event-types
          val = ->(h, k) { h.is_a?(Hash) && (h[k.to_s] || h[k.to_sym]) }
          return true if val.call(event, 'blocked_by') || val.call(val.call(event, 'attribution'), 'blocked_by')

          Array(val.call(event, 'statistics')).any? { |s| val.call(s, :type) == 'block' }
        end

        def apply_composition_filter!(fragments, context:)
          fragments.select(&->(fragment) { HIGHLIGHTABLE_EVENT_TYPES.dig(context).include?(fragment.event_type) })
        end

        # @param [Diderot::Nba::Game] game (in context)
        # @param [Diderot::Nba::Team] team (in context)
        def infer_points_scored(game, team)
          match_team = ->(team_box_score) { team_box_score['id'] == team.external_id }
          # game.participants returns the away team first.
          game.game_log.box_score.slice(*%w(away home)).values(&match_team).first['points']
        end

        def formatter = Formatter.new(configuration)

        def throttle!(buffer: nil)
          sleep buffer || configuration[:exec_request_buffer]
        end

        def match_game_state?(desired_state, game)
          game.game_log.status.to_sym == desired_state
        rescue
          false
        end

        def complete_game?
          %i(complete closed).include?(game.game_log.status.to_sym)
        end

        def configuration
          @configuration ||= ProviderConfiguration.new(
            team_class: ::Diderot::Nba::Team,
            player_class: ::Diderot::Nba::Player,
            team_membership_class: ::Diderot::Nba::TeamMembership,
            game_class: ::Diderot::Nba::Game.includes(*%i(home_team away_team)),
            game_log_class: ::Diderot::Nba::GameLog,
            approximate_game_length: 3.hours,
            request_error_classes: [ProviderTransportError],
            replay_url_retriever: ->(context) { internal_replay_url_retriever(context) },
            distributable_teams: DISTRIBUTABLE_TEAMS,
            format_gametime: ->(time) { time.in_time_zone('America/New_York') },
            exec_request_buffer: 5.seconds,
            pbp_states: PBP_STATES,
            provision_player_photo: ->(reference) {
              "https://cdn.nba.com/headshots/nba/latest/1040x760/#{reference}.png"
            },
            settings: {
              # store the api key securely
              api_key:                          ENV.fetch('DIDEROT_SPORTSRADAR_API_KEY'),
              base_url:                         'https://api.sportradar.com/nba/trial/v8/en',
              access_level:                     :trial,
              identifier_key:                   'id',
              exact_teams_count:                30,
              min_team_membership_count:        12,
              request_buffer:                   2.seconds,
              # TODO: - find the league defined values for this.
              team_memberships_range:           (12..150),
              persistable_game_log_event_types: %w(twopointmade twopointmiss threepointmade threepointmiss),
            },
            timezone: 'US/Eastern',
            images_provider: ::Diderot::Providers::Services::Sportsradar::Nba::ResourceAssetsManager.new,
            events_prefix_gap: 3,
            events_suffix_gap: 8,
            game_clock_attributes: {
              type:         :fractional,
              distribution: Presenters::Sportsradar::Nba::GameClockDistributionPresenter.new.present(11.59, 0.0),
              fraction:     {
                count:                 4,
                duration_in_seconds:   720, # standard 12 minute blocks,
                video_time_multiplier: 3, # assume that the actual video time will be at most 3 times more
                bounds:                {
                  upper: transform_time_range(1100..1159, offset: 2, multiplier: 0.01, indicator: ':').reverse,
                  lower: transform_time_range(0..120, offset: 1, multiplier: 0.1, indicator: '.'),
                },
              },
              pattern:      /\A(1[0-2]|\d):[0-5]\d\z/,
            },
            composition_attributes: {
              fraction_count: 2,
              fraction_label: 'Half',
            },
            resource_assets_manager: ::Diderot::Providers::Services::Sportsradar::Nba::ResourceAssetsManager.new,
            decorators: {
              team:            ::Nba::TeamDecorator,
              team_membership: ::Nba::TeamMembershipDecorator,
            },
          )
        end

        def distribution_channels = DISTRIBUTION_CHANNELS.keys

        # @param [::Diderot::Nba::Game] game - the game to be dispatched out
        # @param [Hash] options - contains fractional conf and channel settings
        # @return [Array<Hash>] - returns an array of distribution parameters
        def distribution_parameters_from_game(game, **opts)
          # composition
          composition_keys = %i(channel fractional_distribution)
          channel, fractional_dist = opts.values_at(*composition_keys)
          composition_keys.each { opts.delete(_1) }

          if youtube_distribution?(channel)
            distribution_mods = [DistributionParameters::Youtube::Holistic]
            distribution_mods.push(DistributionParameters::Youtube::Fractional) if fractional_dist
            distribution_mods.map(&->(mod) { mod.extract!(game, **opts.merge(provider: self)) })
          end
        end

        def filter_available_game_ids!(game_ids)
          q = <<-SQL.chomp
              SELECT g.id from diderot_nba_games g
              INNER JOIN diderot_nba_teams n
              ON g.home_team_id = n.id
              INNER JOIN diderot_nba_teams nt
              ON g.away_team_id = nt.id
              WHERE g.id in (:game_ids)
              AND (n.name in (:distributable_teams) OR nt.name in (:distributable_teams))
          SQL
          parameters = { distributable_teams: configuration.distributable_teams, game_ids: }
          idx_query = ActiveRecord::Base.connection.execute(ActiveRecord::Base.sanitize_sql([q, parameters])).to_a
          idx_query.pluck('id')
        end

        delegate(*CONFIG_KEYS, to: :configuration)

        private

        # @param [String] uri - well, the uri.
        # @param [Hash] body
        # @return [String] the response json
        def exec_request(uri, body = {}, **opts)
          opts = api_request_defaults.merge(opts)
          Rails.logger.info([uri, body, opts])
          cache_key = [uri, body, opts].map(&:to_json).join('|')
          success, body = cache_request(cache_key, &-> {
            HTTParty.send(opts[:method], uri, opts.slice(:headers))
          })
          raise(ProviderTransportError, body) unless success

          body
        end

        def body_includable?(method) = %i(post put).include?(method)

        def api_request_defaults
          @api_request_defaults ||= {
            method:       :get,
            headers:      {
              'Content-Type': 'application/json',
              'x-api-key':    configuration.settings.dig(:api_key),
            },
            include_body: false,
          }
        end

        def transform_time_range(range, offset:, multiplier:, indicator:)
          range.map { (_1 * multiplier).round(offset) }
            .map(&->(r_entry) { r_entry.to_s.gsub('.', indicator) })
        end

        def youtube_distribution?(channel) = channel == :youtube

        def highlightable_event_types = HIGHLIGHTABLE_EVENT_TYPES.values.flatten.uniq

        # @param [Symbol] context one of :stream || :replay
        def internal_replay_url_retriever(context)
          @internal_replay_url_retriever ||= if context == :stream
            ::Diderot::Providers::Replays::Cstreams.new(provider: self)
          else
            ::Diderot::Providers::Replays::Bbvideo.new(provider: self)
          end
        end

        def phantombox_enabled?
          ENV.fetch('CARTRIDGE_PHANTOM_BOX_ENABLED', false)
        end

        ProviderConfiguration = Struct.new(*CONFIG_KEYS, keyword_init: true)

        class ProviderTransportError < StandardError; end
      end
    end
  end
end
