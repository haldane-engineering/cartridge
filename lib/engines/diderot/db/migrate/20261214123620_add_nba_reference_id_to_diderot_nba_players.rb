# frozen_string_literal: true

class AddNbaReferenceIdToDiderotNbaPlayers < ActiveRecord::Migration[6.1]
  def change
    %i(diderot_nba_players diderot_nba_team_memberships).each do |table_name|
      add_column table_name, :reference, :text
    end
  end
end
