# Runs sway's lid scripts against stub swaymsg/busctl/systemctl and checks what they do.
{ pkgs }:
pkgs.runCommand "lid-scripts"
  {
    nativeBuildInputs = [
      pkgs.jq
      pkgs.util-linux
    ];
  }
  ''
    scripts=${../base/.config/sway/scripts}

    # NixOS has no /bin/bash.
    if grep -l '^#!/bin/bash' "$scripts"/*; then
      echo "scripts above use #!/bin/bash"; exit 1
    fi

    stubs=$TMPDIR/stubs
    mkdir -p "$stubs"
    cat > "$stubs/swaymsg" <<'EOF'
    #!${pkgs.runtimeShell}
    if [ "$*" = "-t get_outputs" ]; then echo "$OUTPUTS"; else echo "swaymsg $*" >> "$CALLS"; fi
    EOF
    cat > "$stubs/busctl" <<'EOF'
    #!${pkgs.runtimeShell}
    echo "s \"$LID_POLICY\""
    EOF
    for cmd in systemctl noctalia sleep; do
      printf '#!${pkgs.runtimeShell}\necho "%s $*" >> "$CALLS"\n' "$cmd" > "$stubs/$cmd"
    done
    chmod +x "$stubs"/*
    export PATH=$stubs:$PATH HOME=$TMPDIR

    internal='[{"name":"eDP-1","active":true}]'
    docked='[{"name":"eDP-1","active":true},{"name":"DP-1","active":true}]'

    run() { # name outputs lid-policy
      export CALLS=$TMPDIR/$1.calls OUTPUTS=$2 LID_POLICY=$3
      : > "$CALLS"
      bash "$scripts/lid_down"
    }
    fail() { echo "FAIL: $*"; cat "$CALLS"; exit 1; }

    run docked "$docked" suspend-then-hibernate
    grep -qx 'swaymsg output eDP-1 disable' "$CALLS" || fail "docked: eDP-1 not disabled"
    ! grep -q '^systemctl' "$CALLS" || fail "docked: suspended"

    run logind "$internal" suspend-then-hibernate
    ! grep -q '^systemctl' "$CALLS" || fail "logind handles the lid, but lid_down suspended too"

    run script "$internal" ignore
    grep -qx 'systemctl suspend-then-hibernate' "$CALLS" || fail "logind ignores the lid, but lid_down didn't suspend"

    touch $out
  ''
