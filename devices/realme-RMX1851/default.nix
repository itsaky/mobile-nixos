{ config, lib, pkgs, ... }:
{
  nixpkgs.overlays = [(final: prev: {
    systemd = prev.systemd.overrideAttrs (old: {
      mesonFlags = (old.mesonFlags or []) ++ [
        (lib.mesonOption "bpf-framework" "disabled")
      ];
    });
  })];

  boot.kernelParams = [
    # "ramoops.mem_address=0xA0000000"
    # "ramoops.mem_size=0x200000"
    # "ramoops.console_size=0x100000"
    "drm_msm.modeset=0"
    "console=ttyMSM0,115200n8"
    "console=tty0"
    "earlycon=msm_geni_serial,0xA90000"
    "clk_ignore_unused"
    "pd_ignore_unused"
    "swiotlb=1"
    "loop.max_part=7"
    "rfkill.default_state=0"
    "loglevel=8"
    "ignore_loglevel"
  ];

  mobile = {
    device = {
      name = "realme-RMX1851";

      identity = {
        name = "Realme 3 Pro";
        manufacturer = "Realme";
      };

      supportLevel = "unsupported";

      firmware = pkgs.callPackage ./firmware {};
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
