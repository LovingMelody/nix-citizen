{
  lib,
  makeDesktopItem,
  writeScript,
  writeScriptBin,
  gamescope,
  winetricks,
  wine,
  wineprefix-preparer,
  umu-launcher,
  proton-ge-bin,
  stdenvNoCC,
  bash,
  rsi-installer,
  pname ? "rsi-launcher",
  wineFlags ? "",
  location ? "$HOME/Games/${pname}",
  tricks ? ["powershell" "corefonts" "tahoma" "vcrun2022" "dotnet48"],
  useUmu ? false,
  protonPath ? "${proton-ge-bin.steamcompattool}/",
  protonVerbs ? ["waitforexitandrun"],
  wineDllOverrides ? ["winemenubuilder.exe=d" "nvapi=n" "nvapi64=n"],
  gameScopeEnable ? false,
  gameScopeArgs ? [],
  preCommands ? "",
  postCommands ? "",
  enableGlCache ? true,
  glCacheSize ? 10737418240, # 10GB
  disableEac ? false,
  extraEnvVars ? {},
  # May help with vulkan but causes issues w/ some WMs
  # Set this by default as there are cursor issues with this false
  enforceWaylandDrv ? true,
  hidewine ? false,
  # Hide tray by default if wayland is enforced for now.
  hidetray ? enforceWaylandDrv,
  launchCommand ? "%command%",
  # experiments ? false,
  ... # Dont error from extra args for compatibility
} @ args: let
  rev = "0";
  extraArgs = builtins.removeAttrs args [
    "lib"
    "makeDesktopItem"
    "writeScript"
    "writeScriptBin"
    "gamescope"
    "winetricks"
    "wine"
    "wineprefix-preparer"
    "umu-launcher"
    "proton-ge-bin"
    "stdenvNoCC"
    "rsi-installer"
    "bash"
    "pname"
    "wineFlags"
    "location"
    "tricks"
    "useUmu"
    "protonPath"
    "protonVerbs"
    "wineDllOverrides"
    "gameScopeEnable"
    "gameScopeArgs"
    "preCommands"
    "postCommands"
    "enableGlCache"
    "glCacheSize"
    "disableEac"
    "extraEnvVars"
    "enforceWaylandDrv"
    "experiments"
  ];
  inherit (lib.strings) concatStringsSep optionalString toShellVars;
  inherit (lib) optional;
  info = builtins.fromJSON (builtins.readFile ./info.json);
  # Latest version can be found: https://install.robertsspaceindustries.com/rel/2/latest.yml

  gameScope = lib.strings.optionalString gameScopeEnable "${builtins.baseNameOf (lib.getExe gamescope)} ${concatStringsSep " " gameScopeArgs} --";
  cmd =
    if launchCommand == "%command%"
    then
      if useUmu
      then ''${gameScope} $gamemode umu-run "$RSI_LAUNCHER" "$@"''
      else ''${gameScope} $gamemode wine ${wineFlags} "$RSI_LAUNCHER" "$@"''
    else
      lib.replaceString "%command%" (
        if useUmu
        then ''umu-run "$RSI_LAUNCHER" "$@"''
        else ''wine ${wineFlags} "$RSI_LAUNCHER" "$@"''
      )
      launchCommand;
in
  stdenvNoCC.mkDerivation (finalAttrs: {
    inherit (info) version;
    inherit pname;
    buildInputs =
      [rsi-installer bash]
      ++ (
        if useUmu
        then [umu-launcher]
        else [wine winetricks wineprefix-preparer]
      )
      ++ optional gameScopeEnable gamescope;
    desktopItem = makeDesktopItem {
      name = finalAttrs.pname;
      exec = "${finalAttrs.pname} %U";
      icon = finalAttrs.pname;
      comment = "Roberts Space Industries Launcher";
      desktopName =
        if finalAttrs.pname == "star-citizen"
        then "Star Citizen"
        else "RSI Launcher";
      categories = ["Game" "X-WiVRn-VR"];
      mimeTypes = ["application/x-${finalAttrs.pname}"];
    };

    src = let
      HideWineExports =
        if hidewine
        then "wine reg add 'HKCU\\Software\\Wine\\AppDefaults\\StarCitizen.exe' /v HideWineExports /d 'Y' /f /reg:64"
        else "wine reg add 'HKCU\\Software\\Wine\\AppDefaults\\StarCitizen.exe' /v HideWineExports /d 'N' /f /reg:64";
      HideTrayIcon =
        if hidetray
        then "wine reg add 'HKLM\\Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\Explorer' /v NoTrayItemsDisplay /t REG_DWORD /d 1 /f"
        else "wine reg add 'HKLM\\Software\\Microsoft\\Windows\\CurrentVersion\\Policies\\Explorer' /v NoTrayItemsDisplay /t REG_DWORD /d 0 /f";
    in
      writeScript "${finalAttrs.pname}"
      ''
        #!${lib.getExe bash}
        set -x
        export PATH="${lib.makeBinPath finalAttrs.buildInputs}:$PATH"
        # Winetricks is a pinned version, this isnt needed...
        export WINETRICKS_LATEST_VERSION_CHECK=disabled
        export WINEARCH="win64"
        # systemd sets these for every unit it starts and children inherit them.
        # With them set (e.g. SC launched as its own unit via app2unit), PU joins
        # can fail with 70003 "Authentication timed out". SC doesn't need them.
        unset MEMORY_PRESSURE_WATCH MEMORY_PRESSURE_WRITE
        mkdir -p "${location}"
        export WINEPREFIX="$(readlink -f "${location}")"

        export MIGRATION_STATE="$WINEPREFIX/.migration-state"
        export _CURRENT_SCRIPT_HASH=$(realpath "$0" | cut -d/ -f4 | cut -d- -f1)
        setup_is_current() { [ -f "$MIGRATION_STATE" ] && [ "$(tail -n 1 "$MIGRATION_STATE")" = "$_CURRENT_SCRIPT_HASH" ]; }

        # This is intended to allow keeping a directory for persistence
        # So you can keep the files you want if you recreate the prefix
        # This is mostly for testing but it is planned to fully support this
        # So recreating the wine prefix will be a later option..
        if [ -d "$WINEPREFIX/prefix" ]; then
           export WINEPREFIX="$WINEPREFIX/prefix"
        fi
        ${
          optionalString
          #this option doesn't work on umu, an umu TOML config file will be needed instead
          (!useUmu)
          ''
            export WINEFSYNC=1
            export WINEESYNC=1
            export WINEDLLOVERRIDES="${lib.strings.concatStringsSep ";" wineDllOverrides}"
            export WINEDEBUG=-all

          ''
        }
        # ID for umu, not used for now
        export GAMEID="umu-starcitizen"
        export STORE="none"

        # Disable potential 70003 error
        unset MEMORY_PRESSURE_WATCH
        unset MEMORY_PRESSURE_WRITE


        ${optionalString enableGlCache ''
          # NVIDIA
          export __GL_SHADER_DISK_CACHE=1;
          export __GL_SHADER_DISK_CACHE_SIZE=${builtins.toString glCacheSize};
          export __GL_SHADER_DISK_CACHE_PATH="$WINEPREFIX";
          export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1;
          # MESA (Intel & AMD)
          export MESA_SHADER_CACHE_DIR="$WINEPREFIX";
          export MESA_SHADER_CACHE_MAX_SIZE="${builtins.toString (builtins.floor (glCacheSize / 1024 / 1024 / 1024))}G";

        ''}
        export DXVK_ENABLE_NVAPI=1

        # Set NVIDIA_WINE_DLL_DIR is used to setup DLSS
        # If the environment variable is not set, dxvk-nvapi may not locate the required deps
        # This is just a simple check if the environment variable is not set and to set it if it's in the
        # usual NixOS path. This shouldn't be needed on other distros so the paths are not checked.
        if [ ! -d "${"\${NVIDIA_WINE_DLL_DIR:-}"}" ] && [ -d /run/opengl-driver/lib/nvidia/wine ]; then
          export NVIDIA_WINE_DLL_DIR='/run/opengl-driver/lib/nvidia/wine'
          export DXVK_NVAPI_D3D12_NV_SHADER_EXTN=1
        fi

        # For whatever reason, your user isnt known if this isnt done...
        USER="$(whoami)"
        RSI_LAUNCHER="$WINEPREFIX/drive_c/Program Files/Roberts Space Industries/RSI Launcher/RSI Launcher.exe"

        # Begin extra vars
        ${toShellVars extraEnvVars}
        # End extra vars

        if [ "${"\${1:-}"}" = "--remove-eac-dir" ]; then
           wine cmd /c "echo Deleting: %APPDATA%\EasyAntiCheat & rmdir /s /q \"%APPDATA%\\EasyAntiCheat\""
        fi

        ${
          if useUmu
          then ''
            export PROTON_VERBS="${concatStringsSep "," protonVerbs}"
            export PROTONPATH="${protonPath}"
            if [ ! -f "$RSI_LAUNCHER" ]  || [ "${"\${1:-}"}"  = "--force-install" ]; then umu-run "${lib.getExe rsi-installer}" /S; fi
          ''
          else ''
            if [ "${"\${1:-}"}" = "--force-install" ] || ( ! setup_is_current ); then
                # Ensure all tricks are installed
                ${toShellVars {
              inherit tricks;
              tricksInstalled = 1;
            }}

                # winetricks puts this in the wrong 32-bit key, breaking rundll32 in wineboot -u
                wine reg add 'HKLM\Software\Microsoft\.NETFramework' /v OnlyUseLatestCLR /t REG_DWORD /d 1 /f /reg:32

                wineprefix-preparer

                for trick in "${"\${tricks[@]}"}"; do
                   if [ "${"\${1:-}"}" = "--force-install" ] || (! winetricks list-installed | grep -qw "$trick"); then
                     echo "winetricks: Installing $trick"
                     yes | winetricks -q -f "$trick"
                     tricksInstalled=0
                   fi
                done

                # dotnet48 leaves the prefix on win7
                wine winecfg -v win10

                # dlss fixes
                for dll in 'cryptbase.dll' 'devobj.dll' 'drvstore.dll'; do
                  if [ ! -e "$WINEPREFIX/drive_c/windows/system32/$dll" ]; then
                    ln -sv "$WINEPREFIX/drive_c/windows/system32/cryptui.dll" "$WINEPREFIX/drive_c/windows/system32/$dll"
                  fi
                done

                # This helps fixes SC bugs when wine is detected
                ${HideWineExports}
                # Optionally Hide the tray icon in SC since it doesn't go to tray on wayland
                ${HideTrayIcon}
                if [ "$tricksInstalled" -eq 0 ]; then
                  # Ensure wineserver is restarted after tricks are installed
                  wineserver -k
                fi

            fi

            if [ ! -e "$RSI_LAUNCHER" ] || [ "${"\${1:-}"}" = "--force-install" ]; then
              mkdir -p "$WINEPREFIX/drive_c/Program Files/Roberts Space Industries/StarCitizen/"{LIVE,PTU}

              # install launcher using silent install
              WINEDLLOVERRIDES="dxwebsetup.exe,dotNetFx45_Full_setup.exe,winemenubuilder.exe=d" wine ${lib.getExe rsi-installer} /S

              wineserver -k
            fi
          ''
        }
        ${lib.optionalString disableEac ''
          # Anti-cheat
          export EOS_USE_ANTICHEATCLIENTNULL=1
        ''}
        # Enforce wayland driver if not using x11
        # Vulkan doesnt work without this
        ${
          lib.optionalString enforceWaylandDrv ''
            if [ "${"\${XDG_SESSION_TYPE:-}"}" != "x11" ]; then
              export WINEDLLOVERRIDES="${"\${WINEDLLOVERRIDES:+\${WINEDLLOVERRIDES};}"}winex11.drv=d"
              set -- "$@" "--in-process-gpu"
            fi
          ''
        }
        echo '# nix-citizen revision tag for future migrations' >  "$MIGRATION_STATE"
        echo '${rev}' >> "$MIGRATION_STATE"
        echo -n "$_CURRENT_SCRIPT_HASH" >> "$MIGRATION_STATE"
        # Set runtime path for wine & the shell path to be in the wine prefix
        cd "$WINEPREFIX"

        if [ "${"\${1:-}"}"  = "--shell" ]; then
          set +x
          echo "Entered Shell for star-citizen"
          exec ${lib.getExe bash};
        fi

        # Only execute gamemode if it exists on the system
        if command -v gamemoderun > /dev/null 2>&1; then
            gamemode="gamemoderun"
        else
            gamemode=""
        fi

        # Restart wineserver
        wineserver -k
        wineserver

        # Don't forward this script's own flags to the launcher
        case "${"\${1:-}"}" in
          --force-install|--remove-eac-dir) shift ;;
        esac

        ${preCommands}
        ${
          if useUmu
          then ''
            ${cmd}
          ''
          else ''
            if [[ -t 1 ]]; then
               ${cmd}
            else
                echo "Working arround known launcher error by outputting logs to $WINEPREFIX/sc-launch.log"
                ${cmd} > "$WINEPREFIX/sc-launch.log" 2>&1
            fi
            wineserver -w
          ''
        }
        ${postCommands}
      '';
    dontUnpack = true;
    installPhase = ''
      for size in 16 32 48 256; do
        outPath=$out/share/icons/hicolor/"$size"x"$size"/apps/${finalAttrs.pname}.png
        install -D -m444 ${rsi-installer}/share/icons/hicolor/"$size"x"$size"/apps/rsi-launcher.png "$outPath"
      done
      install -D -m744 "${finalAttrs.src}" $out/bin/${finalAttrs.pname}
      install -D -m744 "${finalAttrs.desktopItem}/share/applications/${finalAttrs.pname}.desktop" "$out/share/applications/${finalAttrs.pname}.desktop"

    '';

    # wrapProgram $out/bin/${finalAttrs.pname} \
    #    --prefix PATH : ${lib.makeBinPath ((
    #     if useUmu
    #     then [umu-launcher]
    #     else [wine winetricks wineprefix-preparer]
    #   )
    #   ++ optional gameScopeEnable gamescope)} \
    #    --prefix XDG_DATA_DIRS : "$out"

    passthru = {
      updateScript = writeScriptBin "rsi-launcher-update.sh" builtins.readFile ./update.sh;
      extraArgs =
        lib.warnIf (extraArgs != {}) ''
          ${pname}: Extra arguments are not used in the derivation, they will be ignored.
            In a future update this will error.
        ''
        builtins.attrNames
        extraArgs;
    };

    meta = {
      description = "RSI Launcher installer and launch script";
      homepage = "https://robertsspaceindustries.com/";
      license = lib.licenses.unfree;
      maintainers = with lib.maintainers; [fuzen];
      platforms = ["x86_64-linux"];
      mainProgram = finalAttrs.pname;
    };
  })
