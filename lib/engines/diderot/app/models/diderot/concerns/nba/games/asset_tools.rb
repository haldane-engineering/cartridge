# frozen_string_literal: true

module Diderot
  module Concerns
    module Nba
      module Games
        module AssetTools
          extend ActiveSupport::Concern

          def participants
            @participants ||= [away_team, home_team]
          end

          # @param [String] salt required for multiple iteration, idea here is that
          # videos should be saved in different folders -> I guess a more sensible option
          # will be the hash_commit as the folder name
          def assets_directory(salt = nil)
            game_digest = Rails.root.join(Digest::SHA256.hexdigest(external_id)).to_s
            salt ? game_digest + "_#{salt}" : game_digest
          end

          def full_identifier
            @full_identifier ||= begin
              name_parts = [home_team, away_team].map(&:full_name).join(' vs ')
              name_salt = ' Full game highlights '
              date_parts = scheduled_at.strftime('%B %d, %Y')
              [name_parts, name_salt, date_parts].join(' ').gsub(' ', '-')
            end
          end

          # @param [String] context - search context for the video (local returns the local
          # path, :aws returns the s3 path)
          def output_video_path(context: :local, salt: nil)
            case context
            when :local
              assets_directory(salt) + "/dest/#{full_identifier}.mp4"
            else
              raise NotImplementedEerror
            end
          end
        end
      end
    end
  end
end
