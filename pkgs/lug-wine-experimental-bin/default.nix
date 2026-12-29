{
  lib,
  stdenvNoCC,
  fetchzip,
  staging ? false,
  # The build that defaults to Wine's Wayland driver.
  # Not named `wayland`, callPackage would pass the library
  useWayland ? false,
  ...
}: let
  info = builtins.fromJSON (builtins.readFile ./sources.json);
  suffix = "${lib.optionalString staging "-staging"}-experimental${lib.optionalString useWayland "-wayland"}";
  # LUG doesn't publish every variant in every release
  variant =
    info.variants."tkg${suffix}"
    or (throw "lug-wine-experimental-bin: LUG has no tkg${suffix} build for ${info.version}");
in
  stdenvNoCC.mkDerivation {
    pname = "lug-wine${suffix}-bin";
    inherit (info) version;
    src = fetchzip {inherit (variant) url hash;};
    installPhase = "cp -r $src $out";
    meta = {
      description = "lug-wine prebuilt binaries with experimental patches intended for FHS environments";
      homepage = "https://github.com/starcitizen-lug/lug-wine-experimental";
      license = lib.licenses.mit;
      maintainers = with lib.maintainers; [fuzen];
    };
  }
