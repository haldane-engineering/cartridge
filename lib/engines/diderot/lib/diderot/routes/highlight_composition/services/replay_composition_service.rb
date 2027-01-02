# frozen_string_literal: true

require 'find'

module Diderot
  module Routes
    module HighlightComposition
      module Services
        class ReplayCompositionService < BaseService
          include Diderot::Concerns::CommandTools::Python
          include ::CartridgeCore::Services::Concerns::Tracing

          MIN_FRAGMENTS_SIZE = 100

          # delete all .DS_Store files before invokation
          # find . -name ".DS_Store" -delete
          #
          # Diderot::Routes::HighlightComposition::Services::ReplayCompositionService.call(
          #   game: ::Diderot::Nba::Game.find(246),
          #   provider: ::Diderot::Providers::Sportsradar::Nba.new,
          #   composition: %i(holistic fractional),
          # )
          def self.call(**kwargs) = new(**kwargs).call

          # @param [::Diderot::Nba::Game] game
          # @param [::Diderot::Providers::Sportsradar::NBA] provider
          def initialize(game:, provider:, **opts)
            @game = game
            @provider = provider
            @opts = opts
            @fragments = []
          end

          def call
            safely_execute(rescue_from: [ReplayCompositionError, InsufficientFragmentsError]) do
              # dir_path here is the hashed id of the game - which serves as a store for all the files
              # during the composition process -> at this point the preceeding stop (source_population#game_replays_retriever)
              # should have populated it with the source file.
              dir_path = Digest::SHA256.hexdigest(@game.external_id)
              Rails.root.join("#{Digest::SHA256.hexdigest(@game.external_id)}/source")
              source_file = list_contained_files(Rails.root.join("#{Digest::SHA256.hexdigest(@game.external_id)}/source")).first
              chunks_dir = FileUtils.mkdir_p(Rails.root.join("#{dir_path}/fragments"))
              game_logs = game.game_log.raw_json
              # preselect the events: the preselection should return a list of Fragment objects
              # for nba highlights, I imagine we add a padding: 10 seconds after the previous event.
              # and 5 seconds into the next. These numbers should be configurable.
              # The current implementation naively adds 5 seconds pre and 3 seconds post event, which might work for now
              # but to make the highlights more fleshy, I imagine we want to change this. TODO: Add padding to start and end
              # each fragment
              extract_args = { source_path: source_file, game: @game, provider: @provider }
              extractor = ::Diderot::Routes::HighlightComposition::Services::HeuristicFragmentExtractionService

              extract_fragments = ->(cache_key) {
                extractor_ctx = extractor.new(**extract_args).call(cache_key)
                if extractor_ctx.success?
                  generation_args = { fragment_class: Fragment, game_logs:, timestamps: extractor_ctx.payload }
                  @fragments = @provider.generate_highlight_fragments(**generation_args).select(&:success?)
                  trace!("--#{extractor} fragments: #{@fragments.size}/#{MIN_FRAGMENTS_SIZE} ")
                end
              }

              extract_fragments.(cache_key_for(@game))
              if @fragments.size < MIN_FRAGMENTS_SIZE
                extractor = ::Diderot::Routes::HighlightComposition::Services::TangentialDependentFragmentExtractionService
                extract_fragments.(cache_key_for(@game, pkey: '-tg-fragments'))
                raise InsufficientFragmentsError if @fragments.size < MIN_FRAGMENTS_SIZE
              end

              # Sort first by period then by the video time. critically addresses inordinate events in playbyplay.
              fragments = @fragments.sort_by { [_1.period, _1.real_video_time] }
              fragments.each.with_index do |fragment, index|
                trace!("extracting fragment: #{index + 1}/#{fragments.size} slug: #{fragment.slug}")
                cmd = <<~cmd
                  ffmpeg -y -ss '#{fragment.start}' -i '#{source_file}' -t '#{fragment.duration_in_seconds}' \
                  -map 0:v:0 -map 0:a:0 -c:v libx264 -preset veryfast -crf 22 \
                  -c:a aac -ar 44100 -ac 2 -af aresample=async=1 \
                  '#{chunks_dir.first}/#{fragment.slug}.mp4'
                cmd
                output, err, status = py_exec(cmd)
                raise ReplayCompositionError.new, err unless status.success?

                fragment.set(success: status.success?, output: output)
              end

              # The assumption is that different events apply to different composition contexts.
              # For example. We might choose to render blocks in fractional videos for the nba, but choose not to for wnba.
              # because of reduced incidence. Also for more granular highlights (player specific) we should be able to
              # to pre-filter candidate events during composition.
              composition_args = { game:, dir_path:, chunks_dir:, provider: @provider }
              permissible_composition_types = %i(holistic fractional)
              (@opts.dig(:composition) & permissible_composition_types).each do |composition_type|
                applicable_fragments = @provider.apply_composition_filter!(fragments, context: composition_type)
                __send__(:"execute_#{composition_type}_composition!", applicable_fragments, **composition_args)
              end

              context.succeed(@game.id)
            end
          end

          private

          attr_reader :game

          def list_contained_files(dir_path)
            Find.find(dir_path.to_s).select(&->(path) { File.file?(path) })
          end

          def execute_holistic_composition!(fragments, dir_path:, chunks_dir:, game:, provider:)
            manifest_path = "#{dir_path}/manifest.txt"
            manifest_txt = fragments.filter(&:success?).each_with_index.reduce('', &->(sum, (fragment, index)) {
              sum += "#{index.zero? ? "" : "\n"} file #{chunks_dir.first}/#{fragment.slug}.mp4"
              sum
            })
            File.write(manifest_path, manifest_txt)

            output_directory = "#{dir_path}/dest/"
            FileUtils.mkdir_p(output_directory)

            f_path = "#{dir_path}/dest/#{game.full_identifier}.mp4"
            _, err, _ = py_exec("ffmpeg -f concat -safe 0 -i #{manifest_path} -map 0 -c copy '#{f_path}'")
            apply_sidechain_compression!(f_path, output_directory) if @opts[:apply_sidechain_compression]

            trace!("holistic_composition out: #{err}")
          end

          def execute_fractional_composition!(fragments, **opts)
            err = Concerns::DistributiveBatteries::FractionalComposition.compose!(
              fragments,
              **opts.merge(**@opts.slice(*%i(apply_sidechain_compression))),
            )
            trace!("fractional_composition out: #{err}")
          end

          def apply_sidechain_compression!(output_path, output_directory)
            PostProcessing::SidechainCompressionService.call(
              output_path,
              output_directory,
            )
          end

          def cache_key_for(game, pkey: '-fragments')
            [pkey, game.full_identifier, game.scheduled_at]
          end

          class ReplayCompositionError < StandardError; end
          class InsufficientFragmentsError < ArgumentError; end
        end

        # TODO: refactor to Entities::Fragment
        Fragment = Struct.new(
          *%i(id description start stop output success period status event_type real_video_time game_clock),
          keyword_init: true,
        ) do
          def set(**attributes)
            attributes.entries { |(k, v)| send(:"#{k}=", v) }
            self
          end

          def success?
            @status != :failed
          end

          def duration_in_seconds
            @duration_in_seconds ||= (to_h[:stop] - to_h[:start]).to_i
          end

          def assign_attributes!(**attributes)
            attributes.entries.each do |(key, value)|
              send(:"#{key}=", value)
            end
            self
          end

          def fail!
            @status = :failed
            self
          end

          def destination
            @destination = period ? "#{period + 1}/#{slug}" : slug
          end

          def slug
            @slug ||= begin
              description_parts = description.downcase.gsub(/[^a-z0-9\s]/i, '').strip.gsub(/\s+/, '-')
              "#{id}-#{description_parts}"
            end
          end
        end
      end
    end
  end
end
