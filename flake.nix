{
  description = "cliche: screenshots and screen recorder";

  # The binary cache that the CI fills: nix run and nix develop download what it already built.
  nixConfig = {
    extra-substituters = ["https://cache.froment.software"];
    extra-trusted-public-keys = ["homelab-cache-1:ZaUHSv8slKsAKc9kd0AGI8p1HUjUumfho7ShgUVlnUg="];
  };

  inputs = {
    nixpkgs.url = "https://flakehub.com/f/NixOS/nixpkgs/0.2605";
    git-hooks = {
      url = "https://flakehub.com/f/cachix/git-hooks.nix/0.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # The toolkit, at the submodule's commit: a flake fetched from GitHub is a tarball without submodules
    # (gui_toolkit docs/toolbox.md, "The flake's toolkit"). Real flake input so cliche reuses its cached
    # trame-native library and pinned Formula straight from cache.froment.software without running Cargo here.
    gui_toolkit = {
      url = "github:sachahjkl/trame/7e015d13ec38b4b402ef8a7a60d50c25f6a52d08";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.git-hooks.follows = "git-hooks";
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

    inherit (gui_toolkit.packages.${system}) formula;
    trameNative = gui_toolkit.packages.${system}.native;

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

    # APP_VERSION of src/main.fm
    version = let
      line = lib.findFirst (lib.hasPrefix "APP_VERSION ::") "" (lib.splitString "\n" (builtins.readFile ./src/main.fm));
    in
      builtins.head (builtins.match ''APP_VERSION +:: "([^"]+)".*'' line);

    # cliche, built from this tree as the release is: clichetool build release.
    cliche = pkgs.stdenv.mkDerivation {
      pname = "cliche";
      inherit version;
      src = lib.fileset.toSource {
        root = ./.;
        fileset =
          lib.fileset.difference (lib.fileset.unions [
            ./flake.nix
            ./src
            ./tools/clichetool
            ./assets
            ./i18n
            ./docs/configuration.md
            ./LICENSE
            ./README.md
            ./CHANGELOG.md
            ./THIRD-PARTY-NOTICES
          ])
          ./src/md;
      };
      # (the toolkit from its input; TRAME_NATIVE_PREBUILT points trame build_native at gui_toolkit's cached native lib)
      postUnpack = ''
        mkdir -p $sourceRoot/ext
        cp -r ${gui_toolkit} $sourceRoot/ext/gui_toolkit
        chmod -R u+w $sourceRoot/ext/gui_toolkit
      '';

      nativeBuildInputs = [formula pkgs.clang pkgs.lld pkgs.autoPatchelfHook pkgs.copyDesktopItems pkgs.makeWrapper];
      buildInputs = [pkgs.fontconfig pkgs.freetype pkgs.stdenv.cc.cc.lib];
      # what it opens with dlopen goes in its RUNPATH; the Vulkan driver is the system's (/run/opengl-driver)
      runtimeDependencies = runtime;
      NIX_ENFORCE_PURITY = 0;
      TRAME_NATIVE_PREBUILT = trameNative;

      buildPhase = ''
        runHook preBuild
        mkdir -p build
        formula build --emit-obj \
          --collection trame=ext/gui_toolkit/src \
          --collection vendor=ext/gui_toolkit/vendor \
          tools/clichetool -o build/clichetool.o
        cc -no-pie build/clichetool.o -lm -ldl -lpthread -o build/clichetool
        rm -f build/clichetool.o
        ./build/clichetool build release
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
        install -Dm644 -t $out/share/doc/cliche LICENSE README.md CHANGELOG.md THIRD-PARTY-NOTICES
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
      inherit cliche formula;
      trame-native = trameNative;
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
      packages = [formula] ++ (with pkgs; [clang lld libwebp]) ++ preCommitCheck.enabledPackages;
      buildInputs = [pkgs.fontconfig];
      shellHook =
        preCommitCheck.shellHook
        + ''
          export LD_LIBRARY_PATH=${lib.makeLibraryPath runtime}
          export XDG_DATA_DIRS="${pkgs.mesa}/share''${XDG_DATA_DIRS:+:$XDG_DATA_DIRS}"
          export TRAME_NATIVE_PREBUILT=${trameNative}
          export TRAME_TEST_LAVAPIPE=${pkgs.mesa}/share/vulkan/icd.d/lvp_icd.x86_64.json
          export TESSDATA_PREFIX=${pkgs.tesseract}/share/tessdata
        '';
    };
  };
}
