{
  description = "Michael Vorburger.ch Blog (v3)";

  inputs = {
    lychee.url = "github:vorburger/nixfiles?dir=flakes/lychee";
  };

  outputs =
    { lychee, ... }:
    let
      system = "x86_64-linux";
      pkgs = lychee.inputs.nixpkgs.legacyPackages.${system};
    in
    {
      packages.${system} = {
        inherit (lychee.packages.${system})
          lychee
          lychee-offline
          lychee-site
          ;
      };

      devShells.${system}.default = pkgs.mkShellNoCC {
        inputsFrom = [ lychee.devShells.${system}.default ];
        packages = [ pkgs.hugo ];
      };
    };
}
