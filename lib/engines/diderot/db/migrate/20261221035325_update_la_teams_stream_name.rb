# frozen_string_literal: true

class UpdateLaTeamsStreamName < ActiveRecord::Migration[6.1]
  def change
    reversible do
      ::Diderot::Nba::Team.where(market: 'LA')
        .update(metadata: { special_context_title: { market: 'Los Angeles' } })
    end
  end
end
