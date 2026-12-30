{
  lib,
  stdenvNoCC,
  runtimeShell,
  python3,
}:

stdenvNoCC.mkDerivation {
  pname = "oem-partion-composer";
  version = "1";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./compose_oem_partion.py
      ./test_compose_oem_partion.py
    ];
  };

  doCheck = true;
  nativeCheckInputs = [ python3 ];
  checkPhase = ''
    runHook preCheck
    python3 -m unittest -v test_compose_oem_partion
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 compose_oem_partion.py $out/lib/compose_oem_partion.py
    mkdir -p $out/bin
    cat > $out/bin/compose-oem-partion <<EOF
    #!${runtimeShell}
    exec ${python3.interpreter} -I $out/lib/compose_oem_partion.py "\$@"
    EOF
    chmod +x $out/bin/compose-oem-partion
    runHook postInstall
  '';

  meta.description = "Builds the OPPO oem_partion file the RMX1851 modem reads through rmtfs";
}
