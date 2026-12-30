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
    rev = "a39eefc190e83e27e4b9208d8e5e7e90d8caf780";
    hash = "sha256-eLpfoToZcExCarfgFiO/xXH80kt7MixxaWPlksfB8rM=";
  };

  isModular = true;
  isCompressed = "gz";
}
