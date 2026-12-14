# frozen_string_literal: true

require 'sidekiq'
module CartridgeCore
  module Queueing
    module Runners
      class Sidekiq < CartridgeCore::Queueing::Runners::Base
        
        class << self
          def anonymized_worker
            Class.new.tap do |worker_class|
              worker_class.include(::Sidekiq::Job)
              worker_class.queue_as(:default)
              worker_class.define_singleton_method(:perform, &->(*args) {
                 ::CartridgeCore::Services::Timelines::ScheduledExecutionResolver.new
                 .resolve!([args.first])
              })
            end
          end

          def running?
            Sidekiq::ProcessSet.new.size > 0
          rescue Redis::BaseError, Sidekiq::RedisConnectionError
            raise MissingProcessError
          end
        end

        class MissingProcessError < StandardError; end;
      end
    end
  end
end
