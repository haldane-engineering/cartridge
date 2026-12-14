# frozen_string_literal: true

module CartridgeCore
  module Refinements
    module StringRefinement
      refine String do
        def highlight
          gsub(' ', '').prepend('#')
        end
      end
    end
  end
end
