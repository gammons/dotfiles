{ pkgs }:
pkgs.runCommand "dotfiles-paths" { } ''
  sway=${../base/.config/sway/config}
  lid=${../base/.config/sway/scripts/lid_down}
  if grep -n '/usr/bin/brightnessctl' "$sway"; then
    echo "sway config still calls /usr/bin/brightnessctl"; exit 1
  fi
  if ! grep -q 'systemctl suspend-then-hibernate || systemctl suspend' "$lid"; then
    echo "lid_down lacks the suspend-then-hibernate fallback"; exit 1
  fi
  touch $out
''
