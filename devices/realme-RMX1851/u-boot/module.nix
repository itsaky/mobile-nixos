{
  config,
  lib,
  pkgs,
  ...
}:

let
  dtbName = "qcom/sdm710-realme-rmx1851.dtb";
  menuGenerations = 10;

  # The NixOS module around this builder is turned off by Mobile NixOS, and
  # only its builder is needed here.
  extlinuxBuilderFor =
    pkgs:
    import "${pkgs.path}/nixos/modules/system/boot/loader/generic-extlinux-compatible/extlinux-conf-builder.nix"
      { inherit lib pkgs; };

  # A zero timeout omits MENU TITLE, which would make U-Boot wait for a typed
  # entry number.
  builderArguments = "-t 0 -n ${dtbName}";

  bootmenuWriterFor = pkgs: pkgs.callPackage ./bootmenu-writer.nix { };
in
{
  hardware.deviceTree = {
    # The android system type turns this off, but extlinux entries need the
    # DTB in the system closure.
    enable = lib.mkForce true;
    # U-Boot would derive an sdm670- file name from the root compatible.
    name = dtbName;
  };

  mobile.outputs.u-boot.u-boot = pkgs.callPackage ./. {
    deviceTreeBlob = "${config.mobile.boot.stage-1.kernel.package}/dtbs/${dtbName}";
  };

  system.build.installBootLoader = pkgs.writeShellScript "install-rmx1851-boot-entries" ''
    set -e
    ${extlinuxBuilderFor pkgs} ${builderArguments} -g ${toString menuGenerations} -d /boot -c "$1"
    ${bootmenuWriterFor pkgs}/bin/write-bootmenu /boot
    # U-Boot does not replay the ext4 journal.
    ${pkgs.coreutils}/bin/sync -f /boot
  '';

  # mkDefault matches the priority of the definition in modules/rootfs.nix;
  # anything stronger would replace it instead of extending it.
  mobile.generatedFilesystems.rootfs = lib.mkDefault {
    populateCommands = lib.mkAfter ''
      ${extlinuxBuilderFor pkgs.buildPackages} ${builderArguments} -g 0 -d ./boot -c ${config.system.build.toplevel}
      ${bootmenuWriterFor pkgs.buildPackages}/bin/write-bootmenu ./boot
    '';
  };
}
