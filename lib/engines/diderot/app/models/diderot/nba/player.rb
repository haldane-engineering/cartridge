# frozen_string_literal: true

module Diderot
  module Nba
    class Player < ApplicationRecord
      self.table_name = 'diderot_nba_players'

      def full_name
        @full_name ||= "#{first_name} #{last_name}"
      end
    end
  end
end

# == Schema Information
#
# Table name: diderot_nba_players
#
#  id          :bigint           not null, primary key
#  first_name  :string
#  last_name   :string
#  photo_url   :string
#  reference   :text
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  external_id :text
#  league_id   :integer
#
