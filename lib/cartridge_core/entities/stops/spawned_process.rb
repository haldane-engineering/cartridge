# frozen_string_literal: true

module CartridgeCore
  module Entities
    module Stops
      class SpawnedProcess
        include CartridgeCore::Services::Concerns::Tracing

        private

        def reconciler
          @reconciler ||= ::CartridgeCore::Entities::Reconciler.new
        end
      end
    end
  end
end
