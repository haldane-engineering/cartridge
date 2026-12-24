# frozen_string_literal: true

module CartridgeCore
  module Entities
    module Stops
      class SpawnedProcess
        include CartridgeCore::Services::Concerns::Tracing

        def initialize
          @reconciler = ::CartridgeCore::Entities::Reconciler.new
        end
      end
    end
  end
end
