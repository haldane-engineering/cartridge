# frozen_string_literal: true

require 'open3'

module Diderot
  module Providers
    module Replays
      module Concerns
        module CrossPlatformCaptureTools
          CAPTURE_WIDTH  = 1920
          CAPTURE_HEIGHT = 1080
          CAPTURE_FPS    = 30
          CAPTURE_AUDIO_RATE     = 48_000
          CAPTURE_AUDIO_CHANNELS = 2

          # Linux
          DISPLAY_NUM = 99
          PULSE_SINK  = 'virtual_speaker'

          # macOS
          MAC_SCREEN       = 'Capture screen 0'
          MAC_AUDIO_DEVICE = 'BlackHole 2ch'

          private

          def macos?
            RUBY_PLATFORM.include?('darwin')
          end

          def setup_virtual_environment
            macos? ? setup_macos_environment : setup_linux_environment
          end

          def teardown_virtual_environment
            macos? ? teardown_macos_environment : stop_virtual_display!
          end

          def setup_linux_environment
            ENV['DISPLAY'] = ":#{DISPLAY_NUM}"
            start_virtual_display!

            exec('pulseaudio -D --exit-idle-time=-1') unless pulse_running?
            unless pulse_sink_loaded?
              exec("pactl load-module module-null-sink sink_name=#{PULSE_SINK}")
            end
            exec("pactl set-default-sink #{PULSE_SINK}")
          end

          def setup_macos_environment
            err = "#{MAC_AUDIO_DEVICE} not found. Install with: brew install blackhole-2ch switchaudio-osx"
            raise err if command_output('SwitchAudioSource -a -t output').exclude?(MAC_AUDIO_DEVICE)

            @previous_audio_output = command_output('SwitchAudioSource -c -t output').strip
            exec(%(SwitchAudioSource -s "#{MAC_AUDIO_DEVICE}" -t output))
          end

          def teardown_macos_environment
            return if @previous_audio_output.to_s.empty?

            exec(%(SwitchAudioSource -s "#{@previous_audio_output}" -t output))
          end

          def start_virtual_display!
            clear_stale_display_lock!
            _, _, _, wait_thread = exec(
              "Xvfb :#{DISPLAY_NUM} -screen 0 #{CAPTURE_WIDTH}x#{CAPTURE_HEIGHT}x24 -ac -nolisten tcp",
              nil,
              spawn: true,
            )
            @xvfb_pid = wait_thread.pid
            Process.detach(@xvfb_pid)
            wait_for_display!
          end

          def stop_virtual_display!
            return unless @xvfb_pid

            Process.kill('TERM', @xvfb_pid)
          rescue Errno::ESRCH
            nil
          end

          def wait_for_display!(timeout: 10)
            socket = "/tmp/.X11-unix/X#{DISPLAY_NUM}"
            deadline = monotonic_now + timeout
            until File.socket?(socket)
              raise "Xvfb exited before :#{DISPLAY_NUM} was ready" unless process_alive?(@xvfb_pid)
              raise "Xvfb did not open :#{DISPLAY_NUM} within #{timeout}s" if monotonic_now > deadline

              sleep 0.1
            end
          end

          def clear_stale_display_lock!
            lock = "/tmp/.X#{DISPLAY_NUM}-lock"
            return unless File.exist?(lock)

            pid = File.read(lock).strip.to_i
            File.delete(lock) unless pid.positive? && process_alive?(pid)
          end

          def pulse_running?
            system('pulseaudio --check', out: File::NULL, err: File::NULL)
          end

          def pulse_sink_loaded?
            command_output('pactl list short sinks').include?(PULSE_SINK)
          end

          def capture_input_args
            return macos_input_args if macos?

            linux_input_args
          end

          def macos_input_args
            @macos_input_args ||= [
              '-thread_queue_size',
              '1024',
              '-f',
              'avfoundation',
              '-capture_cursor',
              '0',
              '-framerate',
              CAPTURE_FPS.to_s,
              '-pixel_format',
              'uyvy422',
              '-i',
              "#{MAC_SCREEN}:none",
              # Audio arrives as raw PCM on stdin from capture_audio_command (sox).
              '-thread_queue_size',
              '1024',
              '-f',
              'f32le',
              '-ar',
              CAPTURE_AUDIO_RATE.to_s,
              '-ac',
              CAPTURE_AUDIO_CHANNELS.to_s,
              '-i',
              'pipe:0',
            ]
          end

          def capture_audio_command
            return unless macos?

            [
              'sox',
              '-q',
              '-t',
              'coreaudio',
              MAC_AUDIO_DEVICE,
              '-t',
              'raw',
              '-e',
              'floating-point',
              '-b',
              '32',
              '-r',
              CAPTURE_AUDIO_RATE.to_s,
              '-c',
              CAPTURE_AUDIO_CHANNELS.to_s,
              '-',
            ]
          end

          def linux_input_args
            @linux_input_args ||= [
              '-thread_queue_size',
              '1024',
              '-f',
              'x11grab',
              '-draw_mouse',
              '0',
              '-framerate',
              CAPTURE_FPS.to_s,
              '-video_size',
              "#{CAPTURE_WIDTH}x#{CAPTURE_HEIGHT}",
              '-i',
              ":#{DISPLAY_NUM}.0+0,0",
              '-thread_queue_size',
              '1024',
              '-f',
              'pulse',
              '-i',
              "#{PULSE_SINK}.monitor",
            ]
          end

          def capture_map_args
            ['-map', '0:v', '-map', '1:a']
          end

          # Retina screens capture at native resolution; normalise to 1080p-ish width.
          def capture_video_filters
            macos? ? ['-vf', "scale=#{CAPTURE_WIDTH}:-2"] : []
          end

          def capture_chrome_arguments
            args = %w[
              --kiosk
              --window-position=0,0
              --autoplay-policy=no-user-gesture-required
              --disable-infobars
            ]
            args << "--window-size=#{CAPTURE_WIDTH},#{CAPTURE_HEIGHT}" unless macos?
            args
          end

          def command_output(cmd)
            out, = Open3.capture2e(cmd)
            out
          rescue Errno::ENOENT
            ''
          end

          def process_alive?(pid)
            return false unless pid

            Process.kill(0, pid)
            true
          rescue Errno::ESRCH
            false
          rescue Errno::EPERM
            true
          end

          def monotonic_now
            Process.clock_gettime(Process::CLOCK_MONOTONIC)
          end
        end
      end
    end
  end
end
