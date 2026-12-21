# frozen_string_literal: true

require 'capybara/dsl'

module Diderot
  module Providers
    module Replays
      class Crackstreams
        include Capybara::DSL
        include ::Diderot::Concerns::CommandTools::Brew
        include ::Diderot::Providers::Replays::Concerns::ContentStreamable
        include CartridgeCore::Services::Concerns::Tracing

        def self.call(game, **opts) = new(game, **opts).call

        def initialize(game, provider: nil)
          @game = game
          @provider = provider
          @stream_status = initial_stream_status
        end

        private

        attr_reader :game, :provider

        def stream_and_capture!
          visit(configuration[:url])
          original_window = current_window
          pause!

          click_link(href: configuration[:nba_anchor_href], match: :first)
          pause!

          g_links = [game.participants, game.participants.reverse].flat_map(&->(teams) {
            teams.map(&->(team) {
              team = ::Nba::TeamDecorator.decorate(team)
              team.full_name(context: :special).downcase.tr(' ', '-')
            }).join('-vs-')
          })

          stream_links = g_links.map(&->(link) {
            html_content.at_xpath("//a[contains(@href, '#{link}')]")
          }).compact
          trace!("game_links: #{g_links}")
          raise if stream_links.empty?

          page.find(:xpath, stream_links.first.path).click
          block_ad_scripts!
          pause!

          find(configuration[:overlay_wrapper_id]).click
          pause!

          switch_to_window(original_window)
          start_stream!
          unmute_and_fullscreen_stream(original_window:)
          pause!

          start_screen_capture!
        end

        def unmute_and_fullscreen_stream(original_window:)
          # 1. Kill window.open at the browser context level for ALL frames
          page.driver.browser.execute_cdp(
            'Page.addScriptToEvaluateOnNewDocument',
            source: 'window.open = function() { return null; };',
          )

          iframe_element = find('iframe[src*="crack-nba"]', wait: 15)

          within_frame(iframe_element) do
            page.execute_script(<<~JS)
              window.open = function() { return null; };
              document.querySelectorAll('a[target="_blank"]').forEach(a => a.removeAttribute('target'));
            JS
          end

          # 3. Perform clicks cleanly without any popups opening
          max_attempts = 15
          attempts = 0

          loop do
            break if attempts >= max_attempts

            attempts += 1

            within_frame(iframe_element) do
              is_playing = page.evaluate_script(<<~JS)
                (function() {
                  var v = document.getElementById('video');
                  return v && !v.paused;
                })()
              JS
              break if is_playing

              if page.has_css?(configuration[:stream_play_btn_id], visible: true)
                play_el = find(configuration[:stream_play_btn_id])
                begin
                  play_el.click
                rescue
                  page.driver.browser.action.click(play_el.native).perform
                end
              elsif page.has_css?('#playBtn', visible: true)
                play_el = find('#playBtn')
                begin
                  play_el.click
                rescue
                  page.driver.browser.action.click(play_el.native).perform
                end
              end
            end

            sleep 0.8
          end

          sleep 2
          # 4. Unmute and fullscreen
          within_frame(iframe_element) do
            page.execute_script(<<~JS)
              (function() {
                var video = document.getElementById('video');
                if (video) {
                  video.muted = false;
                  video.volume = 1.0;
                }
              })();
            JS
            # keyboard shortcut f works with cs
            page.driver.browser.action.send_keys('f').perform
          end

          switch_to_window(original_window)
          sleep 1.second
        end

        def configuration
          @configuration ||= {
            url:                'https://crackstreams.mx',
            nba_anchor_href:    '/league/nbaregular66',
            stream_load_buffer: 6.seconds,
            overlay_wrapper_id: '#videoPlayer',
            stream_play_btn_id: '#big-play',
            unmute_button_text: 'UNMUTE_ME',
          }
        end

        def start_screen_capture!
          output_path = "#{game.assets_directory}/source/capture.mp4"
          trace!("out: #{game.assets_directory}")
          out, err, status = record_screen!(output_path)
          puts out
          if err
            require 'pry'
            binding.pry
            raise
          end
          # Periodically check for stream conclusion every 5 minutes
          sleep 15
          # loop do
          #   sleep 300
          #   if page.has_content?(configuration[:stream_ended_text])
          #     end_stream!
          #     break
          #   end
          # end
          gracefully_shutdown_stream!(status.pid)
        end

        def gracefully_shutdown_stream!(pid)
          stop_screen_recording!(pid)
        end

        def initial_stream_status = :queued
        def start_stream! = @stream_status = :started
        def end_stream! = @stream_status = :ended
        def stream_ended? = @stream_status == :ended
      end
    end
  end
end
