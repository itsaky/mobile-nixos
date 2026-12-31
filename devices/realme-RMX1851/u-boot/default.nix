{
  lib,
  buildUBoot,
  buildPackages,
  callPackage,
  unixtools,
  deviceTreeBlob,
}:

let
  inherit (callPackage ./source.nix { }) version src;

  config = [
    "CONFIG_CMD_SYSBOOT=y"
    # sysboot truncates kernel arguments at this size.
    "CONFIG_SYS_CBSIZE=2048"
    ''CONFIG_ENV_DEFAULT_ENV_TEXT_FILE="board/qualcomm/rmx1851.env"''
  ];
in
(buildUBoot {
  inherit version src;
  pname = "uboot-rmx1851";
  defconfig = "qcom_defconfig qcom-phone.config";
  extraConfig = lib.concatLines config;
  extraPatches = [ ./rpmhpd-bounds-check.patch ];
  filesToInstall = [ "u-boot.img" ];

  # Replaces the nixpkgs dtc 1.8 workaround, which fails on this revision
  # because U-Boot already carries the fix.
  postPatch = ''
    patchShebangs tools scripts
  '';

  preConfigure = ''
    cp ${./rmx1851.env} board/qualcomm/rmx1851.env
  '';

  # The stock bootloader expects a gzipped kernel followed by its device tree.
  postBuild = ''
    ${lib.concatMapStringsSep "\n" (line: ''
      grep -qxF ${lib.escapeShellArg line} .config || {
        echo "missing from the final .config:" ${lib.escapeShellArg line} >&2
        exit 1
      }
    '') config}

    gzip -n -c u-boot-nodtb.bin > payload
    cat ${deviceTreeBlob} >> payload
    : > empty-ramdisk
    ${buildPackages.mkbootimg}/bin/mkbootimg \
      --kernel payload \
      --ramdisk empty-ramdisk \
      --base 0x00000000 \
      --kernel_offset 0x00008000 \
      --ramdisk_offset 0x00000000 \
      --second_offset 0x00000000 \
      --tags_offset 0x00000100 \
      --pagesize 4096 \
      -o u-boot.img
    ${buildPackages.python3.interpreter} -I ${./check_bootimg.py} \
      u-boot.img u-boot-nodtb.bin ${deviceTreeBlob}
  '';

  extraMeta.platforms = [ "aarch64-linux" ];
}).overrideAttrs
  (previous: {
    # The build embeds the default environment with xxd.
    nativeBuildInputs = previous.nativeBuildInputs ++ [ unixtools.xxd ];
  })
