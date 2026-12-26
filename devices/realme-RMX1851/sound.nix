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
}
