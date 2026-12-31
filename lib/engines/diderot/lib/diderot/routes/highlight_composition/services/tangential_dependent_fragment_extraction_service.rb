# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        class TangentialDependentFragmentExtractionService < BaseService
          include Diderot::Concerns::CommandTools::Python

          FRAGMENT_KEYS = %i(game_clock real_video_time)
          CLOCK_PATTERN = /\A(1[0-2]|\d):[0-5]\d\z/
          PROBE_START = 1320 # always start at 20 minutes
          PROBE_STEP = 60 # increment by 2 miunutes in every loop
          MAX_PROBES = 180
          REQUIRED_MATCHES = 3
          POSITION_TOLERANCE = 40
          TEXT_LOCATION_INDEX = 11
          NEIGHBOUR_GAP = 2
          MAX_CLOCK_LENGTH = 5

          def initialize(source_path:, game:, provider:)
            @source_path = source_path
            @game = game
            @provider = provider
          end

          cache def call(_cache_key)
            safely_execute(rescue_from: [FragmentExtractionError]) do
              directory_path = Rails.root.join(Digest::SHA256.hexdigest(@game.external_id))
              _, err, status = generate_time_manifest!(directory_path)
              raise FragmentExtractionError, err unless status.success?

              ctx = Diderot::Routes::HighlightComposition::Services::GameLogParser.call(game:, provider:)
              raise FragmentExtractionError, ctx.errors.first.to_s unless ctx.success?
              raise ReplayCompositionService::InsufficientFragmentsError if ctx.payload.size < ReplayCompositionService::MIN_FRAGMENTS_SIZE

              context.succeed(ctx.payload)
            end
          end

          private

          attr_reader :source_path, :game, :provider

          def generate_time_manifest!(directory_path)
            game_clock_bound_box = locate_game_clock!(directory_path)
            raise FragmentExtractionError unless game_clock_bound_box

            left, top, width, height = game_clock_bound_box.values_at(*%i(left top width height))
            execute_ocr_cmd = <<~cmd
              ffmpeg -i #{@source_path} -an -vf "fps=2,crop=#{width}:#{height}:#{left}:#{top},\
              scale=iw*3:-1,format=gray,\
              ocr=whitelist='0123456789\\:.',\
              metadata=print:key=lavfi.ocr.text:file='#{directory_path}/ocr.log'" -f null -
            cmd
            py_exec(execute_ocr_cmd)
          end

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

          class FragmentExtractionError < ArgumentError; end
        end
      end
    end
  end
end
