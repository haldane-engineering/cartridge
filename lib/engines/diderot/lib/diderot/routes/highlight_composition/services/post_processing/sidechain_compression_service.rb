# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        module PostProcessing
          class SidechainCompressionService < BaseService
            include ::Diderot::Concerns::ExternalRequestCacheable
            include ::Diderot::Concerns::CommandTools::Brew

            def self.call(*args) = new(*args).call

            def initialize(source, root)
              @source = Rails.root.join(source).to_s
              @root = root
            end

            def call
              safely_execute do
                transposable_audio_urls = Rails.application.credentials.dig(*%i(diderot post_processing sources))
                transposable_audio_files = transposable_audio_urls.entries.map(&method(:download_with_cache!))
                audio_path = transposable_audio_files.sample.path
                output_path = Rails.root.join(@root, 'compressed.mp4').to_s
                _, err, status = exec(exec_cmd(audio_path, output_path))
                return context.fail!(error: err) unless status.success?
              ensure
                transposable_audio_files.each(&:close!)
              end
            end

            private

            def download_with_cache!((key, url))
              _, bytes = cache_stream!("--#{url}", &->(io) { HTTParty.get(url, stream_body: true) { io.write(_1) } })
              tmpfile = Tempfile.new([key.to_s, '.mp3'], binmode: true)
              cmd = ['ffmpeg', '-y', '-i', 'pipe:0', '-vn', '-c:a', 'libmp3lame', '-b:a', '192k', tmpfile.path]
              exec(cmd, nil, binmode: true, stdin_data: bytes.b)
              tmpfile
            end

            def exec_cmd(audio_path, output_path)
              [
                'ffmpeg',
                '-y',
                '-i',
                @source,
                '-stream_loop',
                '-1',
                '-i',
                audio_path,
                '-filter_complex',
                '[0:a]volume=0.003[a0];[1:a]volume=1.0[a1];[a0][a1]amix=inputs=2:duration=first:normalize=0[aout]',
                '-map',
                '0:v:0',
                '-map',
                '[aout]',
                '-c:v',
                'copy',
                '-c:a',
                'aac',
                '-shortest',
                output_path,
              ]
            end
          end
        end
      end
    end
  end
end
