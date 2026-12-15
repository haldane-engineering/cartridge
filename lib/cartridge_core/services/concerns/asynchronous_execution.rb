# frozen_string_literal: true

module CartridgeCore
  module Services
    module Concerns
      module AsynchronousExecution
        def async(original_method_name)
          method_alias = "__#{original_method_name}__"
          alias_method method_alias, original_method_name

          define_method(original_method_name, &->(*args) {
            ::CartridgeCore::Entities::Reconciler.new.concurrently_execute_with_reconciliation!(
              [->() { __send__(method_alias, *args) }], false
            )
          })
        end
      end
    end
  end
end
