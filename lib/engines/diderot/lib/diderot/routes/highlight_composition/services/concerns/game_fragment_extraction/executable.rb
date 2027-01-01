# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        module Concerns
          module GameFragmentExtraction
            module Executable
              extend ActiveSupport::Concern
              extend ContextCacheable

              include Diderot::Concerns::CommandTools::Python
              include ::CartridgeCore::Services::Concerns::Tracing

              FRAGMENT_KEYS = %i(game_clock real_video_time)
              CLOCK_PATTERN = /\A(1[0-2]|\d):[0-5]\d\z/
              PROBE_START = 1320 # always start at 20 minutes
              PROBE_STEP = 60 # increment by 2 miunutes in every loop
              MAX_PROBES = 180
              REQUIRED_MATCHES = 3
              POSITION_TOLERANCE = 40
              TEXT_LOCATION_INDEX = 11
              BASE_CROP_PADDING = 6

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

                  parser_params = { game:, provider:, logfile: self.class::LOGFILE }
                  parser_class = Diderot::Routes::HighlightComposition::Services::GameLogParser.new(**parser_params)
                  parser_class.singleton_class.include(clock_assignment_mixin)
                  ctx = parser_class.call
                  raise FragmentExtractionError, ctx.errors.first.to_s unless ctx.success?

                  composition_threshold = ReplayCompositionService::MIN_FRAGMENTS_SIZE
                  trace!("fragments: #{ctx.payload.size}/#{composition_threshold}")

                  if ctx.payload.size < composition_threshold
                    return fail!(error: ReplayCompositionService::InsufficientFragmentsError.new("#{ctx.payload.size}/#{composition_threshold}"))
                  end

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
                  metadata=print:key=lavfi.ocr.text:file='#{directory_path}/#{self.class::LOGFILE}'" -f null -
                cmd
                py_exec(execute_ocr_cmd)
              end

              class FragmentExtractionError < ArgumentError; end
            end
          end
        end
      end
    end
  end
end
