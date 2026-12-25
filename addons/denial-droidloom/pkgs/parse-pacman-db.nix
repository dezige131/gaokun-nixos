# Pure Nix parser for Arch/Pacman .db directories unpacked by Nix `tarball+https://...`.
# Returns an attrset keyed by `%NAME%` with `{ name, version, filename, sha256 }`.
lib: dbDir:
let
  parseDesc =
    text:
    let
      lines = lib.splitString "\n" text;
      step =
        acc: rawLine:
        let
          line = lib.strings.trim rawLine;
        in
        if lib.hasPrefix "%" line && lib.hasSuffix "%" line then
          acc // { key = lib.removePrefix "%" (lib.removeSuffix "%" line); }
        else if acc.key != null && line != "" && !(acc.fields ? ${acc.key}) then
          acc // { fields = acc.fields // { ${acc.key} = line; }; }
        else
          acc;
      res = builtins.foldl' step {
        key = null;
        fields = { };
      } lines;
    in
    {
      name = res.fields.NAME or (throw "pacman db desc missing %NAME%");
      version = res.fields.VERSION or (throw "pacman db desc missing %VERSION%");
      filename = res.fields.FILENAME or (throw "pacman db desc missing %FILENAME%");
      sha256 = lib.toLower (res.fields.SHA256SUM or (throw "pacman db desc missing %SHA256SUM%"));
    };

  entries = builtins.readDir dbDir;
  pkgDirs = lib.filterAttrs (_: t: t == "directory") entries;
in
builtins.listToAttrs (
  lib.mapAttrsToList (
    dirName: _:
    let
      info = parseDesc (builtins.readFile "${dbDir}/${dirName}/desc");
    in
    {
      name = info.name;
      value = info;
    }
  ) pkgDirs
)
