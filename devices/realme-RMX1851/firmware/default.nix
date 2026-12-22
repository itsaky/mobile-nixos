{
  lib,
  fetchFromGitLab,
  runCommand,
  linux-firmware,
}:

let
  src-vendor = fetchFromGitLab {
    owner = "itsaky";
    repo = "firmware-realme-rmx1851";
    rev = "043d241ecbafafce6099bde536aef851f071e95f";
    hash = "sha256-quV8Z6ul6f7nJX9KfAVRKBLKqWT7lkMDHkRiAoJj1nk=";
  };

  linux =
    runCommand "realme-rmx1851-firmware-linux"
      {
        src = linux-firmware;
        meta.license = linux-firmware.meta.license;
      }
      ''
        # The full linux-firmware is hundreds of MBs; take only the files this device loads
        for firmware in \
          "qcom/a630_sqe.fw" \
          "qcom/a630_gmu.bin" \
          "qca/crbtfw21.tlv" \
          "qca/crnv21.bin" \
        ;
        do
            fwdir="$out/lib/firmware"
            mkdir -p "$(dirname "$fwdir/$firmware")"
            cp -vrf "$src/lib/firmware/$firmware" "$fwdir/$firmware"
        done
      '';

  vendor =
    runCommand "realme-rmx1851-firmware-vendor"
      {
        src = src-vendor;
        meta.license = lib.licenses.unfree;
        passthru.initramfs = initramfs;
        passthru.linux = linux;
      }
      ''
        firm_qcom="$out/lib/firmware/qcom"
        firm_rmx1851="$firm_qcom/sdm710/rmx1851"
        mkdir -p "$firm_rmx1851"

        install_split() {
          install -Dm644 "$src/$1.mdt" "$firm_rmx1851/$1.mbn"
          for seg in "$src/$1".b[0-9][0-9]; do
            install -Dm644 "$seg" "$firm_rmx1851/$(basename "$seg")"
          done
        }

        for image in a615_zap adsp cdsp ipa_fws modem venus; do
          install_split "$image"
        done

        for f in mba.mbn qdsp6m.qdb wlanmdsp.mbn \
                 adspr.jsn adspua.jsn modemr.jsn modemuw.jsn; do
          install -Dm644 "$src/$f" "$firm_rmx1851/$f"
        done

        firm_wcn3990="$out/lib/firmware/ath10k/WCN3990/hw1.0"
        install -Dm644 "$src/board-2.bin" "$firm_wcn3990/board-2.bin"
        install -Dm644 "$src/firmware-5.bin" "$firm_wcn3990/firmware-5.bin"

        # Renamed to the name the himax driver requests.
        install -Dm644 "$src/tp/18621/FW_OPPO_TP_NOFLASH_DSJM.img" \
          "$firm_rmx1851/FW_HX83112A_NF_DSJM.img"
        install -Dm644 "$src/tp/18621/FW_OPPO_TP_NOFLASH_DSJM_FAE.img" \
          "$firm_rmx1851/FW_HX83112A_NF_DSJM_FAE.img"

        share_rmx1851="share/qcom/sdm710/Realme/rmx1851"
        mkdir -p "$out/$(dirname "$share_rmx1851")"
        cp -r "$src/usr/$share_rmx1851" "$out/$share_rmx1851"
      '';

  # firmware that may be requested by drivers before stage 2
  initramfs =
    runCommand "realme-rmx1851-firmware-initramfs"
      {
        meta.license = lib.licenses.unfree;
      }
      ''
        src_linux="${linux}/lib/firmware"
        src_vendor="${vendor}/lib/firmware"
        dst_fw="$out/lib/firmware"
        mkdir -p "$dst_fw/qcom/sdm710/rmx1851"

        cp "$src_linux/qcom/a630_sqe.fw" "$src_linux/qcom/a630_gmu.bin" "$dst_fw/qcom/"
        for image in a615_zap adsp cdsp ipa_fws venus; do
          cp "$src_vendor/qcom/sdm710/rmx1851/$image".* "$dst_fw/qcom/sdm710/rmx1851/"
        done
        cp "$src_vendor/qcom/sdm710/rmx1851/mba.mbn" \
           "$src_vendor/qcom/sdm710/rmx1851/FW_HX83112A_NF_DSJM.img" \
           "$src_vendor/qcom/sdm710/rmx1851/FW_HX83112A_NF_DSJM_FAE.img" \
           "$dst_fw/qcom/sdm710/rmx1851/"
      '';
in
vendor
