# frozen_string_literal: true

require 'cartridge_core/entities/execution_schedule'

module CartridgeCore
  module Queueing
    module Runners
      class Internal < CartridgeCore::Queueing::Runners::Base
        include ::CartridgeCore::Services::Concerns::Tracing
        extend ::CartridgeCore::Services::Concerns::AsynchronousExecution

        class << self
          attr_accessor :execution_state

          def start!
            @@execution_state = :running
            new.start!
          end

          def running?
            defined?(@@execution_state) &&
              @@execution_state == :running
          end

          def anonymized_worker
            ::CartridgeCore::Queueing::Entities::Internal::Worker.new
          end
        end

        async def start!
          task = Concurrent::TimerTask.new(execution_interval: 30, run_now: true) do
            run!
          end
          task.execute
          sleep while task.running?
        ensure
          task.shutdown
        end

        # private

        def run!
          stored_executions = cache.get(execution_schedules: {
            status: CartridgeCore::Entities::EXECUTION_SCHEDULE_STATUSES[:scheduled],
            type:   :group,
          }).dig(:execution_schedules)

          stored_executions = stored_executions.map(&->(execution_json) {
            ::CartridgeCore::Entities::ExecutionSchedule.new(**execution_json)
          })

          actors = stored_executions.select(&:due?).map do |stored_execution|
            -> {
              begin
                timeline_execution = stored_execution.scheduled_timeline_execution
                timeline_from_cache = cache.get(timeline: {
                  id:   timeline_execution.timeline_id,
                  type: :single,
                })
                trace!("processing stored_execution of timeline: #{timeline_execution.timeline_id}, id: #{timeline_execution.id} context: #{timeline_execution.serialized_context}")

                timeline = ::CartridgeCore::Entities::Tree.new(**timeline_from_cache.dig(:timeline))
                definition = cache.get(definition: { id: timeline.definition_id, type: :single }).dig(:definition)
                definitions = [[timeline.key, JSON.parse(definition[:raw])]].to_h
                orchestrator_params = {
                  scheduled_timeline_execution: timeline_execution,
                  definitions:                  { timelines: definitions.deep_symbolize_keys },
                }

                timeline_key = timeline.key.to_sym
                ::CartridgeCore::Orchestrator.call(timeline_key, **orchestrator_params.merge(timeline.context.to_h))
                [timeline_execution, stored_execution].each { _1.set(status: :processed).persist!(timeline) }

                trace!("completed stored_execution of timeline: #{timeline_key}, id: #{timeline_execution.id}")
              rescue
                # [timeline_execution, stored_execution].each { _1.set(status: :failed).persist!(timeline) }
                trace!("failed execution of stored_execution of timeline: #{timeline_key}, id: #{timeline_execution.id}")
              end
            }
          end
          actors.each(&:call)
        end

        def reconciler
          ::CartridgeCore::Entities::Reconciler.new
        end

        def cache
          @cache ||= ::CartridgeCore::ICache.new
        end
      end
    end
  end
end
