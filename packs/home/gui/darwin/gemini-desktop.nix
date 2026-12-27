{ lib, pkgs, ... }:
# Google Gemini desktop app for macOS (Apple Silicon / aarch64-darwin only).
#
# Unlike Antigravity.app (ad-hoc signed, unbound Info.plist), Gemini.app is
# Google Developer ID-signed with Hardened Runtime, Keychain, and App Group
# entitlements — editing its Info.plist directly invalidates the signature.
#
# Keep the unmodified signed bundle at $out/libexec/Gemini.app (hidden from
# Spotlight) and place a thin LSUIElement launcher bundle at
# $out/Applications/Gemini.app (copied to ~/Applications/Home Manager Apps by
# copyApps) that starts the real bundle via `open --env ...` with ClashX Meta's
# HTTP proxy (127.0.0.1:1102) for gRPC/env-aware transports.
#
# Native macOS networking (URLSession/CFNetwork) and Gemini's embedded C++
# `argo` auth library (curl_api.cc) ignore HTTP_PROXY/HTTPS_PROXY env vars and
# rely on the macOS System Proxy (ClashX Meta "Set as System Proxy") instead.
# Furthermore, `argo` disables its macOS proxy resolver by default in PROD
# builds unless `EnableProxyResolver: true` is set in sys_preferences.json.
let
  version = "1.159.4.1815";
  proxy = "http://127.0.0.1:1102";
  noProxy = "localhost,127.0.0.1,::1,10.0.0.0/8,100.0.0.0/8,172.22.0.0/16,.yjpark.org,.yjpark.zerotier,.yjpark.headscale,.incus";

  geminiDesktop = pkgs.stdenvNoCC.mkDerivation {
    pname = "gemini-desktop";
    inherit version;

    src = pkgs.fetchurl {
      url = "https://dl.google.com/release2/j33ro/release/Gemini.dmg";
      hash = "sha256-QhQ6L+L/TRA3E8UCWw0Ysu1IFu0F0kaenXHS2oh5Ps0=";
    };

    nativeBuildInputs = [ pkgs._7zz ];
    dontUnpack = true;
    dontFixup = true;

    installPhase = ''
      mkdir -p "$out/libexec" "$out/Applications/Gemini.app/Contents/MacOS" "$out/Applications/Gemini.app/Contents/Resources" "$out/bin"

      work=$(mktemp -d)
      7zz x -y "$src" -o"$work" >/dev/null
      realSrc=$(find "$work" -maxdepth 2 -name "Gemini.app" | head -n 1)
      if [ -z "$realSrc" ]; then
        echo "Gemini.app not found in DMG" >&2
        exit 1
      fi
      cp -a "$realSrc" "$out/libexec/Gemini.app"

      if [ -f "$out/libexec/Gemini.app/Contents/Resources/AppIcon.icns" ]; then
        cp -a "$out/libexec/Gemini.app/Contents/Resources/AppIcon.icns" \
          "$out/Applications/Gemini.app/Contents/Resources/AppIcon.icns"
      fi

      cat > "$out/Applications/Gemini.app/Contents/Info.plist" <<'PLIST'
      <?xml version="1.0" encoding="UTF-8"?>
      <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
      <plist version="1.0">
      <dict>
        <key>CFBundleDevelopmentRegion</key>
        <string>en</string>
        <key>CFBundleDisplayName</key>
        <string>Gemini</string>
        <key>CFBundleExecutable</key>
        <string>gemini-launcher</string>
        <key>CFBundleIconFile</key>
        <string>AppIcon</string>
        <key>CFBundleIdentifier</key>
        <string>org.yjpark.gemini-launcher</string>
        <key>CFBundleInfoDictionaryVersion</key>
        <string>6.0</string>
        <key>CFBundleName</key>
        <string>Gemini</string>
        <key>CFBundlePackageType</key>
        <string>APPL</string>
        <key>CFBundleShortVersionString</key>
        <string>${version}</string>
        <key>LSUIElement</key>
        <true/>
      </dict>
      </plist>
      PLIST

      cat > "$out/Applications/Gemini.app/Contents/MacOS/gemini-launcher" <<EOF
      #!/bin/sh
      exec /usr/bin/open \\
        --env "HTTP_PROXY=${proxy}" \\
        --env "HTTPS_PROXY=${proxy}" \\
        --env "ALL_PROXY=${proxy}" \\
        --env "http_proxy=${proxy}" \\
        --env "https_proxy=${proxy}" \\
        --env "all_proxy=${proxy}" \\
        --env "grpc_proxy=${proxy}" \\
        --env "NO_PROXY=${noProxy}" \\
        --env "no_proxy=${noProxy}" \\
        "$out/libexec/Gemini.app"
      EOF
      chmod +x "$out/Applications/Gemini.app/Contents/MacOS/gemini-launcher"

      ln -s "$out/Applications/Gemini.app/Contents/MacOS/gemini-launcher" "$out/bin/gemini-desktop"
    '';

    meta = {
      description = "Google Gemini native desktop app for macOS (with ClashX Meta proxy wrapper)";
      homepage = "https://gemini.google/mac";
      platforms = [ "aarch64-darwin" ];
    };
  };
in
lib.mkIf (pkgs.stdenv.hostPlatform.system == "aarch64-darwin") {
  home.packages = [ geminiDesktop ];

  home.file."Library/Application Support/com.google.GeminiMacOS/sys_preferences.json".text =
    builtins.toJSON
      {
        EnableProxyResolver = true;
      } + "\n";
}
