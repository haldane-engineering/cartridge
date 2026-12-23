# frozen_string_literal: true

require 'capybara/dsl'
require 'selenium-webdriver'

module Diderot
  module Providers
    module Replays
      module Concerns
        module ContentStreamable
          include ::Diderot::Concerns::CommandTools::Brew
          include ::Diderot::Providers::Replays::Concerns::CrossPlatformCaptureTools

          CAPTURE_WIDTH = 1920
          CAPTURE_HEIGHT  = 1080
          CAPTURE_FPS     = 30
          CAPTURE_DISPLAY = ':99.0'
          CAPTURE_AUDIO   = 'virtual_speaker.monitor'

          POPUNDER_PATTERNS = %w[
            *popads.net*
            *popcash.net*
            *propellerads.com*
            *onclickads.net*
            *adsterra.com*
            *exoclick.com*
            *juicyads.com*
            *hilltopads.net*
            *adcash.com*
            *clickadu.com*
            *trafficjunky.net*
            *doubleclick.net*
            *googlesyndication.com*
            *yamaexchange.com*
          ].freeze

          def call
            setup_virtual_environment
            register_selenium_driver
            stream_and_capture!
          ensure
            teardown_browser!
            teardown_virtual_environment
          end

          private

          # @param [String] output_path
          # @param [Numeric, nil] duration seconds to record; nil = until stopped
          # @return [Integer] process id for screen capture
          def record_screen!(output_path, duration: 60)
            cmd = [
              'ffmpeg',
              '-y',
              '-nostdin',
              '-loglevel',
              'warning',
              *capture_input_args,
              *capture_map_args,
              *capture_video_filters,
              '-r',
              CAPTURE_FPS.to_s,
              '-c:v',
              'libx264',
              '-preset',
              'veryfast',
              '-crf',
              '23',
              '-pix_fmt',
              'yuv420p',
              '-c:a',
              'aac',
              '-b:a',
              '128k',
              '-ar',
              CAPTURE_AUDIO_RATE.to_s,
              '-af',
              'aresample=async=1',
              '-movflags',
              '+faststart',
              *(duration ? ['-t', duration.to_f.ceil.to_s] : []),
              output_path,
            ]
            audio_cmd = capture_audio_command
            return exec(cmd) unless audio_cmd

            exec([audio_cmd.first, '--version'])
            exec(%w[ffmpeg -version])
            # TODO: move to command tools
            Open3.pipeline(audio_cmd, cmd)
          end

          def stop_screen_recording!(pid, timeout: 15)
            Process.kill('INT', pid)
            waiter = Process.detach(pid)
            return if waiter.join(timeout)

            Process.kill('KILL', pid)
            waiter.join
          rescue Errno::ESRCH, Errno::ECHILD
            nil
          end

          def register_selenium_driver
            Capybara.register_driver :selenium_chrome do |app|
              options = Selenium::WebDriver::Chrome::Options.new
              options.add_argument('--disable-gpu')
              options.add_argument('--no-sandbox')
              options.add_argument('--window-size=1920,1080')
              options.add_preference('profile.default_content_setting_values.popups', 2)
              options.add_argument('--disable-blink-features=AutomationControlled')
              options.exclude_switches
              options.add_preference(:use_automation_extension, false)
              options.add_argument('--user-agent=Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36')
              options.add_argument('--kiosk') # no tabs, no address bar
              options.add_argument('--window-position=0,0')
              options.add_argument('--autoplay-policy=no-user-gesture-required')
              options.add_argument('--disable-infobars')
              Capybara::Selenium::Driver.new(app, browser: :chrome, options:) # headless_chrome in prod
            end
            Capybara.default_driver = :selenium_chrome
            Capybara.current_driver = :selenium_chrome
            Capybara.run_server = false
          end

          def block_ad_scripts!
            browser = page.driver.browser
            browser.execute_cdp('Network.enable')
            browser.execute_cdp('Network.setBlockedURLs', urls: POPUNDER_PATTERNS)
          end

          def html_content
            @html_content ||= Nokogiri::HTML(page.body)
          end

          def pause!
            sleep 5
          end

          def teardown_browser!
            Capybara.current_session.driver.quit
          rescue StandardError => e
            Rails.logger.warn("[Streameast] browser teardown failed: #{e.class}: #{e.message}")
          end
        end
      end
    end
  end
end
