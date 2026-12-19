{ lib, stdenvNoCC, fetchurl }:
let
  version = "8.1.21";
  releases = {
    x86_64-linux = {
      arch = "amd64";
      hash = "sha256-8ul7itnGc0Kedp+0QMbrZOZBJFbitrhpjjVg8S6sijA=";
    };
    aarch64-linux = {
      arch = "aarch64";
      hash = "sha256-GYRMkdJ1PGMxkqruylleVJSm4N148fkwo4jDs6Ag49c=";
    };
  };
  release = releases.${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "cliproxyapi";
  inherit version;
  # The upstream portable build is static and does not load dynamic plugins.
  src = fetchurl {
    url = "https://github.com/router-for-me/CLIProxyAPI/releases/download/v${version}/CLIProxyAPI_${version}_linux_${release.arch}_no-plugin.tar.gz";
    inherit (release) hash;
  };
  sourceRoot = ".";
  installPhase = ''
    runHook preInstall
    install -Dm755 cli-proxy-api "$out/bin/cliproxyapi"
    runHook postInstall
  '';
  meta = {
    description = "Private Claude and Codex authentication hub";
    homepage = "https://github.com/router-for-me/CLIProxyAPI";
    license = lib.licenses.mit;
    platforms = builtins.attrNames releases;
    mainProgram = "cliproxyapi";
  };
}
