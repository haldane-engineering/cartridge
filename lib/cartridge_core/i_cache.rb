# frozen_string_literal: true

# structure of the entire cache looks like this
# {
# in the future, we should store configurations, authors: a
# timelines: [{
# timeline_id: _timeline_id,
# definitions: {[ raw: stringified_hash_of_schema, id: generated_id, timestamp: Time.zone.now ]}
# db: {
#     head: _latest_commit_id,
#     trees: {
#      timestamp(123467908080): { #created_at, Time.zone.now.to_i
#         id: timestamp
#         current: { tl_tree_state_key_1: tl_tree_state_value_1, tl_tree_state_key_2: tl_tree_state_value_2 },
#         commits: [#RCommit<{ id: dfdf, commit: { id: _commit_id, changeset: [*changeset_list], initial_state: {}, final_state: {} }}>],
#         head: commit_id,
# .        parameters: {},
#         definitions: [{definition_id}],
#         routes: {
#             route_1: {
#                  tree_state: { **only_current_tree_state, commits: [{ #RCommit<{ id: dfdf, commit: { id: _commit_id, changeset: [*changeset_list], initial_state: {}, final_state: {} }}>}] },
# .                 when loading, set the main tree state key to the tl.tree_state and initial_state as the one loaded from cache,
#                  stops: {
#                      stop_1: { applied: true, changeset: [{ }], context: { parameters: {} }, name: stop_1 },
#                      stop_2: { applied: true, changeset: [{}] }} #end stops
#                     } #end route 1
# }  # end routes
#               }, # end tree_entry_1
#          },  # end trees
#      events: [{  title: event_title, metadata: {  using_commit_id: :xC12232345},
#             actor: ro_asfd.st_st_name_id, executor: ro_asf, id: 13wre }],
#
#   }
# }
# }]
module CartridgeCore
  class ICache
    include CartridgeCore::Errors::DynamicPropagation

    def initialize(adapter_type: :redis)
      @adapter = adapters[adapter_type].new(:cartridge)
      @factory = Factory.new
      adapter.setup!
    end

    # args here are timeline_id and the query opts (pagination and inclusionary attributes)
    def load!(*args)
      timeline = adapter.load!(*args)
      # return the head tree_state and the timeline in response
      current_tree_state_for_timeline = timeline[:trees].find { _1.deep_symbolize_keys[:head] == timeline[:head] }
      [current_tree_state_for_timeline, timeline]
    end

    # @param [String] timeline_id well, the id of the timeline
    # @param [Hash | nil] the initial definition json -> we use this to set up a new timeline instance
    # @param [Hash | nil] context -> user input for orchestration.
    def timeline_state_for(definition_id, initial_definition:, context:)
      @sample_definition = ::CartridgeCore::Entities::Definition.new(id: definition_id)
      timeline_from_cache = adapter.get(timeline: { definition_id: definition_id, type: :single }).dig(:timeline)
      timeline = timeline_from_cache.presence || setup_initial_timeline!(definition_id, initial_definition.to_json, context:)
      load!(timeline.dig(:id))
    end

    # args here are timeline_id and the timeline persistable_state
    def snapshot!(*args)
      adapter.snapshot!(*args)
    end

    delegate(*%i(root_get get), to: :adapter)

    private

    attr_reader :adapter

    def setup_initial_timeline!(definition_id, definition_json, context:)
      initial_tree_state = @factory.build(::CartridgeCore::Entities::TreeState, attributes_only: true)
      version_id = Time.zone.now.to_i.to_s
      tree_state = initial_tree_state.merge(**initial_tree_state_args(version_id, definition_id))
      timeline_tree = initial_timeline_tree(definition_id, definition_json, tree_state:, initial_timeline_head: version_id).merge(context:)
      snapshot!(definition_id, timeline_tree)
      adapter.load!(timeline_tree[:id])
    end

    def initial_tree_state_args(version_id, definition_id)
      @initial_tree_state_args ||= {
        version:         version_id,
        id:              version_id,
        head:            version_id,
        definition_id:,
        current:         {},
        applied_commits: [],
      }
    end

    # @param [String] definition_hash the id of the tineline definition
    # @param [String] the json string of the definition
    # @preturn [Hash] an empty hash with all entries empty
    #
    def initial_timeline_tree(definition_hash, definition_json, tree_state:, initial_timeline_head:)
      {
        id:                            definition_hash,
        head:                          initial_timeline_head,
        definition_id:                 definition_hash,
        execution_state:               ::CartridgeCore::Entities::TREE_EXECUTION_STATES[:initial],
        definitions:                   [{
          raw:       definition_json,
          id:        definition_hash,
          timestamp: initial_timeline_head,
        }],
        trees:                         [tree_state],
        commits:                       [],
        events:                        [],
        stop_processes:                [],
        stop_process_units:            [],
        scheduled_timeline_executions: [],
        execution_schedules:           [],
        context:                       {},
      }
    end

    def central_initial_timestamp = Time.parse('3rd Feb 1996 10:30pm').to_i

    def adapters
      {
        redis: ::CartridgeCore::Cache::Adapters::RedisAdapter,
      }
    end

    def factory(klass) = Factory.new(klass)

    class Factory
      class << self
        def initial_commit
          state_commit = build(::CartridgeCore::Entities::StopProcess)
          ::CartridgeCore::Entities::TreeStates::RepositoryCommit.new(
            commit: state_commit,
            id: state_commit.id,
            applied: true,
            applied_at: Factory.initial_timestamp,
          )
        end

        def initial_timestamp
          Time.parse('3rd Feb 1996 10:30pm').to_i # Thats my birthday :))
        end

        def sample_timeline
          r_timestamp = Time.parse('3rd Feb 1996 10:30pm').to_i # 823383000, My Birthday hahahahaha
          @sample_definition ||= build(::CartridgeCore::Entities::Definition)
          sample_route = build(::CartridgeCore::Entities::Route).build
          real_commit = build(::CartridgeCore::Entities::TreeStates::Commit)
          sample_parameter_set = build(::CartridgeCore::Entities::Trees::Parameter)
          sample_event = ::CartridgeCore::Entities::EventBus::Event.new(title: :initialized_state, id: r_timestamp)
          sample_stop_process = build(::CartridgeCore::Entities::StopProcess)
          sample_stop_process_unit = build(::CartridgeCore::Entities::Stoprocess::Unit)
          sample_scheduled_execution = build(::CartridgeCore::Entities::ScheduledTimelineExecution)
          sample_execution_schedule = build(::CartridgeCore::Entities::ExecutionSchedule)
          initial_commit = ::CartridgeCore::Entities::TreeStates::RepositoryCommit.new(
            commit: real_commit,
            id: real_commit.id,
            applied: true,
            applied_at: r_timestamp,
          )
          {
            id:                            SecureRandom.hex(8),
            head:                          r_timestamp,
            definition_id:                 @sample_definition.id,
            definitions:                   [{
              raw:       @sample_definition.to_json,
              id:        @sample_definition.id,
              timestamp: r_timestamp,
            }],
            trees:                         {
              "#{r_timestamp}": {
                current:        {},
                commits:        [initial_commit.persistable_state],
                stop_processes: [sample_stop_process.persistable_state],
                head:           initial_commit.id,
                parameters:     sample_parameter_set.persistable_state,
                definition_id:  @sample_definition.id,
                routes:         {
                  # see reference for structure -> should contain stops
                  route_1: sample_route.persistable_state,
                },
              },
            },
            commits:                       [initial_commit.persistable_state],
            events:                        [sample_event.persistable_state],
            stop_processes:                [sample_stop_process.persistable_state],
            stop_process_units:            [sample_stop_process_unit.persistable_state],
            scheduled_timeline_executions: [sample_scheduled_execution],
            execution_schedules:           [sample_execution_schedule],
          }
        end
      end

      def build(klass, attributes_only: false)
        @klass = klass
        factory_key = @klass.name.split('::').last.underscore.to_sym
        yaml_content = YAML.safe_load_file(Rails.root.join('lib/cartridge_core/cache/factory/samples.yml')).deep_symbolize_keys
        attributes_only ? yaml_content[factory_key] : @klass.new(**yaml_content[factory_key])
      end
    end
  end
end
