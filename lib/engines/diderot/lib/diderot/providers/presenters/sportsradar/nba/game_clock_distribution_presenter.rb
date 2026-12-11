# frozen_string_literal: true

module Diderot
  module Providers
    module Presenters
      module Sportsradar
        module Nba
          class GameClockDistributionPresenter
            def present(start_time, end_time = 0.0, step_seconds: 1, pad_minutes: false)
              start_tenths = parse_clock_to_tenths(start_time)
              end_tenths   = parse_clock_to_tenths(end_time)
              fmt   = pad_minutes ? '%02d:%02d' : '%d:%02d'
              floor = [end_tenths, 10].max

              whole_ticks = start_tenths.step(floor, -(step_seconds * 10)).map(&->(t) { format(fmt, *(t / 10).divmod(60)) }) if start_tenths >= floor
              tenth_ticks = [start_tenths, 9].min.downto(end_tenths).map(&->(time) {  format('0.%d', time) }) if end_tenths < 10
              whole_ticks + tenth_ticks
            end

            private

            def parse_clock_to_tenths(value)
              str = value.to_s.strip
              return ::Regexp.last_match(1).to_i if str.match?(/\A0\.(\d)\z/)

              mins, secs = str.tr(':', '.').split('.', 2)
              seconds = secs ? secs.ljust(2, '0')[0, 2].to_i : 0
              (mins.to_i * 60 + seconds) * 10
            end
          end
        end
      end
    end
  end
end
