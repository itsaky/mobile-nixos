{
  mobile-nixos,
  fetchFromGitHub,
  python3,
  ...
}:

mobile-nixos.kernel-builder {
  nativeBuildInputs = [ python3 ];
  version = "7.3.7";
  configfile = ./config.aarch64;

  src = fetchFromGitHub {
    owner = "itsaky";
    repo = "sdm710-mainline";
    rev = "8f23737d59fdfa4a0977f40dd66ac756af8cb658";
    hash = "sha256-QCYH1meyKf+VIwbMyNM5SQoQ7DBEHJugCmmzIwN/HWU=";
  };

  isModular = true;
  isCompressed = "gz";
}
