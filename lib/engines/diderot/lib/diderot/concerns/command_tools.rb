# frozen_string_literal: true

require 'open3'

module Diderot
  module Concerns
    module CommandTools
      module Python
        include ::Diderot::Concerns::CmdToolable

        def py_exec(cmd)
          # for example "yt-dlp -P #{tmpdir} #{download_url}" -> yt-dlp
          cmd_bin = cmd.split(' ').first
          unless command_exists?(cmd_bin)
            unless command_exists?('uv')
              %x(curl -LsSf https://astral.sh/uv/install.sh | sh')
            end
            system("uv tool install #{cmd_bin}")
          end
          Open3.capture3(cmd)
        end

        def pybin_exec(cmd, args = nil, stdin: nil)
          cmd_path = Rails.root.join("lib/engines/diderot/bin/py/#{cmd}.py").to_s
          Open3.capture3('python3', cmd_path, *Array(args), stdin_data: stdin.to_s)
        end
      end

      module Brew
        include ::Diderot::Concerns::CmdToolable

        def exec(cmd, bin = nil, **opts)
          bin ||= cmd.is_a?(Array) ? cmd.first : cmd.split(' ').first
          unless command_exists?(bin)
            unless command_exists?('brew')
              # install brew
              %x(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)
              # append brew to path
              %x(
              if [[ "$SHELL" == */zsh ]]; then
                PROFILE_FILE="$HOME/.zprofile"
              elif [[ "$SHELL" == */bash ]]; then
                PROFILE_FILE="$HOME/.bash_profile"
              else
                PROFILE_FILE="$HOME/.profile"
              fi

              if [[ "$(uname -s)" == "Darwin" ]]; then
                BREW_PATH="/opt/homebrew"
              else
                BREW_PATH="/home/linuxbrew/.linuxbrew"
              fi
              echo "eval \"\$($BREW_PATH/bin/brew shellenv)\"" >> "$PROFILE_FILE"
              eval "$($BREW_PATH/bin/brew shellenv)"
              )
            end
            system("HOMEBREW_NO_AUTO_UPDATE=1 #{opts[:install_with] || "brew install #{bin}"}")
          end
          opts[:spawn] ? Open3.popen3(cmd) : Open3.capture3(*cmd, **opts.slice(*%i(stdin_data binmode)))
        end

        def exec_pipeline(*cmds) = Open3.pipeline(*cmds)
      end
    end
  end
end
