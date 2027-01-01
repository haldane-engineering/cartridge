# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        module Concerns
          module DistributiveBatteries
            class FractionalComposition < BaseService
              include Diderot::Concerns::CommandTools::Python

              PROBE_START = 360
              PROBE_STEP = 60

              def self.compose!(fragments, **opts) = new.compose!(fragments, **opts)

              # @param [Array<::ReplayCompositionService::Fragment>] fragments list of fragments for the video
              # @param [::Diderot::Providers::Base] provider - standard provider
              def compose!(fragments, **options)
                # Get the total number of videos -> find the number of fractions for the provider
                # split the list of fragments into the quotient of (total_no_of_videos / fraction_count)
                # create a fractions folder, it should contain fraction_count number of folders.
                # at the end of the partitioning -> we should have the folder containing the manifest.txt
                # list of relevant fragments and an out.mp4 (which is the composed video).
                provider, directory_path, game = options.values_at(*%i(provider dir_path game))
                FileUtils.mkdir_p("#{directory_path}/fractions")
                quotient = (fragments.size / provider.composition_attributes[:fraction_count]).round

                # naive implementation to split evenly without game clock integrity - but in this context
                # I'd argue that the oversight is trivial since we end up distributing a continuous stream.-
                fragments.each_slice(quotient).map.with_index do |fragments, index|
                  group_directory = "#{directory_path}/fractions/#{index + 1}"
                  fragments_directory = Rails.root.join("#{directory_path}/fragments").to_s
                  FileUtils.mkdir_p(group_directory)
                  manifest_path = write_fragments_manifest!(fragments, group_directory, fragments_directory)

                  output_directory = "#{group_directory}/dest"
                  FileUtils.mkdir_p(output_directory)
                  output_path = "#{output_directory}/#{game.full_identifier}.mp4"

                  _, err, status = py_exec("ffmpeg -f concat -safe 0 -i #{manifest_path} -map 0 -c copy '#{output_path}'")
                  return err unless status.success?

                  _, err, status = generate_fraction_thumbnail!(group_directory, output_path)
                  return err unless status.success?

                  apply_sidechain_compression!(output_path, output_directory) if apply_sidechain_compression?(options)
                end
              end

              private

              def write_fragments_manifest!(fragments, manifest_directory, fragments_directory)
                manifest_path = "#{manifest_directory}/manifest.txt"
                manifest_txt = fragments.filter(&:success?).each_with_index.reduce('', &->(sum, (fragment, index)) {
                  sum += "#{index.zero? ? "" : "\n"} file #{fragments_directory}/#{fragment.slug}.mp4"
                  sum
                })
                File.write(manifest_path, manifest_txt)
                manifest_path
              end

              def generate_fraction_thumbnail!(directory, source)
                seek = PROBE_START + PROBE_STEP
                thumb_path = "#{directory}/thumb.png"
                py_exec("ffmpeg -y -ss #{seek} -i '#{source}' -frames:v 1 '#{thumb_path}'")
              end

              def apply_sidechain_compression!(output_path, output_directory)
                PostProcessing::SidechainCompressionService.call(
                  output_path,
                  output_directory,
                )
              end

              def apply_sidechain_compression?(options) = options.fetch(:apply_sidechain_compression, false)
            end
          end
        end
      end
    end
  end
end
