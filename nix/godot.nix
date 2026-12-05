{ lib, stdenvNoCC, fetchurl, unzip, autoPatchelfHook, stdenv }:

# Match the engine used by the existing Windows/Web/Android builds.
stdenvNoCC.mkDerivation {
  pname = "dutch-godot";
  version = "4.6.1";

  src = fetchurl {
    url = "https://github.com/godotengine/godot/releases/download/4.6.1-stable/Godot_v4.6.1-stable_linux.x86_64.zip";
    # Verified against the release's SHA512-SUMS.txt.
    hash = "sha512-p2/Q/h1Eot1sBltve0NK119Vk8B72j0wF/gwTy0GmsvPDznLXQl28ENLVunqhSAy3by9t+DOHHWkfh2stnlL1w==";
  };

  nativeBuildInputs = [ unzip autoPatchelfHook ];
  buildInputs = [ stdenv.cc.cc.lib ];
  sourceRoot = ".";
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 Godot_v4.6.1-stable_linux.x86_64 "$out/bin/godot"
    runHook postInstall
  '';

  meta = {
    description = "Godot 4.6.1 binary for the Dutch dedicated server";
    homepage = "https://godotengine.org";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
    mainProgram = "godot";
  };
}
