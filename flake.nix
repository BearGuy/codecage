{
  description = "Experimental nsjail + Nix Python sandbox";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-24.05";

  outputs = { self, nixpkgs }:
    let
      lib = nixpkgs.lib;
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: lib.genAttrs supportedSystems f;
      mkPython = pkgs:
        pkgs.python312.withPackages (ps: with ps; [
          attrs
          numpy
          requests
        ]);
    in
    {
      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          pythonEnv = mkPython pkgs;
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.nsjail
              pythonEnv
              pkgs.which
            ];

            env = {
              PYTHON_SANDBOX_BIN = "${pythonEnv}/bin/python3";
              PYTHON_SANDBOX_SITE = "${pythonEnv}/${pythonEnv.sitePackages}";
            };
          };
        });

      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          pythonEnv = mkPython pkgs;
        in
        {
          pythonEnv = pythonEnv;
          nsjail = pkgs.nsjail;
        });
    };
}
