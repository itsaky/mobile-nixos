{ lib, pkgs, ... }:
let
  firmware = pkgs.callPackage ./firmware {};
in
{
  nixpkgs.overlays = [(final: prev: {
    systemd = prev.systemd.overrideAttrs (old: {
      mesonFlags = (old.mesonFlags or []) ++ [
        (lib.mesonOption "bpf-framework" "disabled")
      ];
    });
  })];

  boot.kernelParams = [
    "console=tty0"
    "earlycon=simplefb,0x9c000000,1080x2340x32"
    "ignore_loglevel"
    "consoleblank=0"
    "clk_ignore_unused"
    "pd_ignore_unused"
    "rfkill.default_state=0"
    "pstore.compress=none"
    "reboot=warm"

    # dispcc parks the MDP clock on XO at probe, killing the splash scanout.
    "initcall_blacklist=disp_cc_sdm845_driver_init"
    "module_blacklist=msm"
  ];

  mobile = {
    device = {
      name = "realme-RMX1851";

      identity = {
        name = "Realme 3 Pro";
        manufacturer = "Realme";
      };

      supportLevel = "unsupported";

      inherit firmware;
    };

    hardware = {
      soc = "qualcomm-sdm660";
      ram = 1024 * 4;
      screen = {
        width = 1080;
        height = 2340;
      };
    };

    system = {
      type = "android";
      android = {
        device_name = "RMX1851";

        bootimg.flash = {
          offset_base = "0x00000000";
          offset_kernel = "0x00008000";
          offset_ramdisk = "0x01000000";
          offset_second = "0x00000000";
          offset_tags = "0x00000100";
          pagesize = "4096";
        };

        appendDTB = [
          "dtbs/qcom/sdm710-realme-rmx1851.dtb"
        ];

        system_partition_destination = "userdata";
      };
    };

    boot = {
      stage-1 = {
        kernel = {
          package = pkgs.callPackage ./kernel {};
          modular = true;
          modules = [];
        };

        gui.enable = false;
        firmware = [ firmware.initramfs ];

        # Passwordless root over USB RNDIS (172.16.42.1); debug builds only.
        networking.enable = true;
        ssh.enable = true;

        # With gui disabled there is no error applet, so init would exit and
        # panic; a shell blocks init instead, keeping SSH and /.error.json.
        shell.shellOnFail = true;
        compression = lib.mkDefault "xz";
      };
    };

    usb = {
      mode = "gadgetfs";
      idVendor = "18D1";
      idProduct = "D001";
      gadgetfs.functions = {
        rndis = "rndis.usb0";
        adb = "ffs.adb";
      };
    };

    kernel.structuredConfig = [
      (helpers: with helpers; {
        # FB_SIMPLE was removed in 5.15, replaced by DRM_SIMPLEDRM
        FB_SIMPLE = no;
        # PREEMPT_VOLUNTARY is not a selectable kconfig option in 7.x
        PREEMPT_VOLUNTARY = option yes;
      })
    ];
  };
}
