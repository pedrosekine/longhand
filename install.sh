#!/bin/sh
# Longhand's one-line install on macOS and Linux (2026-11-29; docs/install.md):
#
#   curl -fsSL https://raw.githubusercontent.com/pedrosekine/longhand/main/install.sh | sh
#
# It fetches the newest release of Longhand (a tag's source, not a git
# checkout) into ~/.local/share/longhand/app and runs that copy's
# tools/install, which does the rest as it does from a clone, and opens the
# page. Run again, it is the update: the newest release put in place of the
# copy there (that copy's Python moved into it, so Qt is not fetched again;
# the copy before kept as app.old), then the install again; an install
# that fails puts the copy before back in its place. `longhand update` on
# a release copy runs the install.sh that came with it.
#
# It needs only what the system ships: curl, tar, uname, mkdir, mv. On
# macOS, and on Linux without Omarchy's shell, Longhand runs on a Python of
# 3.11 or newer in a venv of its own: uv brings that Python, and uv is
# installed first when it is not here (astral's own installer, into
# ~/.local/bin, told to leave the person's shell settings as they are:
# UV_NO_MODIFY_PATH; what it prints is kept, and said only when it fails).
# On Omarchy, Omarchy's python3.
#
# Set to change what it does:
#   LONGHAND_HOME     where the copy goes (default: $XDG_DATA_HOME/longhand/app)
#   LONGHAND_VERSION  a release's tag (v0.1.0) instead of the newest
#   LONGHAND_TARBALL  a .tar.gz to install instead, a URL or a file (tests, CI)
# Arguments go to tools/install: curl ... | sh -s -- --vault ~/Notes
#
# Everything runs from main(), called on the last line, so a download cut
# short runs nothing.
set -eu

REPO=pedrosekine/longhand
FROM_CLONE="https://github.com/$REPO#from-a-copy-of-the-repo-to-work-on-longhand"

say() { printf '%s\n' "$*"; }
fail() {
    printf 'longhand install: %s\n' "$*" >&2
    exit 1
}

# What cleanup() puts back when a run stops before the swap.
work=""
new=""
app=""
swapped=""
had_old=""

cleanup() {
    if [ -z "$swapped" ] && [ -n "$app" ]; then
        # The copy's Python, back where it was; the copy before it too.
        if [ -n "$new" ] && [ -d "$new/.venv" ] && [ -d "$app" ] && [ ! -e "$app/.venv" ]; then
            mv "$new/.venv" "$app/.venv" || true
        fi
        if [ -n "$work" ] && [ -d "$work/older" ] && [ ! -e "$app.old" ]; then
            mv "$work/older" "$app.old" || true
        fi
    fi
    if [ -n "$work" ] && [ -d "$work" ]; then
        rm -rf "$work"
    fi
    if [ -n "$app" ]; then
        rmdir "$(dirname "$app")" 2>/dev/null || true     # only when this run made it and left it empty
    fi
}

# As tools/install chooses (qt_host_wanted): the PySide6 host on macOS, and
# on Linux without Omarchy's shell (LONGHAND_QT_HOST=1 asks for it there
# too, LONGHAND_SKIP_SHELL_CHECK=1 takes Omarchy's way without the shell,
# for a test).
qt_host() {
    if [ "$system" = macos ] || [ "${LONGHAND_QT_HOST:-}" = 1 ]; then
        return 0
    fi
    if command -v omarchy-shell >/dev/null 2>&1 || [ "${LONGHAND_SKIP_SHELL_CHECK:-}" = 1 ]; then
        return 1
    fi
    return 0
}

# uv on PATH, else where astral's installer puts it ($XDG_BIN_HOME,
# $XDG_DATA_HOME/../bin, ~/.local/bin; ~/.cargo/bin before uv 0.5), which
# this shell's PATH lacks when it was installed just now.
find_uv() {
    if command -v uv >/dev/null 2>&1; then
        command -v uv
        return 0
    fi
    for candidate in "${XDG_BIN_HOME:-$HOME/.local/bin}/uv" "${XDG_DATA_HOME:-$HOME/.local/share}/../bin/uv" \
        "$HOME/.local/bin/uv" "$HOME/.cargo/bin/uv"; do
        if [ -x "$candidate" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 0
}

# The one folder at the top of a release's tarball (GitHub names it
# longhand-<tag without v>); nothing when there is not exactly one.
top_folder() {
    set -- "$1"/*
    if [ "$#" -eq 1 ] && [ -d "$1" ]; then
        printf '%s\n' "$1"
    fi
}

# A Python that runs and is 3.11 or newer.
python_ok() {
    [ -x "$1" ] && "$1" -c 'import sys; sys.exit(sys.version_info < (3, 11))' </dev/null >/dev/null 2>&1
}

# A path under the home said from ~, as a person types it.
tilde() {
    case $1 in
        "$HOME"/*) printf '~%s\n' "${1#"$HOME"}" ;;
        *) printf '%s\n' "$1" ;;
    esac
}

# uv, by astral's installer (https://astral.sh/uv), into ~/.local/bin. Until
# 2026-11-29 it printed its own PATH advice and a WARN about commands
# "shadowed", and wrote ~/.profile, ~/.zshrc (made when absent) and fish's
# conf.d, none of it said: now UV_NO_MODIFY_PATH, its output kept in a file
# and shown only when it fails. Longhand finds uv by its path (find_uv,
# tools/install's linux_uv and _mac_tool).
install_uv() {
    say "uv is not here: installing it (astral's installer, https://astral.sh/uv), which brings the Python Longhand runs on, for you alone"
    uv_dir=${XDG_BIN_HOME:-$HOME/.local/bin}
    if ! curl -LsSf https://astral.sh/uv/install.sh >"$work/uv-install.sh" 2>"$work/uv-install.log" ||
        ! UV_NO_MODIFY_PATH=1 UV_PRINT_QUIET=1 UV_INSTALL_DIR="$uv_dir" sh "$work/uv-install.sh" \
            </dev/null >>"$work/uv-install.log" 2>&1; then
        cat "$work/uv-install.log" >&2
        fail "uv was not installed (what its installer said is above): install it (https://docs.astral.sh/uv/), then this again"
    fi
    say "uv installed in $(tilde "$uv_dir"), for Longhand; your shell's settings left as they are"
}

main() {
    # The PATH of the person's terminal, before uv's folder is put first
    # below: tools/install says from it whether `longhand` is found by name.
    LONGHAND_PATH_BEFORE=${LONGHAND_PATH_BEFORE:-$PATH}
    export LONGHAND_PATH_BEFORE
    case "$(uname -s)" in
        Darwin) system=macos ;;
        Linux) system=linux ;;
        MINGW* | MSYS* | CYGWIN*)
            fail "on Windows, in PowerShell: irm https://raw.githubusercontent.com/$REPO/main/install.ps1 | iex" ;;
        *) fail "Longhand installs on macOS, Linux and Windows; this is $(uname -s)" ;;
    esac
    for tool in curl tar; do
        command -v "$tool" >/dev/null 2>&1 || fail "$tool is not here, and the install needs it: install $tool, then this again"
    done

    # Where: ~/.local/share/longhand is Longhand's by XDG's rules, and
    # nothing else of Longhand's is kept under it (the config is in
    # ~/.config/longhand, the state in ~/.local/state/longhand, the
    # launcher's entry and icon in ~/.local/share/applications and icons);
    # app/ in it leaves room beside it for app.old and a swap's temporary
    # folder, all on one filesystem, so each move is a rename.
    app=${LONGHAND_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/longhand/app}
    case $app in
        /*) ;;
        *) app=$(pwd)/$app ;;
    esac
    while [ "${app%/}" != "$app" ]; do app=${app%/}; done
    tarball=${LONGHAND_TARBALL:-}
    case $tarball in
        "" | /* | *://*) ;;
        *) tarball=$(pwd)/$tarball ;;
    esac

    if [ -e "$app/.git" ]; then
        fail "$app is a git checkout of Longhand: \`longhand update\` there updates it (a git pull). Nothing changed."
    fi
    old_tag=""
    if [ -f "$app/RELEASE" ]; then
        old_tag=$(sed -n 's/^tag=//p' "$app/RELEASE" | head -n 1)
    elif [ -d "$app" ] && [ -n "$(ls -A "$app" 2>/dev/null)" ]; then
        fail "$app holds something that is not a copy of Longhand's (no RELEASE file in it): empty it, or set LONGHAND_HOME to another folder. Nothing changed."
    fi

    parent=$(dirname "$app")
    mkdir -p "$parent"
    work="$parent/.longhand-new.$$"
    mkdir "$work"

    # Which release.
    tag=${LONGHAND_VERSION:-}
    if [ -n "$tarball" ]; then
        source=$tarball
    else
        if [ -z "$tag" ]; then
            code=$(curl -sSL -o "$work/latest.json" -w '%{http_code}' -H 'Accept: application/vnd.github+json' \
                "https://api.github.com/repos/$REPO/releases/latest") || code=000
            case $code in
                200) tag=$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$work/latest.json" | head -n 1) ;;
                404) fail "Longhand has no release yet, so there is nothing to install this way. For now, install it from a copy of the repo: $FROM_CLONE" ;;
                *) fail "GitHub did not say which release of Longhand is the newest (HTTP $code): try again in a moment, or name one (LONGHAND_VERSION=v0.1.0). Nothing changed." ;;
            esac
            [ -n "$tag" ] || fail "GitHub's answer named no release: try again in a moment, or name one (LONGHAND_VERSION=v0.1.0). Nothing changed."
        fi
        source="https://github.com/$REPO/archive/refs/tags/$tag.tar.gz"
    fi

    if [ -z "$tarball" ] && [ -n "$old_tag" ] && [ "$tag" = "$old_tag" ]; then
        say "Longhand $tag is in $(tilde "$app") already, the newest: the install runs again all the same"
    else
        say "installing Longhand ${tag:-from $source} into $(tilde "$app")"
        say "fetching $source"
        case $source in
            *://*)
                curl -fsSL --retry 2 -o "$work/release.tar.gz" "$source" ||
                    fail "could not fetch $source (the releases: https://github.com/$REPO/releases). Nothing changed." ;;
            *)
                [ -f "$source" ] || fail "no file $source. Nothing changed."
                cp "$source" "$work/release.tar.gz" ;;
        esac
        mkdir "$work/x"
        tar -xzf "$work/release.tar.gz" -C "$work/x" 2>/dev/null ||
            fail "$source did not unpack (not a .tar.gz, or cut short). Nothing changed."
        new=$(top_folder "$work/x")
        if [ -z "$new" ] || [ ! -f "$new/tools/install" ]; then
            fail "$source is not a release of Longhand's (no single folder with tools/install in it). Nothing changed."
        fi
        [ -n "$tag" ] || tag=$(basename "$new")
        printf 'tag=%s\nsource=%s\n' "$tag" "$source" >"$new/RELEASE"

        # The Longhand running from the copy there quits first (what is
        # typed is saved as it quits): it would read the new copy's files
        # once they are in place.
        if [ -d "$app" ] && qt_host && [ -x "$app/.venv/bin/longhand" ]; then
            "$app/.venv/bin/longhand" quit </dev/null >/dev/null 2>&1 || true
        fi
        # The copy's Python, Qt and all, goes into the new one: after the
        # swap it is at the same path, so its own paths, the editable
        # install and the launchers that name it stay right.
        if [ -d "$app/.venv" ]; then
            mv "$app/.venv" "$new/.venv"
        fi
        # The swap: the copy there becomes app.old (the one before it goes),
        # the new one app. A move that fails puts the old one back.
        if [ -d "$app" ] && [ ! -f "$app/RELEASE" ]; then
            rmdir "$app"                    # empty (anything else was refused above): nothing to keep
        fi
        if [ -e "$app.old" ]; then
            mv "$app.old" "$work/older"
        fi
        if [ -d "$app" ]; then
            mv "$app" "$app.old"
            had_old=1
        fi
        if ! mv "$new" "$app"; then
            if [ -n "$had_old" ]; then
                mv "$app.old" "$app"
            fi
            fail "the new copy could not be put in $app: the copy there is as it was"
        fi
        swapped=1
        new="$app"
        if [ -n "$old_tag" ]; then
            say "Longhand $tag in place of $old_tag (that copy kept as $(tilde "$app.old"))"
        fi
    fi

    # The Python tools/install runs on.
    cd "$app"
    if qt_host; then
        uv=$(find_uv)
        if python_ok "$app/.venv/bin/python"; then
            py="$app/.venv/bin/python"      # the copy's own (an update): nothing fetched
        else
            if [ -z "$uv" ]; then
                install_uv
                uv=$(find_uv)
                if [ -z "$uv" ]; then
                    cat "$work/uv-install.log" >&2
                    fail "uv was not installed (what its installer said is above): install it (https://docs.astral.sh/uv/), then this again"
                fi
            fi
            say "Python 3.13, uv's own (about 35 MB the first time)"
            # only-managed: not Homebrew's (a framework build, which
            # Longhand.app cannot make its own) nor a system one older
            # than 3.11; macOS's /usr/bin/python3 is never asked.
            # UV_PYTHON_INSTALL_BIN=0: no python3.13 of its own put in
            # ~/.local/bin (uv 0.8 and later; an older uv takes no notice).
            UV_PYTHON_PREFERENCE=only-managed UV_PYTHON_INSTALL_BIN=0 "$uv" python install --quiet 3.13 </dev/null
            py=$(UV_PYTHON_PREFERENCE=only-managed "$uv" python find --system 3.13 </dev/null)
            python_ok "$py" || fail "uv's Python 3.13 is not there ($py): \`$uv python install 3.13\`, then this again"
        fi
        # tools/install makes the venv with uv: found first on PATH.
        if [ -n "$uv" ]; then
            PATH="$(dirname "$uv"):$PATH"
            export PATH
        fi
    else
        command -v python3 >/dev/null 2>&1 || fail "python3 is not here (Omarchy has it): install it, then this again"
        py=python3
    fi

    # From a person's terminal, tools/install reads the terminal (it opens
    # the page at the end; GNOME's y/N for the keys): under `curl | sh` this
    # script's input is the pipe, so it is given /dev/tty. Otherwise (a
    # test, CI, and `longhand update`, which sets LONGHAND_UPDATE and asks
    # nothing again) the page is left closed.
    say ""
    rc=0
    if [ -z "${LONGHAND_UPDATE:-}" ] && [ -t 1 ] && (: </dev/tty) 2>/dev/null; then
        "$py" "$app/tools/install" "$@" </dev/tty || rc=$?
    else
        "$py" "$app/tools/install" --no-open "$@" </dev/null || rc=$?
    fi
    if [ "$rc" -ne 0 ]; then
        say ""
        say "the install did not end well: what it said is above (the doctor's last)."
        if [ -n "$swapped" ] && [ -n "$had_old" ] && [ -n "$old_tag" ]; then
            # The copy before put back in its place (2026-12-09: until then
            # it was left in app.old, the new one half installed, and
            # `longhand update` said "updated"), and its install run again,
            # so the plugins and links are its own once more.
            if put_back; then
                say "$old_tag is back in $(tilde "$app"), as it was; its install runs again"
                say ""
                "$py" "$app/tools/install" --no-open "$@" </dev/null ||
                    say "the install of $old_tag did not end well either: what it said is above"
            else
                say "The copy before ($old_tag) is in $app.old."
            fi
        elif [ -n "$swapped" ] && [ -n "$old_tag" ]; then
            say "The copy before ($old_tag) is in $app.old."
        fi
        exit "$rc"
    fi
}

# After an install that failed: the copy before back in $app, its Python
# with it (moved into the new copy at the swap), the one before that back
# as app.old; the new copy goes with the work folder. 1 when a move
# failed (the copies are then where the swap left them).
put_back() {
    cd "$parent" || return 1
    moved_venv=""
    if [ -d "$app/.venv" ] && [ ! -e "$app.old/.venv" ]; then
        mv "$app/.venv" "$app.old/.venv" || return 1
        moved_venv=1
    fi
    if ! mv "$app" "$work/failed"; then
        [ -z "$moved_venv" ] || mv "$app.old/.venv" "$app/.venv" 2>/dev/null || true
        return 1
    fi
    if ! mv "$app.old" "$app"; then
        # The new copy back in $app, its Python with it (until 2026-12-09
        # that stayed in app.old, and the copy in $app had none).
        if mv "$work/failed" "$app" && [ -n "$moved_venv" ]; then
            mv "$app.old/.venv" "$app/.venv" 2>/dev/null || true
        fi
        return 1
    fi
    if [ -d "$work/older" ]; then
        mv "$work/older" "$app.old" || true
    fi
    return 0
}

trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

main "$@"
