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
            stop_virtual_display!
          end

          private

          # @param [String] output_path
          # @param [Numeric, nil] duration seconds to record; nil = until stopped
          # @return [Integer] process id for screen capture

          def record_screen!(output_path, duration: nil)
            cmd = [
              'ffmpeg',
              '-y',
              '-nostdin',
              '-loglevel',
              'warning',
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
              "#{CAPTURE_DISPLAY}+0,0",
              '-thread_queue_size',
              '1024',
              '-f',
              'pulse',
              '-i',
              CAPTURE_AUDIO,
              '-map',
              '0:v',
              '-map',
              '1:a',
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
              '48000',
              '-af',
              'aresample=async=1', # keeps audio in sync with video
              '-movflags',
              '+faststart',
              *(duration ? ['-t', duration.to_f.ceil.to_s] : []),
              output_path,
            ]
            exec(cmd)
          end

          # SIGINT lets ffmpeg finalize the MP4; SIGKILL leaves it unplayable.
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
              # Hide the "Chrome is being controlled by automated software" banner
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
            sleep 1.5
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
