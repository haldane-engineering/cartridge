# frozen_string_literal: true

module Diderot
  module Providers
    class Base
      def distribution_parameters_from_game(*args)
        raise NotImplementedError
      end

      def generate_highlight_fragments(*args)
        raise NotImplementedError
      end

      def throttle!
        raise NotImplementedError
      end

      def match_game_state?(*args)
        raise NotImplementedError
      end

      def complete_game?(*args)
        raise NotImplementedError
      end

      def pbp_attributes_for(*args)
        raise NotImplementedError
      end
    end
  end
end
