{ pkgs, ... }:

let
  ucm = pkgs.runCommand "realme-RMX1851-alsa-ucm" { } ''
    mkdir -p $out/share/alsa
    cp -r ${./ucm2} $out/share/alsa/ucm2
  '';
in
{
  mobile.quirks.audio.alsa-ucm-meld = true;
  environment.systemPackages = [ ucm ];

  # The q6asm frontends offer S24_LE, which PipeWire prefers, but audio
  # sent that way plays back about 48 dB too quiet: the ADSP appears to
  # read the 24 valid bits from the wrong end of each 32-bit word.
  services.pipewire.wireplumber.extraConfig."51-rmx1851-s16" = {
    "monitor.alsa.rules" = [
      {
        matches = [
          { "node.name" = "~alsa_output.platform-sound.*"; }
          { "node.name" = "~alsa_input.platform-sound.*"; }
        ];
        actions.update-props."audio.format" = "S16LE";
      }
    ];
  };

  # The ADSP carries call audio between the modem and the codec by itself
  # and only runs the voice session while the VoiceMMode1 PCM is open. That
  # PCM has no buffer the CPU can read or write, so PipeWire cannot hold it;
  # q6voiced opens it whenever ModemManager reports an active call.
  systemd.services.q6voiced = {
    description = "q6voice call audio session";
    wantedBy = [ "multi-user.target" ];
    after = [ "dbus.service" ];
    requires = [ "dbus.service" ];
    environment.HOME = "/";
    serviceConfig = {
      ExecStart = "${pkgs.q6voiced}/bin/q6voiced hw:Pro,3";
      Restart = "always";
      RestartSec = 1;
      DynamicUser = true;
      SupplementaryGroups = [ "audio" ];
    };
  };
}
