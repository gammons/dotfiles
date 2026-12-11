# Runs sway's switch_user and lock_on_leave against stub loginctl/busctl/noctalia/sleep.
{ pkgs }:
pkgs.runCommand "user-switch"
  {
    nativeBuildInputs = [ pkgs.jq ];
  }
  ''
    scripts=${../base/.config/sway/scripts}
    sway=${../base/.config/sway/config}

    stubs=$TMPDIR/stubs
    mkdir -p "$stubs"
    # loginctl: list-sessions prints $SESSIONS; show-session pops the next value
    # from $QUEUE (repeating the last one); everything else is logged.
    cat > "$stubs/loginctl" <<'EOF'
    #!${pkgs.runtimeShell}
    case "$1" in
      list-sessions) echo "$SESSIONS" ;;
      show-session)
        echo "show-session" >> "$CALLS"
        head -n1 "$QUEUE"
        [ "$(wc -l < "$QUEUE")" -gt 1 ] && sed -i 1d "$QUEUE"
        ;;
      *) echo "loginctl $*" >> "$CALLS" ;;
    esac
    EOF
    # sleep: counted; exits the whole script after $MAX_SLEEPS (for the endless loop).
    cat > "$stubs/sleep" <<'EOF'
    #!${pkgs.runtimeShell}
    n=$(( $(cat "$TMPDIR/sleeps" 2>/dev/null || echo 0) + 1 ))
    echo $n > "$TMPDIR/sleeps"
    if [ -n "''${MAX_SLEEPS:-}" ] && [ $n -ge "$MAX_SLEEPS" ]; then kill -TERM $PPID; fi
    EOF
    for cmd in noctalia busctl; do
      printf '#!${pkgs.runtimeShell}\necho "%s $*" >> "$CALLS"\n' "$cmd" > "$stubs/$cmd"
    done
    chmod +x "$stubs"/*
    export PATH=$stubs:$PATH

    two='[{"session":"3","user":"grant","seat":"seat0","class":"user","tty":"tty1"},{"session":"4","user":"grant","seat":null,"class":"manager","tty":null},{"session":"7","user":"grant-work","seat":"seat0","class":"user","tty":"tty2"}]'
    alone='[{"session":"3","user":"grant","seat":"seat0","class":"user","tty":"tty1"},{"session":"4","user":"grant","seat":null,"class":"manager","tty":null}]'
    greeter='[{"session":"3","user":"grant","seat":"seat0","class":"user","tty":"tty1"},{"session":"9","user":"greeter","seat":"seat0","class":"greeter","tty":"tty2"},{"session":"10","user":"grant-work","seat":null,"class":"manager","tty":null}]'

    setup() { # name sessions queue...
      export CALLS=$TMPDIR/$1.calls QUEUE=$TMPDIR/$1.queue SESSIONS=$2
      shift 2
      : > "$CALLS"; rm -f "$TMPDIR/sleeps"
      printf '%s\n' "$@" > "$QUEUE"
    }
    fail() { echo "FAIL: $*"; cat "$CALLS"; exit 1; }
    has() { grep -qx "$1" "$CALLS"; }
    line() { grep -nx "$1" "$CALLS" | head -n1 | cut -d: -f1; }

    export USER=grant XDG_SESSION_ID=3 XDG_VTNR=1

    # other user logged in: lock first, then activate their session
    setup other "$two" yes
    bash "$scripts/switch_user"
    has 'noctalia msg session lock' || fail "other: didn't lock"
    has 'loginctl activate 7' || fail "other: didn't activate grant-work's session"
    [ "$(line 'noctalia msg session lock')" -lt "$(line 'loginctl activate 7')" ] || fail "other: activated before locking"
    ! grep -q '^busctl' "$CALLS" || fail "other: switched VT"

    # waits for the lock screen before leaving
    setup wait "$two" no no yes
    bash "$scripts/switch_user"
    [ "$(grep -c '^show-session' "$CALLS")" -eq 3 ] || fail "wait: expected 3 LockedHint polls"
    [ "$(line 'loginctl activate 7')" -gt "$(grep -n '^show-session' "$CALLS" | tail -n1 | cut -d: -f1)" ] || fail "wait: activated before LockedHint=yes"

    # gives up waiting after ~2 s and switches anyway
    setup timeout "$two" no
    bash "$scripts/switch_user"
    has 'loginctl activate 7' || fail "timeout: never switched"
    [ "$(grep -c '^show-session' "$CALLS")" -le 21 ] || fail "timeout: polled more than 2 s"

    # other user not logged in: go to the other VT's greeter
    setup vt1 "$alone" yes
    bash "$scripts/switch_user"
    has 'noctalia msg session lock' || fail "vt1: didn't lock"
    has 'busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 org.freedesktop.login1.Seat SwitchTo u 2' || fail "vt1: didn't switch to VT 2"
    XDG_VTNR=2 setup vt2 "$alone" yes
    XDG_VTNR=2 bash "$scripts/switch_user"
    has 'busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 org.freedesktop.login1.Seat SwitchTo u 1' || fail "vt2: didn't switch to VT 1"

    # greeter and seatless (manager) sessions don't count as "the other user"
    setup greeter "$greeter" yes
    bash "$scripts/switch_user"
    ! grep -q '^loginctl activate' "$CALLS" || fail "greeter: activated a greeter/manager session"
    has 'busctl call org.freedesktop.login1 /org/freedesktop/login1/seat/seat0 org.freedesktop.login1.Seat SwitchTo u 2' || fail "greeter: didn't switch to VT 2"

    # lock_on_leave: locks once per yes -> no transition
    setup leave "$two" yes yes no no yes no
    MAX_SLEEPS=6 bash "$scripts/lock_on_leave" || true
    [ "$(grep -c '^noctalia msg session lock' "$CALLS")" -eq 2 ] || fail "leave: expected 2 locks"

    grep -qx 'bindsym Mod4+Shift+u exec ~/.config/sway/scripts/switch_user' "$sway" || { echo "FAIL: no switch_user binding"; exit 1; }
    grep -qx 'exec ~/.config/sway/scripts/lock_on_leave' "$sway" || { echo "FAIL: lock_on_leave not started"; exit 1; }

    touch $out
  ''
