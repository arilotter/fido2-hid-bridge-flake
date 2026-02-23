# fido2-hid-bridge-flake

This repo packages [fido2-hid-bridge](https://github.com/BryanJacobs/fido2-hid-bridge) for use on Nix and NixOS. It includes a fido2-hid-bridge binary and a corresponding NixOS service.

## NixOS Module

Add this repo as a flake input, and enable the `fido2-hid-bridge` service.
Now you can use your smart card for 2fa in your browser!

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    fido2-hid-bridge.url = "github:arilotter/fido2-hid-bridge-flake";
  };

  outputs = { fido2-hid-bridge, ... }: {
    nixosConfigurations = {
      "hostname_here" = nixpkgs.lib.nixosSystem {
        modules = [
          inputs.fido2-hid-bridge.nixosModule
          {
            services = {
                pcscd.enable = true;
                fido2-hid-bridge.enable = true;
            };
          }
        ];
      };
    };
  };
}
```

If you're using an ACR122U, you might also need to blacklist the NFC kernel odules, and add the ACSCCID plugin for pcscd.

```nix
    # disable modules that conflict w/ smart card reader.
    boot.blacklistedKernelModules = [ "nfc" "pn533" "pn533_usb" ];
    services.pcscd = {
        enable = true;
        plugins = [ pkgs.acsccid ];
    };
```
