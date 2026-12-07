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

          def initialize(game:, provider:)
            @game = game
            @provider = provider
            @fragments = []
          end

          def call
            safely_execute do
              directory_path = Rails.root.join(Digest::SHA256.hexdigest(@game.external_id))
              File.readlines("#{directory_path}/ocr.log", chomp: true).each.with_index do |line|
                if line.starts_with?(BEGIN_FRAGMENT_IDENTIFIER)
                  @fragment = assign_video_time!(line, GameLogFragment.new)
                elsif line.starts_with?(GAME_CLOCK_IDENTIFIER)
                  fragment = assign_game_clock!(line, @fragment)
                  @fragments.push(fragment) if fragment.complete?
                end
              end
              context.succeed(group_fragments_using_provider!(@fragments))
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
            find_index = ->(fragments, bounds) { 
              bounds.map(&->(bound) { fragments.index(&->(f_entry) { bound == f_entry.game_clock }) })
              .compact.first
            }
            
            slice_count = @provider.game_clock_attributes.dig(*%i(fraction count))
            upper_bounds, lower_bounds = @provider.game_clock_attributes.dig(*%i(fraction bounds)).values_at(*%i(upper lower))
            @fragments_dup = fragments.dup

            (1..slice_count).map do |count|
              first_upper_index = find_index.call(@fragments_dup, upper_bounds)
              next @fragments_dup.slice!(0..@fragments_dup.length - 1) && [] unless first_upper_index

              residual_fragments = @fragments_dup.slice(first_upper_index..@fragments_dup.length - 1)
              first_lower_index = find_index.call(residual_fragments, lower_bounds)
              @fragments_dup.slice!(first_upper_index..first_lower_index)
            end
          end

          def assign_video_time!(line, fragment)
            matches = line.match(/pts_time:(\d+(?:\.\d+)?)/)
            fragment.real_video_time = matches[1] if matches.present?
            fragment
          end

          def assign_game_clock!(line, fragment)
            matches = line.match(/lavfi\.ocr\.text=(\d+:\d+|\d+\.\d+)/)
            fragment.game_clock = matches[1] if matches.present?
            fragment
          end
        end
      end
    end
  end
end
