{ lib, pkgs, ... }:
let
  firmware = pkgs.callPackage ./firmware { };
  rmtfs = pkgs.callPackage ./rmtfs { };
  oemPartionComposer = pkgs.callPackage ./rmtfs/composer.nix { };

  # Stock rmt_storage reads these from /proc/oplusVersion, which mainline
  # lacks; the values come from SMEM item 135 (project info) on this unit.
  oemBoard = {
    project = "18621";
    operator = "31";
    pcbVersion = "40";
  };
  oemPartion = "/run/rmtfs/oem_partion";
in
{
  imports = [
    ./sim-provisioning.nix
    ./sound.nix
    ./u-boot/module.nix
  ];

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
  ];

  hardware = {
    # cfg80211 loads regulatory.db; without it Wi-Fi falls back to the
    # most restrictive world domain.
    wirelessRegulatoryDatabase = true;

    firmware = [ firmware.linux ];
  };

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
          package = pkgs.callPackage ./kernel { };
          modular = true;
          modules = [ ];
        };

        firmware = [
          firmware.initramfs
          pkgs.wireless-regdb
        ];

        # Passwordless root over USB RNDIS (172.16.42.1); debug builds only.
        networking.enable = true;
        ssh.enable = true;

        # Keeps stage-1 SSH and /.error.json reachable after a failure instead
        # of letting init exit; debug builds only.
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
      (
        helpers: with helpers; {
          # FB_SIMPLE was removed in 5.15, replaced by DRM_SIMPLEDRM
          FB_SIMPLE = no;
          # PREEMPT_VOLUNTARY is not a selectable kconfig option in 7.x
          PREEMPT_VOLUNTARY = option yes;
        }
      )
    ];
  };

  users.groups.fastrpc = { };
  services.udev.extraRules = ''
    SUBSYSTEM=="misc", KERNEL=="fastrpc-adsp-secure", GROUP="fastrpc", MODE="0660", TAG+="systemd"
  '';

  systemd.services = {
    hexagonrpcd-adsp = {
      description = "Hexagonrpcd daemon for ADSP";
      wantedBy = [ "dev-fastrpc\\x2dadsp\\x2dsecure.device" ];
      bindsTo = [ "dev-fastrpc\\x2dadsp\\x2dsecure.device" ];
      after = [ "dev-fastrpc\\x2dadsp\\x2dsecure.device" ];
      serviceConfig = {
        ExecStart = "${pkgs.hexagonrpc}/bin/hexagonrpcd -f /dev/fastrpc-adsp-secure -d adsp -s -R ${firmware}/share/qcom/sdm710/Realme/rmx1851";
        DynamicUser = true;
        Group = "fastrpc";
      };
    };

    tqftpserv = {
      description = "Qualcomm QRTR TFTP services (tqftpserv)";
      wantedBy = [ "multi-user.target" ];

      serviceConfig = {
        ExecStart = "${pkgs.tqftpserv}/bin/tqftpserv";
        Restart = "always";
        RestartSec = "2s";
      };
    };

    rmtfs = {
      description = "Qualcomm Remote Filesystem Daemon (rmtfs)";
      wantedBy = [ "multi-user.target" ];
      before = [ "NetworkManager.service" ];

      serviceConfig = {
        RuntimeDirectory = "rmtfs";
        RuntimeDirectoryMode = "0700";
        # The modem refuses to report an IMEI unless it gets the board NV
        # backup stock rmt_storage would serve as /oppo/oem_partion.
        ExecStartPre = lib.concatStringsSep " " [
          "${oemPartionComposer}/bin/compose-oem-partion"
          "--dyn /dev/disk/by-partlabel/oppodycnvbk"
          "--sta /dev/disk/by-partlabel/oppostanvbk"
          "--project ${oemBoard.project}"
          "--operator ${oemBoard.operator}"
          "--pcb-version ${oemBoard.pcbVersion}"
          "--out ${oemPartion}"
        ];
        ExecStart = "${rmtfs}/bin/rmtfs -r -P -s -M 4 -F /oppo/oem_partion=${oemPartion}";
        Restart = "on-failure";
        RestartSec = "2s";
      };
    };
  };
}
