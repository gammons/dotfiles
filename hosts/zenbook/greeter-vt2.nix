# A second greetd login screen on VT 2, so grant and grant-work can be logged in
# side by side (VT 1 is NixOS's greetd service). Modelled on nixpkgs' greetd unit.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.greetd;
  settings = cfg.settings // {
    terminal = {
      vt = 2;
      # Wait until someone switches to VT 2 instead of taking the screen at boot.
      switch = false;
    };
  };
in
{
  # Otherwise logind starts a text login on VT 2 when it's switched to.
  systemd.services."autovt@tty2".enable = false;

  systemd.services.greetd-vt2 = {
    description = "Greeter daemon on VT 2";
    wants = [ "systemd-user-sessions.service" ];
    after = [
      "systemd-user-sessions.service"
      "getty@tty2.service"
    ];
    conflicts = [ "getty@tty2.service" ];
    serviceConfig = {
      ExecStart = "${lib.getExe cfg.package} --config ${(pkgs.formats.toml { }).generate "greetd-vt2.toml" settings}";
      Restart = "on-success";
      IgnoreSIGPIPE = false;
      SendSIGHUP = true;
      TimeoutStopSec = "30s";
      KeyringMode = "shared";
      Type = "idle";
    };
    # Don't kill a user session when using nixos-rebuild.
    restartIfChanged = false;
    wantedBy = [ "graphical.target" ];
  };
}
