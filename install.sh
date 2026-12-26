#!/bin/sh
# Installs or updates turn: one ready-made program in ~/.local/bin, and nothing else.
set -eu

fail() { echo "turn: $1" >&2; exit 1; }

# A truncated download must do nothing.
main() {
    from=https://github.com/juanpujol/turn/releases/latest/download
    dir=$HOME/.local/bin

    case "$(uname -sm)" in
        "Linux x86_64") file=turn-linux-x64 ;;
        "Darwin arm64") file=turn-macos-arm64 ;;
        *) fail "there is no ready-made program for $(uname -sm) yet. The README says how to build it." ;;
    esac
    # Recognize earlier releases by their usage message without running the file.
    if [ -e "$dir/turn" ] || [ -L "$dir/turn" ]; then
        [ ! -L "$dir/turn" ] && [ -f "$dir/turn" ] &&
            LC_ALL=C grep -aFq 'turn <command>   wait for a place, then run the command' "$dir/turn" ||
            fail "will not replace another program at $dir/turn."
    fi
    mkdir -p "$dir"
    new=$(mktemp -d "$dir/.turn.XXXXXX")
    trap 'rm -rf "$new"' EXIT
    cd "$new"
    curl -fsSL -O "$from/$file" -O "$from/SHA256SUMS" || fail "the download failed."
    grep " $file\$" SHA256SUMS >sum || fail "the download has no checksum."
    if command -v sha256sum >/dev/null; then sha256sum -c sum >/dev/null; else shasum -a 256 -c sum >/dev/null; fi ||
        fail "the download is damaged."
    chmod 755 "$file"
    code=0
    "./$file" 2>/dev/null || code=$?
    [ "$code" = 2 ] || fail "the program does not run on this system. The README says how to build it."
    # By rename, so commands that run right now keep the old file.
    mv -f "$file" "$dir/turn"
    echo "Installed $dir/turn"
    case ":$PATH:" in
        *":$dir:"*) ;;
        *) echo "It is not in your PATH yet. Add this line to your shell's startup file:"
           echo "  export PATH=\"\$HOME/.local/bin:\$PATH\"" ;;
    esac
}

main
