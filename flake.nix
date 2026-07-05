{
  description = "A feature-rich, multi-protocol messaging broker";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      forEachSystem = lib.genAttrs lib.systems.flakeExposed;
      # P (https://p-org.github.io/P/): a formal modeling and analysis language
      # for asynchronous, event-driven (actor) systems, used to model-check the
      # tiered storage design. It is a .NET global tool; buildDotnetGlobalTool
      # bundles a full .NET SDK, so the wrapped `p` is self-contained (it shells
      # out to `dotnet build` to compile the generated C#).
      mkP = pkgs: pkgs.buildDotnetGlobalTool {
        pname = "p";
        nugetName = "P";
        version = "3.1.0";
        nugetHash = "sha256-sqIS47GvG/L9ybgImdopAdZiXRouR41HjjACiHKkvcE=";
        meta = {
          description = "Formal modeling and analysis language for asynchronous event-driven (actor) systems";
          homepage = "https://p-org.github.io/P/";
          changelog = "https://github.com/p-org/P/releases/tag/v3.1.0";
          license = lib.licenses.mit;
          mainProgram = "p";
          platforms = lib.platforms.unix;
        };
      };
    in
    {
      packages = forEachSystem (system: {
        p = mkP (import nixpkgs { inherit system; });
      });

      devShell = forEachSystem (system:
        let
          pkgs = import nixpkgs { inherit system; };
          perf-test-jar = pkgs.fetchurl {
            url = "https://github.com/rabbitmq/rabbitmq-perf-test/releases/download/v2.24.0/perf-test-2.24.0.jar";
            sha256 = "sha256-xwiylewujFlDUTWoEsZ6YZR17U6/hHExQvJccnCZUgA=";
          };
          perf-test = pkgs.writeShellScriptBin "perf-test" ''
            ${pkgs.openjdk}/bin/java -jar ${perf-test-jar} "$@"
          '';
          stream-perf-test-jar = pkgs.fetchurl {
            url = "https://github.com/rabbitmq/rabbitmq-stream-perf-test/releases/download/v1.6.0/stream-perf-test-1.6.0.jar";
            sha256 = "sha256-mxcrB5RBuIA9jPTnESx6RuVKL6IFM2i47t4Y3ZETq2Y=";
          };
          stream-perf-test = pkgs.writeShellScriptBin "stream-perf-test" ''
            ${pkgs.openjdk}/bin/java -jar ${stream-perf-test-jar} "$@"
          '';
          erlangPkgs = pkgs.beam.packages.erlang_27;
          /*
          # Build Erlang/OTP 28 before it becomes available in nixpkgs.
          erlang_28 = pkgs.beam.beamLib.callErlang ./28.nix {
            parallelBuild = true;
            wxSupport = false;
            systemdSupport = false;
          };
          # Use that for all other packages.
          erlangPkgs = pkgs.beam.packagesWith erlang_28;
          */
          # rebar's package runs its whole test suite, running for minutes :/
          rebar3 = erlangPkgs.rebar3.overrideAttrs (final: prev: { doCheck = false; });
        in
        pkgs.mkShell {
          packages = [
            erlangPkgs.erlang
            erlangPkgs.elixir
            rebar3
            erlangPkgs.erlfmt
            # P model checker for the tiered storage formal specs
            (mkP pkgs)
            # Building OTP:
            pkgs.ncurses
            pkgs.libxml2
            pkgs.libxslt
            pkgs.pkg-config
            pkgs.openssl
            # Building running and documenting rabbit
            pkgs.gnumake
            pkgs.mandoc
            pkgs.python3
            perf-test
            stream-perf-test
            pkgs.p7zip
            # Kubernetes testing
            # pkgs.ytt
            # pkgs.kubectl
            # ... on AWS
            pkgs.awscli2
          ];
          shellHook = ''
            # This is used by perf-test. I can't tell what sets it in the first place :/
            unset SIZE
          '';
          MAKEFLAGS = "--jobs=16 --no-print-directory";
          # ./configure --with-ssl=$OTP_WITH_SSL_PATH --with-ssl-incl=$OTP_WITH_SSL_INCL_PATH
          OTP_WITH_SSL_PATH = lib.getOutput "out" pkgs.openssl;
          OTP_WITH_SSL_INCL_PATH = lib.getDev pkgs.openssl;
        });
    };
}
