# frozen_string_literal: true

# module Diderot
module Nba
  class TeamDecorator < SimpleDecorator
    delegate_all

    def full_name(context: :regular)
      @full_name ||= begin
        market_name = context == :special ? object.metadata&.dig(*%w(special_context_title market)) || market : market
        "#{market_name} #{name}"
      end
    end
  end
end
