# Grok Bot on NixOS — design

## Intent

Install xAI's Grok Bot desktop app on the NixOS machines, and have it appear on
its own on a freshly installed laptop, without having to bump a version in the
repo every couple of weeks.

## Constraints

- Grok Bot isn't in nixpkgs. Linux builds are `.deb`, `.rpm` and AppImage only.
- The app refuses to run once it is more than 14 days old and a newer version
  exists, and it ships often. A version pinned in Nix would need bumping about
  every two weeks.
- `https://api2.cursor.sh/updates/download/stable/linux-x64/grok-bot-6f47c900083d6a0c`
  redirects to the newest x64 AppImage (1.11.0, 155 MB, on 2026-12-11).

## Approaches

1. **AppImage the app updates itself (chosen).** NixOS AppImage support, a
   first-login download of the AppImage, and a menu entry. The app replaces its
   own file on update. The file itself isn't in the repo.
2. **Nix package of the AppImage or .deb.** Fully declarative and pinned, but
   needs a version bump and rebuild roughly every two weeks or the app stops.
   Rejected for that chore.

## Design

- `modules/desktop.nix`: `programs.appimage = { enable = true; binfmt = true; }`.
- `home/default.nix`:
  - user service `grok-bot-download`, modelled on `dotfiles-clone`: runs only
    when `~/Applications/Grok_Bot.AppImage` is missing, downloads from the link
    above to a temporary file, makes it executable, moves it into place;
    retries every 30 s until the network is up; wanted by `default.target`.
  - menu entry "Grok Bot" that runs `~/Applications/Grok_Bot.AppImage`.
- After the first download Nix never touches the file; the app updates itself.

## Non-goals

- Pinning a version, or a custom icon (a generic icon is fine for now).
- The Grok Build CLI (`grok`), which is a different product.
