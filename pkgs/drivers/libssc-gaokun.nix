{
  libssc,
  runCommand,
  sources,
}:

let
  gaokun3Patch = runCommand "0001-gaokun3-continuous-ambient-light-and-retry.patch" { } ''
    tar -xzf ${sources.packages} --strip-components=3 \
      --wildcards '*/patches/libssc/0001-gaokun3-continuous-ambient-light-and-retry.patch'
    cp 0001-gaokun3-continuous-ambient-light-and-retry.patch $out
  '';
in
libssc.overrideAttrs (old: {
  pname = "libssc-gaokun";
  version = "0.4.4";
  src = sources.libssc;
  patches = (old.patches or [ ]) ++ [ gaokun3Patch ];
})
