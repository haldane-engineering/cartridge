# frozen_string_literal: true

module CartridgeCore
  module Entities
    module TreeStates
      CommitState = Struct.new(*%i(original final), keyword_init: true) do
      end
    end
  end
end
