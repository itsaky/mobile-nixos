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
}
