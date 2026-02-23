{
  description = "Virtual USB-HID FIDO2 device that receives FIDO2 CTAP2.1 commands & and forwards them to an attached PC/SC authenticator.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    pyproject-nix = {
      url = "github:pyproject-nix/pyproject.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    uv2nix = {
      url = "github:pyproject-nix/uv2nix";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    pyproject-build-systems = {
      url = "github:pyproject-nix/build-system-pkgs";
      inputs.pyproject-nix.follows = "pyproject-nix";
      inputs.uv2nix.follows = "uv2nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,

      uv2nix,
      pyproject-nix,
      pyproject-build-systems,
    }:

    let
      system = "x86_64-linux";
      #   inherit (nixpkgs) lib;
      #   # see https://github.com/nix-community/poetry2nix/tree/master#api for more functions and examples.
      pkgs = nixpkgs.legacyPackages.${system};
      python = pkgs.python312;
    in
    {
      packages.${system}.default =
        let
          inherit (nixpkgs) lib;
          source = pkgs.runCommand "fido2-hid-bridge-src" { } ''
            mkdir $out/
            cp -r ${
              pkgs.fetchFromGitHub {
                owner = "BryanJacobs";
                repo = "fido2-hid-bridge";
                rev = "510ab1f52923c190c42c098701ec11e0d618ce4f";
                sha256 = "sha256-4AVIVyCuHE9//yaR5mzTb18MuSQhq7B4cYxDfn0Rzwc=";
              }
            }/* $out
            chmod -R +w $out/
            cp ${./pyproject.toml} $out/pyproject.toml
            cp ${./uv.lock} $out/uv.lock
            cd $out
            # better errors
            patch -u -p0 < ${./patch.patch}
          '';
          workspace = uv2nix.lib.workspace.loadWorkspace { workspaceRoot = source; };
          overlay = workspace.mkPyprojectOverlay { sourcePreference = "wheel"; };
          pythonBase = pkgs.callPackage pyproject-nix.build.packages { inherit python; };
          pythonSet = pythonBase.overrideScope (
            lib.composeManyExtensions [
              pyproject-build-systems.overlays.wheel
              overlay
              (final: prev: {
                pyscard = prev.pyscard.overrideAttrs (old: {
                  nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [
                    pkgs.pkg-config
                    pkgs.swig
                    final.setuptools
                  ];
                  buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.pcsclite ];
                });
              })
            ]
          );
        in
        pythonSet.mkVirtualEnv "fido2-hid-bridge-env" workspace.deps.default;

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.uv
          pkgs.pcsclite
          pkgs.pkg-config
        ];
        env = {
          # UV_PYTHON = python.interpreter;
          UV_PYTHON_DOWNLOADS = "never";
          UV_NO_SYNC = "true";
        };
        shellHook = ''
          unset PYTHONPATH
        '';
      };

      nixosModules.default =
        {
          config,
          lib,
          ...
        }:
        let
          cfg = config.services.fido2-hid-bridge;
        in
        {
          options.services.fido2-hid-bridge = {
            enable = lib.mkEnableOption "enable the fido2-hid-bridge service";
          };

          config = lib.mkIf cfg.enable {
            services.pcscd.enable = lib.mkDefault true;
            systemd.services.fido2-hid-bridge = {
              description = "FIDO2 to HID bridge";
              after = [
                "auditd.service"
                "syslog.target"
                "network.target"
                "local-fs.target"
                "pcscd.service"
              ];
              wantedBy = [ "multi-user.target" ];
              serviceConfig = {
                Type = "simple";
                ExecStart = "${self.packages.${system}.default}/bin/fido2-hid-bridge";
              };
            };
          };
        };
    };
}
