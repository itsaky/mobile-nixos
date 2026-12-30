{ pkgs, ... }:

let
  # Prints "<slot> <aid>" for the first USIM application on a present card.
  findUsim = pkgs.writeText "find-usim.awk" ''
    /^Slot \[[0-9]+\]:/ { slot = $2; gsub(/[^0-9]/, "", slot); present = 0 }
    /Card state: 'present'/ { present = 1 }
    present && /Application type: +'usim/ { want = 1 }
    want && /Application ID:/ { getline; gsub(/[ \t]/, ""); print slot, $0; exit }
  '';

  activateSim = pkgs.writeShellApplication {
    name = "rmx1851-activate-sim";
    runtimeInputs = with pkgs; [ libqmi gawk gnugrep coreutils ];
    text = ''
      status=""
      for _ in $(seq 60); do
        if status=$(qmicli -d qrtr://0 -p --uim-get-card-status 2>/dev/null) &&
           grep -q "Card state: 'present'" <<<"$status"; then
          break
        fi
        status=""
        sleep 2
      done

      if [ -z "$status" ]; then
        echo "no SIM card reported by the modem"
        exit 0
      fi

      if ! grep -q "Primary GW: *session doesn't exist" <<<"$status"; then
        echo "primary provisioning session already active"
        exit 0
      fi

      read -r slot aid < <(awk -f ${findUsim} <<<"$status")
      if [ -z "''${aid:-}" ]; then
        echo "no USIM application found on a present card"
        exit 0
      fi

      qmicli -d qrtr://0 -p --uim-change-provisioning-session="slot=$slot,activate=yes,session-type=primary-gw-provisioning,aid=$aid"
      echo "activated the USIM in slot $slot"
    '';
  };
in
{
  # On Android the RIL opens the SIM provisioning session after every modem
  # boot. This DSDS modem waits for that, and ModemManager reports the SIM as
  # missing and gives up without it, so the session must exist before
  # ModemManager probes the modem.
  systemd.services.rmx1851-activate-sim = {
    description = "Activate the SIM provisioning session on the modem";
    wantedBy = [ "ModemManager.service" ];
    before = [ "ModemManager.service" ];
    after = [ "rmtfs.service" ];
    wants = [ "rmtfs.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${activateSim}/bin/rmx1851-activate-sim";
      TimeoutStartSec = 180;
    };
  };

  environment.systemPackages = [ pkgs.libqmi ];
}
