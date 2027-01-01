# frozen_string_literal: true

module Diderot
  module Routes
    module HighlightComposition
      module Services
        module Concerns
          module GameFragmentExtraction
            module GameClockAssignment
              module Heuristic
                def assign_game_clock!(line, fragment)
                  matches = line.match(/lavfi\.ocr\.text=(\d+:\d+|\d+\.\d+)/)
                  fragment.game_clock = line.split('=').last if matches.present?
                  fragment
                end
              end

              module TangentialDependence
                def assign_game_clock!(line, fragment)
                  # extract only the clock token so stray neighbouring digits (e.g. "1 7:43 24") don't pollute the reading
                  ocr_text = line.split('=', 2).last.to_s
                  clock = ocr_text[/(?<![\d:.])(?:1[0-2]|\d):[0-5]\d(?![\d:.])|(?<![\d:.])\d{1,2}\.\d(?![\d:.])/]
                  fragment.game_clock = clock if clock
                  fragment
                end
              end
            end
          end
        end
      end
    end
  end
end
