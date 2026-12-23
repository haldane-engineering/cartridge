# frozen_string_literal: true

module Diderot
  module Routes
    module SourcePopulation
      module Processes
        class TeamMembershipEnrichment < CartridgeCore::Entities::Stops::SpawnedProcess
          def self.spawn!(*args) = new.spawn!(*args)

          def spawn!(team_membership_id, provider, attributes)
            team_membership = provider.team_membership_class.find(team_membership_id)
            team_players = provider.fetch_team_players(team_membership.team)
            membership_attributes = team_players.find(&->(player_json) {
              player_json['id'] == team_membership.player.external_id
            })
            team_membership.update!(membership_attributes.slice(*attributes))
          end
        end
      end
    end
  end
end
