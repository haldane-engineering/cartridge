# frozen_string_literal: true

module CartridgeCore
  module Services
    module Concerns
      module Tracing
        def trace!(message)
          Rails.logger.info("#{self.class.name}: #{message}")
        end
      end
    end
  end
end
