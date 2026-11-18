{ lib
, fetchFromGitLab
, runCommand
}:

let
  src = fetchFromGitLab {
    owner = "itsaky";
    repo = "firmware-realme-rmx1851";
    rev = "043d241ecbafafce6099bde536aef851f071e95f";
    hash = "sha256-quV8Z6ul6f7nJX9KfAVRKBLKqWT7lkMDHkRiAoJj1nk=";
  };
in
runCommand "realme-rmx1851-firmware" {
  inherit src;
  meta.license = lib.licenses.unfree;
} ''
  mkdir -p $out/lib/firmware/qcom

  # Modem
  cp $src/mba.mbn $out/lib/firmware/qcom/
  cp $src/modem.* $out/lib/firmware/qcom/
  cp $src/modemr.jsn $out/lib/firmware/qcom/
  cp $src/modemuw.jsn $out/lib/firmware/qcom/

  # ADSP
  cp $src/adsp.* $out/lib/firmware/qcom/
  cp $src/adspr.jsn $out/lib/firmware/qcom/
  cp $src/adspua.jsn $out/lib/firmware/qcom/

  # CDSP
  cp $src/cdsp.* $out/lib/firmware/qcom/
  cp $src/cdspr.jsn $out/lib/firmware/qcom/

  # Venus (video codec)
  cp $src/venus.* $out/lib/firmware/qcom/

  # IPA (network accelerator)
  cp $src/ipa_fws.* $out/lib/firmware/qcom/

  # GPU zap shader (not in linux-firmware for a615)
  cp $src/a615_zap.* $out/lib/firmware/qcom/

  # WiFi board data
  mkdir -p $out/lib/firmware/ath10k/QCA6174/hw3.0
  cp $src/bdwlan.* $out/lib/firmware/ath10k/QCA6174/hw3.0/
  cp $src/board-2.bin $out/lib/firmware/ath10k/QCA6174/hw3.0/
  cp $src/firmware-5.bin $out/lib/firmware/ath10k/QCA6174/hw3.0/

  # WiFi config
  mkdir -p $out/lib/firmware/wlan/qca_cld
  cp $src/wlan/qca_cld/WCNSS_qcom_cfg.ini $out/lib/firmware/wlan/qca_cld/
  cp $src/wlanmdsp.mbn $out/lib/firmware/qcom/

  # ADSP shared libs
  mkdir -p $out/lib/firmware/qcom/lib/rfsa/adsp
  cp -r $src/lib/rfsa/adsp/* $out/lib/firmware/qcom/lib/rfsa/adsp/
''
