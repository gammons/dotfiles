{
  description = "NixOS configurations ported from ~/dotfiles";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dotfiles = {
      url = "git+file:///home/grant-work/dotfiles";
      flake = false;
    };
  };

  outputs =
    { nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      vmModules = [
        ./hosts/vm
        ./modules/base.nix
        ./modules/services.nix
        ./modules/packages.nix
        ./modules/desktop.nix
        ./modules/home.nix
      ];
    in
    {
      nixosConfigurations.vm = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs; };
        modules = vmModules;
      };

      checks.${system}.vm = nixpkgs.lib.nixos.runTest {
        name = "vm";
        hostPkgs = nixpkgs.legacyPackages.${system};
        node.specialArgs = { inherit inputs; };
        nodes.machine = {
          imports = vmModules;
          virtualisation.memorySize = 4096;
        };
        testScript = builtins.readFile ./tests/vm.py;
      };
    };
}
