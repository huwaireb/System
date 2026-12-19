{ lib, pkgs, config, ... }:
let
  cliproxyapi = pkgs.callPackage ../../../packages/cliproxyapi/package.nix { };
in
lib.mkIf config.ai.cliproxy.enable {
  home.packages = [ cliproxyapi ];
  # Adopt the bootstrap unit and its enablement link on first activation.
  xdg.configFile."systemd/user/cliproxyapi.service".force = true;
  xdg.configFile."systemd/user/default.target.wants/cliproxyapi.service".force = true;

  # OAuth grants and keys live outside the Nix store. Bootstrap this private
  # config before starting the unit; never embed its contents in Nix.
  systemd.user.services.cliproxyapi = {
    Unit = {
      Description = "Private Claude and Codex authentication hub";
      ConditionPathExists = "%h/.config/cliproxyapi/config.yaml";
    };
    Service = {
      ExecStart = "${cliproxyapi}/bin/cliproxyapi -config %h/.config/cliproxyapi/config.yaml";
      # The tailnet route is owned by cliproxy-tailscale-serve.service (root);
      # the operator cannot `tailscale serve` while rex serves a unix socket.
      Restart = "always";
      RestartSec = 5;
      UMask = "0077";
      NoNewPrivileges = true;
      PrivateTmp = true;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
