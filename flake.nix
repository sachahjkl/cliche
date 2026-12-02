{
  description = "cliche: screenshots and screen recorder";

  # The binary cache that the CI fills: nix run and nix develop download what it already built.
  nixConfig = {
    extra-substituters = ["https://cache.froment.software"];
    extra-trusted-public-keys = ["homelab-cache-1:ZaUHSv8slKsAKc9kd0AGI8p1HUjUumfho7ShgUVlnUg="];
  };

  inputs = {
    # The toolkit, at the submodule's commit: a flake fetched from GitHub is a tarball without submodules
    # (gui_toolkit docs/toolbox.md, "The flake's toolkit").
    gui_toolkit = {
      url = "github:sachahjkl/gui_toolkit/5414a6dbf836cf42ea39a485f7d6142fcbcf96cf";
      flake = false;
    };
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2605";
    git-hooks = {
      url = "https://flakehub.com/f/cachix/git-hooks.nix/0.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = {
    nixpkgs,
    git-hooks,
    gui_toolkit,
    ...
  }: let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};
    inherit (pkgs) lib;

    odin = pkgs.stdenv.mkDerivation {
      pname = "odin";
      version = "dev-2026-11a";
      src = pkgs.fetchurl {
        url = "https://github.com/odin-lang/Odin/releases/download/dev-2026-11a/odin-linux-amd64-dev-2026-11a.tar.gz";
        sha256 = "65c9f6e97d6f8a30930e151f270ce5aeaa98fe8b2ba49fe067394e2af04f7618";
      };
      nativeBuildInputs = [pkgs.makeWrapper];
      dontBuild = true;
      dontStrip = true;
      dontPatchELF = true;
      installPhase = ''
        mkdir -p $out/lib/odin $out/bin
        cp -r . $out/lib/odin
        makeWrapper $out/lib/odin/odin $out/bin/odin --set-default ODIN_ROOT $out/lib/odin/ --prefix PATH : ${lib.makeBinPath [pkgs.clang pkgs.lld]}
      '';
    };

    runtime = with pkgs; [
      vulkan-loader
      mesa
      libxkbcommon
      wayland
      libx11
      libxcb
      libxcb-cursor
      fontconfig
      freetype
      dbus
      # (opened at run time: recordings, the text read in a region, uploads)
      libva
      openh264
      tesseract
      curl
    ];

    # APP_VERSION of src/main.odin
    version = let
      line = lib.findFirst (lib.hasPrefix "APP_VERSION ::") "" (lib.splitString "\n" (builtins.readFile ./src/main.odin));
    in
      builtins.head (builtins.match ''APP_VERSION :: "([^"]+)".*'' line);

    # The toolkit's Rust native library (text, webp), built once per gui_toolkit revision and cached in
    # https://cache.froment.software so edits to cliche's Odin sources skip Cargo completely.
    gt-native = pkgs.stdenv.mkDerivation {
      pname = "cliche-gt-native";
      version = gui_toolkit.shortRev or "dev";
      src = gui_toolkit;
      cargoDeps = pkgs.rustPlatform.importCargoLock {lockFile = "${gui_toolkit}/native/gt/Cargo.lock";};

      nativeBuildInputs = [odin pkgs.cargo pkgs.rustc pkgs.clang pkgs.lld];
      NIX_ENFORCE_PURITY = 0;

      configurePhase = ''
        runHook preConfigure
        export HOME="$TMPDIR"
        mkdir -p "$HOME/.cargo"
        cat > "$HOME/.cargo/config.toml" <<EOF
        [source.crates-io]
        replace-with = "vendored-sources"
        [source.vendored-sources]
        directory = "$cargoDeps"
        EOF
        export CARGO_NET_OFFLINE=true
        runHook postConfigure
      '';

      buildPhase = ''
        runHook preBuild
        mkdir -p build
        odin build tools/tk -out:build/tk
        ./build/tk build_native -features:text,webp
        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall
        mkdir -p $out
        install -Dm644 build/native/libgt_native.a $out/libgt_native.a
        install -Dm644 build/native/STAMP $out/STAMP
        runHook postInstall
      '';
    };

    # cliche, built from this tree as the release is: clichetool build release.
    cliche = pkgs.stdenv.mkDerivation {
      pname = "cliche";
      inherit version;
      src = lib.fileset.toSource {
        root = ./.;
        fileset =
          lib.fileset.difference (lib.fileset.unions [
            ./src
            ./tools/clichetool
            ./assets
            ./i18n
            ./docs/configuration.md
            ./odin.version
            ./LICENSE
            ./README.md
            ./CHANGELOG.md
          ])
          ./src/md;
      };
      # (the toolkit from its input, and its prebuilt native library + STAMP so clichetool skips Cargo)
      postUnpack = ''
        mkdir -p $sourceRoot/ext
        cp -r ${gui_toolkit} $sourceRoot/ext/gui_toolkit
        chmod -R u+w $sourceRoot/ext/gui_toolkit
        mkdir -p $sourceRoot/ext/gui_toolkit/build/native
        cp ${gt-native}/libgt_native.a ${gt-native}/STAMP $sourceRoot/ext/gui_toolkit/build/native/
      '';

      nativeBuildInputs = [odin pkgs.clang pkgs.lld pkgs.autoPatchelfHook pkgs.copyDesktopItems pkgs.makeWrapper];
      buildInputs = [pkgs.fontconfig pkgs.freetype pkgs.stdenv.cc.cc.lib];
      # what it opens with dlopen goes in its RUNPATH; the Vulkan driver is the system's (/run/opengl-driver)
      runtimeDependencies = runtime;
      # Odin links a foreign library as -l:<absolute path> with -L/, which the purity check of the linker wrapper drops
      NIX_ENFORCE_PURITY = 0;

      buildPhase = ''
        runHook preBuild
        mkdir -p build
        odin run tools/clichetool -collection:gt=ext/gui_toolkit/src -out:build/clichetool -- build release
        runHook postBuild
      '';

      desktopItems = [
        (pkgs.makeDesktopItem {
          name = "cliche";
          desktopName = "cliche";
          genericName = "Screenshot Tool";
          comment = "Screenshots and screen recorder";
          exec = "cliche";
          icon = "cliche";
          categories = ["Utility" "Graphics"];
          keywords = ["screenshot" "screen" "capture" "record" "gif"];
          startupWMClass = "cliche";
          # (KWin gives its window management protocol, where the windows are, only to a program that names it)
          extraConfig."X-KDE-Wayland-Interfaces" = "org_kde_plasma_window_management";
        })
      ];

      installPhase = ''
        runHook preInstall
        install -Dm755 build/cliche $out/bin/cliche
        # (the languages of the text read in a region; a TESSDATA_PREFIX of the user's wins)
        wrapProgram $out/bin/cliche --set-default TESSDATA_PREFIX ${pkgs.tesseract}/share/tessdata
        install -Dm644 -t $out/share/doc/cliche LICENSE README.md CHANGELOG.md
        install -Dm644 ext/gui_toolkit/src/lucide/LICENSE.txt $out/share/doc/cliche/LUCIDE-LICENSE.txt
        for size in 16 32 64 128 256; do
          install -Dm644 assets/logo_$size.png $out/share/icons/hicolor/''${size}x''${size}/apps/cliche.png
        done
        runHook postInstall
      '';

      meta = {
        description = "Screenshots and screen recorder";
        homepage = "https://github.com/sachahjkl/cliche";
        license = lib.licenses.mit;
        platforms = [system];
        mainProgram = "cliche";
      };
    };

    preCommitCheck = git-hooks.lib.${system}.run {
      package = pkgs.prek;
      src = ./.;
      hooks = {
        alejandra.enable = true;
        deadnix.enable = true;
        statix.enable = true;
      };
    };
  in {
    packages.${system} = {
      inherit cliche gt-native odin;
      default = cliche;
    };
    apps.${system}.default = {
      type = "app";
      program = "${cliche}/bin/cliche";
    };
    checks.${system} = {
      pre-commit = preCommitCheck;
      inherit cliche;
    };
    formatter.${system} = pkgs.alejandra;

    devShells.${system}.default = pkgs.mkShell {
      packages = [odin] ++ (with pkgs; [cargo rustc]) ++ preCommitCheck.enabledPackages;
      buildInputs = [pkgs.fontconfig];
      shellHook =
        preCommitCheck.shellHook
        + ''
          export LD_LIBRARY_PATH=${lib.makeLibraryPath runtime}
          export XDG_DATA_DIRS="${pkgs.mesa}/share''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
          export TESSDATA_PREFIX=${pkgs.tesseract}/share/tessdata
        '';
    };
  };
}
