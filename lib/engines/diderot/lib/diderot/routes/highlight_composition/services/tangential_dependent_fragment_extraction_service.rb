# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        class TangentialDependentFragmentExtractionService < BaseService
          include Concerns::GameFragmentExtraction::Executable

          NEIGHBOUR_GAP = 2
          MAX_CLOCK_LENGTH = 5
          LOGFILE = 'tangential-ocr.log'

          private

          def locate_game_clock!(directory_path)
            probe_path = "#{directory_path}/probe.png"
            matches = []
            MAX_PROBES.times do |index|
              seek = PROBE_START + (index * PROBE_STEP)
              _, _, status = py_exec("ffmpeg -y -ss #{seek} -i '#{@source_path}' -frames:v 1 '#{probe_path}'")
              raise FragmentExtractionError unless status.success? && File.exist?(probe_path)

              box = detect_clock_box(probe_path)
              next unless box

              matches.select!(&->(match) { match_box_position?(match, box) })
              matches << box
              return box if matches.size >= REQUIRED_MATCHES
            end

            nil
          end

          def match_box_position?(match, box)
            (match[:left] - box[:left]).abs <= POSITION_TOLERANCE &&
              (match[:top] - box[:top]).abs <= POSITION_TOLERANCE
          end

          def detect_clock_box(probe_path)
            stdout, _, status = py_exec("tesseract '#{probe_path}' stdout --psm 11 tsv")
            return unless status.success?

            # columns: ...left(6) top(7) width(8) height(9) conf(10) text(11)
            words = stdout.lines.drop(1).filter_map(&->(line) {
              cols = line.chomp.split("\t")
              text = cols[TEXT_LOCATION_INDEX]&.strip
              next if text.blank? || cols[10].to_f.negative?

              left, top, width, height = cols[6..9].map(&:to_i)
              { left:, top:, width:, height:, text: }
            })

            clock = words.find(&->(word) { word[:text].match?(@provider.game_clock_attributes[:pattern]) })
            return unless clock

            neighbours = words.reject(&->(word) { word.equal?(clock) }).select(&->(word) { same_line?(clock, word) })
            pad_clock_box(clock, neighbours:)
          end

          def same_line?(clock, word)
            overlap = [clock[:top] + clock[:height], word[:top] + word[:height]].min - [clock[:top], word[:top]].max
            overlap >= clock[:height] * 0.5
          end

          def pad_clock_box(clock, neighbours:)
            left, top, width, height, text = clock.values_at(*%i(left top width height text))
            right = left + width
            char_width = width.to_f / text.length
            margin = (height * 0.25).round
            pad_left = (([MAX_CLOCK_LENGTH - text.length, 0].max * char_width) + margin).round

            left_limit = neighbours.select(&->(word) { word[:left] + word[:width] <= left })
              .map(&->(word) { word[:left] + word[:width] + NEIGHBOUR_GAP }).max || 0
            right_limit = neighbours.select(&->(word) { word[:left] >= right })
              .map(&->(word) { word[:left] - NEIGHBOUR_GAP }).min

            padded_left = [left - pad_left, left_limit, 0].max
            padded_right = [right + margin, right_limit].compact.min
            padded_top = [top - margin, 0].max

            {
              left:   padded_left,
              top:    padded_top,
              width:  padded_right - padded_left,
              height: height + (top - padded_top) + margin,
            }
          end

          def clock_assignment_mixin
            Concerns::GameFragmentExtraction::GameClockAssignment::TangentialDependence
          end
        end
      end
    end
  end
end
