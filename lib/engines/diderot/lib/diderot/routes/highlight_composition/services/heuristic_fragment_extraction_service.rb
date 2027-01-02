# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        class HeuristicFragmentExtractionService < BaseService
          include Concerns::GameFragmentExtraction::Executable

          BASE_CROP_PADDING = 6
          LOGFILE = 'heuristic-ocr.log'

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
              return box if matches.size <= REQUIRED_MATCHES
            end
          end

          def match_box_position?(match, box)
            match[:left] - box[:left] <= POSITION_TOLERANCE && match[:top] - box[:top] <= POSITION_TOLERANCE
          end

          def detect_clock_box(probe_path)
            stdout, _, status = py_exec("tesseract '#{probe_path}' stdout --psm 11 tsv")
            return unless status.success?

            row_entries = stdout.lines.drop(1).map(&->(line) { line.chomp.split("\t") })
            # columns: ...left(6) top(7) width(8) height(9) conf(10) text(11)
            row = row_entries.find(&->(cols) {
              cols[TEXT_LOCATION_INDEX]&.match?(@provider.game_clock_attributes[:pattern])
            })
            return unless row

            left, top, width, height = row[6..9].map(&:to_i)
            pad_clock_box(left:, top:, width:, height:)
          end

          def pad_clock_box(left:, top:, width:, height:)
            pad_left = (height * 2.2).round
            pad_rest = (height * 0.25).round

            {
              left:   [left - pad_left, 0].max,
              top:    [top - pad_rest, 0].max,
              width:  width + pad_left + pad_rest,
              height: height + (pad_rest * 2),
            }
          end

          def clock_assignment_mixin
            # Statistical significance between heuristc clock assignment and tangential neccesitates this coercion.
            # We naturally should use the heuristic mixin here, but I compared 15k extracted events to 805
            # using the same logfile.
            Concerns::GameFragmentExtraction::GameClockAssignment::TangentialDependence
          end
        end
      end
    end
  end
end
