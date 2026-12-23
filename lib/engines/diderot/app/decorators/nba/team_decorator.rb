# frozen_string_literal: true

# module Diderot
module Nba
  class TeamDecorator < SimpleDecorator
    delegate_all

    def full_name(context: :regular)
      @full_name ||= begin
        contextual_market = (object.metadata || {}).dig(*%w(special_context_title market))
        market_name = context == :special && contextual_market ? contextual_market : market

        "#{market_name} #{name}"
      end
    end
  end
end
