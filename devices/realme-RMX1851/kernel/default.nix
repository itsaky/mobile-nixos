{ mobile-nixos, fetchFromGitLab, python3, ... }:

mobile-nixos.kernel-builder {
  nativeBuildInputs = [ python3 ];
  version = "7.0.5";
  configfile = ./config.aarch64;

  # src = fetchFromGitLab {
  #   owner = "itsaky";
  #   repo = "sdm670-mainline";
  #   rev = "8f23737d59fdfa4a0977f40dd66ac756af8cb658";
  #   hash = "sha256-QCYH1meyKf+VIwbMyNM5SQoQ7DBEHJugCmmzIwN/HWU=";
  # };

  src = builtins.fetchGit {
    url = "/var/mnt/data/dev/personal/code/sdm710-mainline";
    ref = "HEAD";
  };

  isModular = true;
  isCompressed = "gz";
}
