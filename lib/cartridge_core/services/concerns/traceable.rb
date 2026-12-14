# frozen_string_literal: true

module CartridgCore
  module Services
    module Concerns
      module Traceable
        def trace!(message)
          Rails.logger.info("#{self.class.name}: #{message}")
        end
      end
    end
  end
end
