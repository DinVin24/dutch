{ lib, stdenvNoCC, stdenv, autoPatchelfHook, makeWrapper, callPackage, fontconfig, writeText
, dutchGodot ? callPackage ./godot.nix { }
}:
let
  fontsConf = writeText "dutch-headless-fonts.conf" ''
    <?xml version="1.0"?>
    <fontconfig><cachedir prefix="xdg">fontconfig</cachedir></fontconfig>
  '';
in
stdenvNoCC.mkDerivation {
  pname = "dutch-server";
  version = "0.1.0";

  # Keep the 3D assets, client UI, node_modules, credentials and Git history out
  # of the store. RPC scripts still live at their original res:// paths.
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.unions [
      ../server/project.godot
      ../server/dedicated_server.gd
      ../server/dedicated_server.tscn
      ../network_manager.gd
      ../game_manager.gd
      ../settings_manager.gd
      ../card_data.gd
      ../deck_manager.gd
      ../ability_manager.gd
      ../assets/music/main_menu.mp3
      ../assets/music/game_music.wav
      ../assets/sfx/card_flip.mp3
      ../assets/sfx/beer_drink.mp3
      ../assets/sfx/chicken.mp3
      ../webrtc/webrtc.gdextension
      ../webrtc/lib/libwebrtc_native.linux.template_debug.x86_64.so
      ../webrtc/LICENSE.webrtc-native
      ../webrtc/LICENSE.libdatachannel
      ../webrtc/LICENSE.libjuice
      ../webrtc/LICENSE.libsrtp
      ../webrtc/LICENSE.mbedtls
      ../webrtc/LICENSE.plog
      ../webrtc/LICENSE.usrsctp
    ];
  };

  nativeBuildInputs = [ autoPatchelfHook makeWrapper ];
  buildInputs = [ stdenv.cc.cc.lib (lib.getLib fontconfig) ];
  dontBuild = true;
  dontStrip = true;
  # Patch before importing, so Godot can load the bundled native extension.
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/dutch-server" "$out/bin"
    cp -R . "$out/share/dutch-server/"
    mv "$out/share/dutch-server/server/project.godot" "$out/share/dutch-server/project.godot"
    chmod -R u+w "$out/share/dutch-server"
    autoPatchelf "$out/share/dutch-server/webrtc/lib"

    export XDG_DATA_HOME="$TMPDIR/godot-data"
    export XDG_CONFIG_HOME="$TMPDIR/godot-config"
    export XDG_CACHE_HOME="$TMPDIR/godot-cache"
    # Godot dlopens fontconfig, even in the headless editor used for imports.
    export LD_LIBRARY_PATH="${lib.makeLibraryPath [ fontconfig ]}"
    export FONTCONFIG_FILE="${fontsConf}"
    # On a fresh checkout Godot discovers autoloads before importing their audio
    # preloads. Import once, then require a clean second pass.
    ${lib.getExe dutchGodot} --headless --audio-driver Dummy \
      --path "$out/share/dutch-server" --editor --import > first-import.log 2>&1
    ${lib.getExe dutchGodot} --headless --audio-driver Dummy \
      --path "$out/share/dutch-server" --editor --import > import.log 2>&1
    cat import.log
    if grep -Eq '^(SCRIPT ERROR:|ERROR:)' import.log; then
      echo "Godot server import failed" >&2
      exit 1
    fi

    makeWrapper ${lib.getExe dutchGodot} "$out/bin/dutch-server" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath [ fontconfig ]}" \
      --set FONTCONFIG_FILE "${fontsConf}" \
      --add-flags "--headless --audio-driver Dummy --path $out/share/dutch-server res://server/dedicated_server.tscn"
    runHook postInstall
  '';

  passthru.godot = dutchGodot;
  meta = {
    description = "Authoritative Dutch WebRTC game server";
    platforms = [ "x86_64-linux" ];
    mainProgram = "dutch-server";
  };
}
