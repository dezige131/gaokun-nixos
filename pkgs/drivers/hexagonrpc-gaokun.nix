{
  hexagonrpc,
  runCommand,
  sources,
}:

let
  crStripPatch = runCommand "0001-hexagonfs-strip-cr.patch" { } ''
    tar -xzf ${sources.packages} --strip-components=3 \
      --wildcards '*/patches/hexagonrpc/0001-hexagonfs-strip-cr.patch'
    cp 0001-hexagonfs-strip-cr.patch $out
  '';
in
hexagonrpc.overrideAttrs (old: {
  pname = "hexagonrpc-gaokun";
  version = "0.5.0";
  src = sources.hexagonrpc;
  patches = (old.patches or [ ]) ++ [ crStripPatch ];
})
