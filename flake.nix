{
  description = "Nakano's nix-darwin configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    secure-enclave-key = {
      url = "github:x-ryoppippi/secure-enclave-key";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    time-machine-excluder = {
      url = "github:nakanoasaservice/time-machine-excluder";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    fish-ghq = {
      url = "github:decors/fish-ghq";
      flake = false;
    };

    nix-env-fish = {
      url = "github:lilyball/nix-env.fish";
      flake = false;
    };

    fish-cdf = {
      url = "github:nakanoasaservice/fish-cdf";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nix-darwin,
      nixpkgs,
      home-manager,
      secure-enclave-key,
      time-machine-excluder,
      fish-ghq,
      nix-env-fish,
      fish-cdf,
    }:
    let
      gitName = "Nakano as a Service";
      gitEmail = "nakanoasaservice@gmail.com";

      system = "aarch64-darwin";

      pkgs = import nixpkgs {
        inherit system;
      };

      configuration =
        username:
        { pkgs, ... }:
        {
          # List packages installed in system profile. To search by name, run:
          # $ nix-env -qaP | grep wget
          environment.systemPackages = with pkgs; [
            vim
          ];

          # Necessary for using flakes on this system.
          nix.settings.experimental-features = "nix-command flakes";

          # Enable alternative shell support in nix-darwin.
          programs.fish.enable = true;

          # Set Git commit hash for darwin-version.
          system.configurationRevision = self.rev or self.dirtyRev or null;

          # Used for backwards compatibility, please read the changelog before changing.
          # $ darwin-rebuild changelog
          system.stateVersion = 6;

          # The platform the configuration will be used on.
          nixpkgs.hostPlatform = system;

          users.knownUsers = [ username ];

          users.users.${username} = {
            uid = 501;
            shell = pkgs.fish;
            home = "/Users/${username}";
          };

          environment.shells = [ pkgs.fish ];

          system.primaryUser = username;

          fonts.packages = with pkgs; [
            udev-gothic
          ];

          system.defaults.finder = {
            AppleShowAllExtensions = true;
            ShowPathbar = true;
          };

          system.defaults.dock = {
            autohide = true;
            orientation = "bottom";
            showAppExposeGestureEnabled = true;
          };

          system.defaults.trackpad = {
            Clicking = true;
            TrackpadThreeFingerDrag = true;
            TrackpadFourFingerVertSwipeGesture = 2;
            # 3本指ドラッグと競合するため、3本指の縦スワイプは無効化
            TrackpadThreeFingerVertSwipeGesture = 0;
          };

          system.defaults.NSGlobalDomain = {
            KeyRepeat = 2;
            InitialKeyRepeat = 15;
          };

          # ⌘Space を Tinycast に譲るため、Spotlight のショートカット（ID 64）を無効化する。
          # CustomUserPreferences だと AppleSymbolicHotKeys 全体が上書きされるので、
          # -dict-add で 64 番だけを書き換える。Tinycast 側の割り当てはアプリ内で行う。
          system.activationScripts.postActivation.text = ''
            sudo -u ${username} defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys \
              -dict-add 64 '<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>65535</integer><integer>49</integer><integer>1048576</integer></array><key>type</key><string>standard</string></dict></dict>'
            sudo -u ${username} /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
          '';

          homebrew = {
            enable = true;

            taps = [
              {
                name = "stablyai/orca";
                trusted = true;
              }
            ];

            casks = [
              "chatgpt"
              "claude"
              "coteditor"
              "grok-build-app"
              "google-chrome"
              "discord"
              "drawio"
              "firefox"
              "figma"
              "fork"
              "ghostty"
              "google-japanese-ime"
              "karabiner-elements"
              "notion-calendar"
              "notion"
              "orbstack"
              "stablyai/orca/orca"
              "proton-pass"
              "rex-app"
              "tinycast"
              "slack"
              "tailscale-app"
              "thebrowsercompany-dia" # なぜかダウンロードできない
              "vlc"
              "zoom"
            ];
          };
        };
      mkDarwin =
        { username }:
        nix-darwin.lib.darwinSystem {
          inherit system pkgs;
          modules = [
            (configuration username)
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;

              home-manager.backupFileExtension = "bak";

              home-manager.users.${username} = {
                imports = [
                  secure-enclave-key.homeManagerModules.default
                  time-machine-excluder.homeManagerModules.default
                ];

                # fish defaults this to true, but man.package is null on Darwin.
                programs.man.generateCaches = false;

                # node_modules や target などを Time Machine のバックアップから外す。
                # まず Mac mini (influlab) だけで使う。
                services.time-machine-excluder = {
                  enable = username == "influlab";
                  settings.roots = [
                    "~/codes"
                    "~/ghq"
                  ];
                };

                programs.secure-enclave-key = {
                  enable = true;
                  identities.github = {
                    keyFile = "~/.ssh/id_enclave_key";
                  };
                  signingIdentity = "github";
                };

                programs.fish = {
                  enable = true;
                  shellInit = ''
                    string match -q "$TERM_PROGRAM" cursor
                      and . (/opt/homebrew/bin/cursor --locate-shell-integration-path fish)

                    /etc/profiles/per-user/${username}/bin/mise activate fish | source
                  '';

                  shellAliases = {
                    vim = "fresh";
                    f = "open .";
                  };

                  plugins = [
                    {
                      name = "fish-bd";
                      src = pkgs.fishPlugins.fish-bd.src;
                    }
                    {
                      name = "tide";
                      src = pkgs.fishPlugins.tide.src;
                    }
                    {
                      name = "fish-ghq";
                      src = fish-ghq;
                    }
                    {
                      name = "nix-env.fish";
                      src = nix-env-fish;
                    }
                    {
                      name = "fish-cdf";
                      src = fish-cdf;
                    }
                  ];
                };

                programs.fresh-editor = {
                  enable = true;
                  defaultEditor = true;
                };

                programs.gh = {
                  enable = true;
                  gitCredentialHelper.enable = true;
                };

                programs.git = {
                  enable = true;

                  ignores = [
                    "**/.claude/settings.local.json"
                  ];

                  signing = {
                    format = "ssh";
                    signByDefault = true;
                  };

                  settings = {
                    user = {
                      name = gitName;
                      email = gitEmail;
                    };

                    core.ignorecase = false;

                    diff.tool = "difftastic";

                    difftool = {
                      prompt = false;
                      difftastic.cmd = "${pkgs.difftastic}/bin/difft \"$LOCAL\" \"$REMOTE\"";
                    };

                    pager.difftool = true;
                  };
                };

                programs.ssh = {
                  enable = true;
                  enableDefaultConfig = false;
                  includes = [ "~/.orbstack/ssh/config" ];
                };

                home = {
                  stateVersion = "26.05";
                  username = username;
                  homeDirectory = "/Users/${username}";

                  sessionPath = [ "$HOME/.moon/bin" ];

                  packages = with pkgs; [
                    ast-grep
                    bat
                    bombardier
                    difftastic
                    cmake
                    eza
                    fd
                    fzf
                    ghq
                    gnupg
                    google-cloud-sdk
                    ijq
                    jq
                    mise
                    nixd
                    nixfmt
                    nushell
                    qrencode
                    ripgrep
                    tldr
                    zellij
                  ];
                };
              };
            }
          ];
        };
    in
    {
      # Build darwin flake using:
      # $ darwin-rebuild build --flake .#<hostname>
      darwinConfigurations = {
        # MacBook Pro
        nakano-mbp = mkDarwin { username = "nakano"; };
        # Mac mini
        influlab = mkDarwin { username = "influlab"; };
      };
    };
}
