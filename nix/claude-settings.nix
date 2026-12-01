# Default values in the user's ~/.claude/settings.json (macOS). Claude Code and
# claude-status also write that file, so it isn't managed as a whole: a
# variable is only added when it's missing, and an existing value (even "0")
# is left alone.
{ config, lib, pkgs, ... }:

let
  env = {
    CLAUDE_CODE_EXPERIMENTAL_CODE_MODE = "1";
  };

  user = config.system.primaryUser;

  ensure = pkgs.writeShellApplication {
    name = "claude-settings-ensure";
    runtimeInputs = [ pkgs.coreutils pkgs.jq ];
    text = ''
      settings="$HOME/.claude/settings.json"
      mkdir -p "$HOME/.claude"
      # Write through a symlink rather than replacing it.
      if [[ -L $settings ]]; then settings=$(readlink -f "$settings"); fi
      if [[ ! -e $settings ]]; then echo '{}' >"$settings"; fi

      tmp=$(mktemp "$settings.XXXXXX")
      trap 'rm -f "$tmp"' EXIT
      jq --argjson defaults ${lib.escapeShellArg (builtins.toJSON env)} \
        '.env = $defaults + (.env // {})' "$settings" >"$tmp"
      # Unchanged content: leave the file (and its timestamp) alone.
      if [[ $(jq -S . "$tmp") == "$(jq -S . "$settings")" ]]; then exit 0; fi
      chmod --reference="$settings" "$tmp"
      mv "$tmp" "$settings"
      echo "Claude Code: added missing defaults to $settings"
    '';
  };
in
{
  # Activation runs as root; a broken settings file must not fail the switch.
  system.activationScripts.postActivation.text = ''
    sudo -H -u ${lib.escapeShellArg user} ${lib.getExe ensure} \
      || echo "warning: could not update Claude Code's settings.json" >&2
  '';
}
