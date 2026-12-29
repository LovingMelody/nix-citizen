let
  MIN_KERNEL_VERSION_NTSYNC = "6.14";
  # BROKEN_LUG_WINE_PATCHES_COMMIT = "98d6a9b6ce102726030bec3ee9ff63e3fad59ad5";
in
  {
    lib,
    inputs,
    pkgs,
    pkgsCross,
    callPackage,
    moltenvk,
    overrideCC,
    wrapCCMulti,
    gcc_latest,
    stdenv,
    linuxHeaders,
    linuxPackages_latest,
    fetchurl,
    autoconf,
    util-linux,
    hexdump,
    perl,
    python3,
    gitMinimal,
    llvmBuild ? true,
    llvmPackages_latest,
    openxr-loader,
    bash,
    fetchgit,
    astralSources ? pkgs.callPackage ./sources.nix {inherit fetchgit fetchurl;},
    # Support Flags
    gettextSupport ? true,
    fontconfigSupport ? true,
    alsaSupport ? true,
    openglSupport ? true,
    vulkanSupport ? true,
    tlsSupport ? true,
    cupsSupport ? true,
    dbusSupport ? true,
    cairoSupport ? true,
    cursesSupport ? true,
    saneSupport ? true,
    pulseaudioSupport ? true,
    udevSupport ? true,
    xineramaSupport ? true,
    sdlSupport ? true,
    mingwSupport ? true,
    krb5Support ? false,
    x11Support ? true,
    usbSupport ? true,
    gtkSupport ? true,
    gstreamerSupport ? false,
    openclSupport ? true,
    odbcSupport ? true,
    netapiSupport ? true,
    vaSupport ? true,
    pcapSupport ? true,
    v4lSupport ? true,
    gphoto2Support ? true,
    embedInstallers ? true,
    waylandSupport ? true,
    ffmpegSupport ? true,
  }: let
    sources = (import "${inputs.nixpkgs}/pkgs/applications/emulators/wine/sources.nix" {inherit pkgs;}).unstable;
    nixpkgs-wine = builtins.path {
      path = inputs.nixpkgs;
      name = "source";
      filter = path: type: let
        wineDir = "${inputs.nixpkgs}/pkgs/applications/emulators/wine/";
      in
        (type == "directory" && (lib.hasPrefix path wineDir))
        || (type != "directory" && (lib.hasPrefix wineDir path));
    };
    wineBase = "${nixpkgs-wine}/pkgs/applications/emulators/wine/base.nix";
    updatedHeaders =
      if (lib.versionAtLeast linuxHeaders.version MIN_KERNEL_VERSION_NTSYNC)
      then linuxHeaders
      else
        throw ''
          Package: `wine-astral`
          Repo: https://LovingMelody/nix-citizen
          You are attempting to use NTSYNC but the requirements have not been met
          NTSYNC requires a kernel version of ${MIN_KERNEL_VERSION_NTSYNC} or newer
            Detected latest version: ${linuxPackages_latest.kernel.version}
          To fix this error try the followwing
            - Update your pinned nixpkgs
        '';

    base = {
      inherit moltenvk;
      buildScript = null;
      configureFlags = ["--disable-tests" "--enable-archs=x86_64,i386"];

      geckos = with sources; [gecko32 gecko64];
      mingwGccs = [
        (pkgsCross.mingw-msvcrt-i686 or pkgsCross.mingw32).buildPackages.gcc_latest
        (pkgsCross.mingw-msvcrt-x86_64 or pkgsCross.mingwW64).buildPackages.gcc_latest
      ];
      monos = [astralSources.mono];
      pkgArches = [pkgs];
      platforms = ["x86_64-linux"];
      stdenv =
        if llvmBuild
        then llvmPackages_latest.stdenv
        else overrideCC stdenv (wrapCCMulti gcc_latest);
      # wineRelease = "unstable";
      mainProgram = "wine";
    };
  in
    ((callPackage wineBase
      (lib.recursiveUpdate base ({
          pname = "wine-astral-full";
          version = (builtins.fromJSON (builtins.readFile ./wine.json)).version + "-${builtins.substring 0 7 astralSources.wine.rev}";
          src = null; # astralSources.wine;
          patches = [];
        }
        # Required by base.nix since nixpkgs#598316, older versions don't accept it.
        # Only used with llvmSupport, which is off by default on x86_64.
        // lib.optionalAttrs (lib.functionArgs (import wineBase) ? llvm-mingw) {
          llvm-mingw = callPackage "${nixpkgs-wine}/pkgs/applications/emulators/wine/llvm-mingw.nix" {};
        }))).override {
      inherit
        gettextSupport
        fontconfigSupport
        alsaSupport
        openglSupport
        vulkanSupport
        tlsSupport
        cupsSupport
        dbusSupport
        cairoSupport
        cursesSupport
        saneSupport
        pulseaudioSupport
        udevSupport
        xineramaSupport
        sdlSupport
        mingwSupport
        krb5Support
        x11Support
        usbSupport
        gtkSupport
        gstreamerSupport
        openclSupport
        odbcSupport
        netapiSupport
        vaSupport
        pcapSupport
        v4lSupport
        gphoto2Support
        embedInstallers
        waylandSupport
        ffmpegSupport
        ;
    }).overrideAttrs
    (old: rec {
      inherit (astralSources) wineopenxr vk_version;
      srcs = with astralSources; [
        wine
        wine-staging
        wineopenxr
        wine-tkg-git
        lug-patches
        ./../../patches
      ];
      stagingPatches = [
        # "loader-KeyboardLayouts"
        "ntdll-NtDevicePath"
        "wine.inf-Dummy_CA_Certificate"
        "winecfg-Libraries"
        "winecfg-Staging"
        # "winedevice-Default_Drivers"
      ];
      lugBlacklist = [
        # "10.2+_eac_fix.patch"
        "winewayland-no-enter-move-if-relative.patch"
        "hidewineexports.patch"
        "reg_show_wine.patch"
        "reg_hide_wine.patch"
        "printkey_x11-staging.patch"
        "printkey_wld.patch"
        "real_path.patch"
        "9196_process_idle_event_client_side.patch"
        "revert-egl-default.patch"
        "winefacewarehacks-minimal.patch"
        "default-to-wayland.patch"
        "0001-wineopenxr_add.patch"
        # "0002-wineopenxr_enable.patch"
        "append_cmd.patch"
        "append_cmd_override.patch"
        "wineland_pointer_warping.patch"
        "current-thread-for-writing-minidump.patch"
        "d3dkmt-sync-getfd.patch"
        # "winewayland-fullscreen-idle-inhibit.patch"
        # "0002-wineopenxr_enable.patch"
        # "cache-committed-size.patch"
      ];
      tkgPatches = [
        "misc/CSMT-toggle/CSMT-toggle.patch"
        "proton/proton-win10-default/proton-win10-default.patch"
        # "proton-tkg-specific/proton_battleye/proton_battleye.patch"
        # "proton-tkg-specific/proton_eac/Revert-ntdll-Get-rid-of-the-wine_nt_to_unix_file_nam.patch"
        # "proton-tkg-specific/proton_eac/proton-eac_bridge.patch"
        # "proton-tkg-specific/proton_eac/wow64_loader_hack.patch"
        "misc/enable_dynamic_wow64_def/enable_dynamic_wow64_def.patch"
        "hotfixes/GetMappedFileName/Return_nt_filename_and_resolve_DOS_drive_path.mypatch"
        "hotfixes/08cccb5/a608ef1.mypatch"
        "hotfixes/NosTale/nostale_mouse_fix.mypatch"
        "hotfixes/autoconf-opencl-hotfix/opencl-fixup.mypatch"
      ];
      patches = [];

      sourceRoot = "wine";
      unpackPhase = ''
        runHook preUnpack
        mkdir -p wine
        mkdir -p patches
        chmod a+w wine
        chmod a+w patches
        for src in $srcs; do
          case "$src" in
              *-wine-staging-* )
                  cp -r "$src" wine-staging
                  ;;
              *-wine-tkg-git-* )
                  cp -r "$src" wine-tkg-git
                  ;;
              *-Proton-* )
                  mkdir -p wine/dlls
                  chmod a+w wine/dlls
                  cp -r "$src/wineopenxr" wine/dlls/wineopenxr
                  ;;
              *-wine-* )
                  cp -r "$src"/* wine/
                  ;;
              *-patches-* )
                  cp -r "$src" lug-patches
                  ;;
              *-patches )
                  cp -r "$src" patches
          esac
        done
        mkdir -p tmp
        runHook postUnpack
      '';

      prePatch = ''
        # Copy over wineopenxr to the source root
        ${lib.optionalString ((old.prePatch or null) != null) (old.prePatch or "")}
        patchShebangs tools
        patchShebangs dlls
        patchShebangs ../wine-staging/staging
        patchShebangs ../wine-staging/patches
        chmod -R a+w .
      '';
      # Patch Order:
      # Staging -> TKG -> lug -> custom patches

      patchPhase = ''

        runHook prePatch
        ./../wine-staging/staging/patchinstall.py DESTDIR=. ${builtins.concatStringsSep " " stagingPatches}
        ${builtins.concatStringsSep "\n" (builtins.map (p: "patch -p1 -i ../wine-tkg-git/wine-tkg-git/wine-tkg-patches/${p} || { echo 'FAILED: ${p}' >&2; exit 1; } ") tkgPatches)}
        for patch in ../lug-patches/wine/*; do
                # Extract the filename without the path
                filename=$(basename "$patch")
                # Check if the filename is not in the blacklist
                ${builtins.concatStringsSep "\n" (builtins.map (p: "[[ $patch =~ '${p}' ]] && continue") lugBlacklist)}
                echo "Applying '$patch'"
                patch -p1 -i "$patch" || { echo "FAILED: $patch" >&2; exit 1; }
        done
        for patch in ../patches/*.mypatch; do
          echo "Applying '$patch'"
          patch -p1 < "$patch" || { echo "FAILED: $patch" >&2; exit 1; }
        done
        runHook postPatch
      '';
      postPatch = ''
        XDG_CACHE_HOME="$src/../tmp"
        ${old.postPatch or ""}
        chmod a+w dlls/winevulkan
        ./dlls/winevulkan/make_vulkan --xml ${astralSources.vk_xml} --video-xml ${astralSources.vk_video_xml}
        ./tools/make_requests
        ./tools/make_specfiles
        autoreconf -f
        autoreconf -fiv
      '';

      #  NOTE: Star Citizen requires a minimum of x86-64-v3 due to AVX requirements.
      # We can build wine-astral with support since its intended for Star Citizen.
      env =
        (old.env or {})
        // {
          XDG_CACHE_HOME = "$src/build-cache";
          NIX_CFLAGS_COMPILE =
            builtins.concatStringsSep " "
            [
              "-Wno-error=implicit-function-declaration"
              "-Wno-error=incompatible-pointer-types"
              "-Wno-error=int-conversion"
              "-mavx2"
              "-mfma"
            ];
          NIX_LDFLAGS = "${old.env.NIX_LDFLAGS or ""} -flto=thin";
        };

      nativeBuildInputs =
        (old.nativeBuildInputs or [])
        ++ [
          autoconf
          hexdump
          perl
          python3
          gitMinimal
          bash
        ];
      buildInputs =
        old.buildInputs
        ++ [
          autoconf
          perl
          gitMinimal
          updatedHeaders
          openxr-loader
          bash
        ]
        ++ lib.optional stdenv.hostPlatform.isLinux util-linux;
      passthru = {};
    })
