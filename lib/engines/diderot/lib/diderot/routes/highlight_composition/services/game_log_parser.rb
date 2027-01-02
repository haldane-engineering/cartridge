# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        class GameLogParser < BaseService
          FRAGMENT_KEYS = %i(game_clock real_video_time quarter)
          BEGIN_FRAGMENT_IDENTIFIER = 'frame:'
          GAME_CLOCK_IDENTIFIER = 'lavfi.ocr.text'

          def self.call(**kwargs) = new(**kwargs).call

          def initialize(game:, provider:, logfile:)
            @game = game
            @provider = provider
            @log_file = logfile
            @fragments = []
          end

          def call
            safely_execute do
              directory_path = Rails.root.join(Digest::SHA256.hexdigest(@game.external_id))

              File.readlines("#{directory_path}/#{@log_file}", chomp: true).each.with_index do |line|
                if line.starts_with?(BEGIN_FRAGMENT_IDENTIFIER)
                  @fragment = assign_video_time!(line, GameLogFragment.new)
                elsif line.starts_with?(GAME_CLOCK_IDENTIFIER)
                  fragment = assign_game_clock!(line, @fragment)
                  @fragments.push(fragment) if fragment.complete?
                end
              end

              grouped_fragments = group_fragments_using_provider!(@fragments)
              return context.fail!(error: LogExtractionError.new) if grouped_fragments.empty?

              context.succeed(grouped_fragments)
            end
          end

          GameLogFragment = Struct.new(*FRAGMENT_KEYS, keyword_init: true) do
            def complete? = game_clock && real_video_time
          end

          private

          def group_fragments_using_provider!(fragments)
            case @provider.game_clock_attributes[:type]
            # relevant for games like soccer when the time between each half is continuous i.e. the 2nd half starts at 45:00
            # and is an increasing game counter not decreasing, as we have in the NBA.
            when :continuous then fragments
            when :fractional then partition_fragments_into_fractions!(fragments)
            else fragments
            end
          end

          def partition_fragments_into_fractions!(fragments)
            slice_count = @provider.game_clock_attributes.dig(*%i(fraction count))
            game_clock_distribution = @provider.game_clock_attributes.dig(:distribution)
            usable_fragments = fragments.select(&->(fragment) {
              game_clock_distribution.include?(fragment.game_clock)
            })
            return usable_fragments if usable_fragments.empty?

            usable_fragments.each_slice((usable_fragments.size / slice_count).to_i).to_a
          end

          def ___legacy__partition_fragments_into_fractions!(fragments)
            slice_count = @provider.game_clock_attributes.dig(*%i(fraction count))
            _, _ = @provider.game_clock_attributes.dig(*%i(
              fraction
              bounds
            )).values_at(*%i(upper lower))
            fragments_dup = fragments.dup
            (1..slice_count).map do |fraction|
              first_upper_index = compute_bound_indices(fragments_dup, upper_bounds, fraction - 1).sort.first
              residual_fragments = fragments_dup[first_upper_index..]
              last_lower_bounds = compute_bound_indices(residual_fragments, lower_bounds.reverse, fraction + 1)
              last_lower_index = fraction == 1 ? last_lower_bounds.first : last_lower_bounds.last
              sliced = residual_fragments[0..last_lower_index]
              fragments_dup = residual_fragments[last_lower_index + 1..] if last_lower_index
              sliced
            end
          end

          def compute_bound_indices(fragments, bounds, fraction)
            slice_time_duration = @provider.game_clock_attributes.dig(*%i(fraction duration_in_seconds)) # in seconds
            slice_multiplier = @provider.game_clock_attributes.dig(*%i(fraction video_time_multiplier)) # in seconds
            fraction_bounds = (fraction * slice_time_duration..fraction * slice_time_duration + slice_multiplier * slice_time_duration)
            bounds.map(&->(bound) {
              fragments.index(&->(f_entry) {
                fraction_bounds.cover?(f_entry.real_video_time.to_i) &&
                bound == f_entry.game_clock
              })
            })
              .compact
          end

          def assign_video_time!(line, fragment)
            matches = line.match(/pts_time:(\d+(?:\.\d+)?)/)
            fragment.real_video_time = matches[1] if matches.present?
            fragment
          end

          def assign_game_clock!(line, fragment)
            raise NotImplementedError
          end
        end

        class LogExtractionError < ArgumentError; end
      end
    end
  end
end
