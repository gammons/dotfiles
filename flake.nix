{
  description = "NixOS configurations ported from ~/dotfiles";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-hardware = {
      url = "github:NixOS/nixos-hardware";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      disko,
      ...
    }@inputs:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      sharedModules = [
        ./modules/base.nix
        ./modules/services.nix
        ./modules/packages.nix
        ./modules/desktop.nix
        ./modules/home.nix
      ];
      vmModules = [ ./hosts/vm ] ++ sharedModules;
      zenbookModules = [
        ./hosts/zenbook
        disko.nixosModules.disko
      ]
      ++ sharedModules;
    in
    {
      nixosConfigurations.vm = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = vmModules;
      };

      nixosConfigurations.zenbook = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = zenbookModules;
      };

      checks.${system} = {
        vm = nixpkgs.lib.nixos.runTest {
          name = "vm";
          hostPkgs = pkgs;
          node.specialArgs = { inherit inputs; };
          nodes.machine = {
            imports = vmModules;
            virtualisation.memorySize = 4096;
          };
          testScript = builtins.readFile ./tests/vm.py;
        };
        greeter-vt2 = nixpkgs.lib.nixos.runTest {
          name = "greeter-vt2";
          hostPkgs = pkgs;
          node.specialArgs = { inherit inputs; };
          nodes.machine = {
            imports = vmModules ++ [ ./hosts/zenbook/greeter-vt2.nix ];
            virtualisation.memorySize = 4096;
            environment.systemPackages = [ pkgs.jq ];
          };
          testScript = builtins.readFile ./tests/greeter-vt2.py;
        };
        dotfiles-paths = import ./tests/dotfiles-paths.nix { inherit pkgs; };
        lid-scripts = import ./tests/lid-scripts.nix { inherit pkgs; };
        user-switch = import ./tests/user-switch.nix { inherit pkgs; };
        zenbook-disk = import ./tests/zenbook-disk.nix { inherit pkgs disko; };
        zenbook-config = import ./tests/zenbook-config.nix {
          inherit pkgs;
          inherit (self.nixosConfigurations.zenbook) config;
        };
      };

      # Nix-built QEMU can't load the host's GL drivers on a non-NixOS host
      # (it looks in /run/opengl-driver), so point it at nixpkgs' mesa.
      packages.${system}.vm = pkgs.writeShellScriptBin "run-vm" ''
        export LIBGL_DRIVERS_PATH=${pkgs.mesa}/lib/dri
        export GBM_BACKENDS_PATH=${pkgs.mesa}/lib/gbm
        export __EGL_VENDOR_LIBRARY_FILENAMES=${pkgs.mesa}/share/glvnd/egl_vendor.d/50_mesa.json
        exec ${self.nixosConfigurations.vm.config.system.build.vm}/bin/run-nixos-vm-vm "$@"
      '';

      apps.${system}.vm = {
        type = "app";
        program = "${self.packages.${system}.vm}/bin/run-vm";
      };
    };
}
