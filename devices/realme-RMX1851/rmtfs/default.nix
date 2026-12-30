{ rmtfs }:

rmtfs.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ./oppo-oem-partion.patch ];
})
