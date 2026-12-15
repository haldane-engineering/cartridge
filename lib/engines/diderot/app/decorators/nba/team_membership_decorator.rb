# frozen_string_literal: true

module Nba
  class TeamMembershipDecorator < SimpleDecorator
    delegate_all

    def photo_url(**opts)
      provider = opts[:from]
      object.photo_url || provider.provision_player_photo.call(reference)
    end
  end
end
