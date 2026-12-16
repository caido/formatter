{
  config,
  lib,
  pkgs,
  ...
}:
let
  useSqruff = config.sqlDialect == "sqlite";
  json = pkgs.formats.json { };
  toml = pkgs.formats.toml { };
  rustfmt = pkgs.rust-bin.nightly."2026-04-06".minimal.override {
    extensions = [ "rustfmt" ];
  };
  readTOML = path: fromTOML (builtins.readFile path);
  rustSettings = toml.generate "caido-rustfmt.toml" (readTOML ./configs/rustfmt.toml);
in
{
  options.sqlDialect = lib.mkOption {
    type = lib.types.enum [
      "postgres"
      "sqlite"
    ];
    default = "postgres";
    description = "SQL dialect used to select the shared formatter and configuration.";
  };

  config = {
    projectRootFile = null;
    settings.on-unmatched = "debug";
    settings.excludes = [
      ".git/*"
      "node_modules/*"
      "*/node_modules/*"
      "dist/*"
      "*/dist/*"
      "target/*"
      "*/target/*"
      "coverage/*"
      "*/coverage/*"
      ".venv/*"
      "*/.venv/*"
      ".terraform/*"
      "*/.terraform/*"
      "**/__generated__/**"
      "*.min.js"
      "*.min.css"
      "result"
      "result-*"
    ];

    programs = {
      oxfmt.enable = true;
      ruff-format = {
        enable = true;
        includes = [
          "*.py"
          "*.pyi"
          "*.ipynb"
        ];
      };
      terraform.enable = true;
      shfmt = {
        enable = true;
        indent_size = 2;
        simplify = false;
        includes = [
          "*.sh"
          "*.bash"
          "*.bats"
          "*.envrc"
        ];
      };
      stylua = {
        enable = true;
        includes = [
          "*.lua"
          "*.luau"
        ];
        settings = readTOML ./configs/stylua.toml;
      };
      nixfmt.enable = true;
      taplo = {
        enable = true;
        settings = readTOML ./configs/taplo.toml;
      };
      sqlfluff.enable = lib.mkDefault (!useSqruff);
      sqruff.enable = lib.mkDefault useSqruff;
    };

    settings.formatter = lib.mkMerge [
      {
        oxfmt.options = [
          "--write"
          "--config"
          (toString (
            json.generate "caido-oxfmt.json" (builtins.fromJSON (builtins.readFile ./configs/oxfmt.json))
          ))
          "--disable-nested-config"
          "--ignore-path"
          (toString (pkgs.writeText "caido-oxfmt-ignore" ""))
        ];
        ruff-format.options = [
          "--config"
          (toString (toml.generate "caido-ruff.toml" (readTOML ./configs/ruff.toml)))
        ];
        rustfmt = {
          command = "${rustfmt}/bin/rustfmt";
          includes = [ "*.rs" ];
          options = [
            "--config-path"
            (toString rustSettings)
          ];
        };
      }
      (lib.mkIf config.programs.sqlfluff.enable {
        sqlfluff.options = [
          # treefmt-nix passes `--processes 0`. treefmt <= 2.6.0 starts
          # formatters with stdin closed, which makes sqlfluff's spawned
          # workers crash and respawn forever on macOS. The last
          # `--processes` wins. Remove once nixpkgs ships a treefmt with
          # https://github.com/numtide/treefmt/issues/734 fixed.
          "--processes"
          "1"
          "--ignore-local-config"
          "--disregard-sqlfluffignores"
          "--config"
          "${./configs/sqlfluff.ini}"
        ];
      })
      (lib.mkIf (useSqruff && config.programs.sqruff.enable) {
        sqruff.options = [
          "--config"
          "${./configs/sqruff.ini}"
        ];
      })
    ];
  };
}
