# frozen_string_literal: true

require 'cartridge_core/entities/execution_schedule'

module CartridgeCore
  module Services
    module Timelines
      class ScheduledExecutionResolver
        def resolve!(select_execution_ids)
          timeline_executions = cache.get(scheduled_timeline_executions:  {
            status: CartridgeCore::Entities::EXECUTION_SCHEDULE_STATUSES[:scheduled],
          }).dig(:scheduled_timeline_executions)

          timeline_executions = timeline_executions.map(&->(execution_json) {
            ::CartridgeCore::Entities::ScheduledTimelineExecution.new(**execution_json)
          })

          # TODO: Add group finders to redis adapter, so we can query directly for array inclusion.
          match = ->(execution) { select_execution_ids.include?(execution.id) }
          timeline_executions.select(&match).each do |execution|
            timeline = JSON.parse(cache.get({ timelines: { id: execution.timeline_id } }))
            ::CartridgeCore::Orchestrator(timeline.dig(:key), scheduled_timeline_execution: execution)
            execution.set(state: :processed).persist!
          end
        end

        private

        def cache
          @cache ||= ::CartridgeCore::ICache.new
        end
      end
    end
  end
end
