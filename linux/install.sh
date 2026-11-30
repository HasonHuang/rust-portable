#!/usr/bin/env bash
# Install the bundled Rust components without network access.
set -euo pipefail
umask 022

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
BUNDLE_ROOT="$(dirname -- "$SCRIPT_DIR")"
PACKAGES_DIR="$SCRIPT_DIR/packages"
VERSION_FILE="$BUNDLE_ROOT/VERSION"
RUST_VERSION_FILE="$BUNDLE_ROOT/RUST_VERSION"
RELEASE_VERSION_FILE="$BUNDLE_ROOT/RELEASE_VERSION"

PREFIX=""
CONFIGURE_PATH=1
INSTALL_DEPS=0
FORCE=0
RUN_DOCTOR=1
INTERACTIVE_MODE="auto"
INTERACTIVE=0
ORIGINAL_ARGS=$#

log() {
    printf '[rust-portable] %s\n' "$*"
}

warn() {
    printf '[rust-portable] WARNING: %s\n' "$*" >&2
}

die() {
    printf '[rust-portable] ERROR: %s\n' "$*" >&2
    exit 1
}

ask() {
    local prompt="$1"
    local default="$2"
    local answer
    printf '%s [%s]: ' "$prompt" "$default" >&2
    IFS= read -r answer || answer=""
    printf '%s' "${answer:-$default}"
}

ask_yes_no() {
    local prompt="$1"
    local default="$2"
    local hint answer
    case "$default" in
        y|Y) hint="Y/n" ;;
        *) hint="y/N" ;;
    esac
    printf '%s [%s]: ' "$prompt" "$hint" >&2
    IFS= read -r answer || answer=""
    answer="${answer:-$default}"
    case "$answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

run_interactive_setup() {
    local default_prefix=""
    local answer
    local missing=0
    local tool

    printf '\n' >&2
    printf 'Interactive installation setup\n' >&2
    printf 'Press Enter to use the value in brackets.\n\n' >&2

    if [ -z "$PREFIX" ]; then
        if [ "$(id -u)" -eq 0 ]; then
            default_prefix="/opt/rust-portable"
            printf 'Install type: system-level (running as root)\n' >&2
        else
            [ -n "${HOME:-}" ] || die "HOME is not set; use --prefix"
            printf 'Install type:\n' >&2
            printf '  1) user-level   (%s/.local/rust-portable) [recommended]\n' "$HOME" >&2
            printf '  2) system-level (/opt/rust-portable, needs root)\n' >&2
            printf 'Select [1]: ' >&2
            IFS= read -r answer || answer=""
            case "${answer:-1}" in
                1) default_prefix="$HOME/.local/rust-portable" ;;
                2) die "system-level install needs root. Run: sudo $SCRIPT_DIR/install.sh" ;;
                *) die "invalid selection: $answer" ;;
            esac
        fi
        PREFIX="$(ask "Install prefix" "$default_prefix")"
    fi

    if [ "$INSTALL_DEPS" -eq 0 ]; then
        for tool in gcc g++ make tar xz find; do
            if ! command -v "$tool" >/dev/null 2>&1; then
                missing=1
                break
            fi
        done
        if [ "$missing" -eq 1 ] \
            && ask_yes_no "Install missing system tools automatically" "y"; then
            INSTALL_DEPS=1
        fi
    fi

    if [ "$CONFIGURE_PATH" -eq 1 ]; then
        if ask_yes_no "Configure PATH for future shells" "y"; then
            CONFIGURE_PATH=1
        else
            CONFIGURE_PATH=0
        fi
    fi

    if [ "$RUN_DOCTOR" -eq 1 ]; then
        if ask_yes_no "Run the self-check after installation" "y"; then
            RUN_DOCTOR=1
        else
            RUN_DOCTOR=0
        fi
    fi

    printf '\n' >&2
}

usage() {
    cat <<'EOF'
Usage: linux/install.sh [options]

Install the bundled Rust toolchain. The installation is offline.

Options:
  --prefix DIR     Install to DIR. Default: /opt/rust-portable for root,
                   $HOME/.local/rust-portable for a normal user.
  --no-path        Do not change /etc/profile.d or user shell files.
  --install-deps   Install gcc, g++, make, tar, xz and findutils when missing.
  --force          Allow a non-empty prefix or a different installed version.
  --skip-doctor    Do not run the self-check after installation.
  --interactive    Ask for the install options. A terminal is required.
  --non-interactive
                   Do not ask for options. Use the options and defaults.
  -h, --help       Show this help.

When the script has no options and stdin is a terminal, it asks for the
install options. Press Enter to accept the recommended value.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --prefix)
            [ $# -ge 2 ] || die "--prefix needs a directory"
            PREFIX="$2"
            shift 2
            ;;
        --prefix=*)
            PREFIX="${1#*=}"
            shift
            ;;
        --no-path)
            CONFIGURE_PATH=0
            shift
            ;;
        --install-deps)
            INSTALL_DEPS=1
            shift
            ;;
        --force)
            FORCE=1
            shift
            ;;
        --skip-doctor)
            RUN_DOCTOR=0
            shift
            ;;
        --interactive)
            INTERACTIVE_MODE="yes"
            shift
            ;;
        --non-interactive)
            INTERACTIVE_MODE="no"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "unknown option: $1"
            ;;
    esac
done

if [ "$INTERACTIVE_MODE" = "auto" ]; then
    if [ "$ORIGINAL_ARGS" -eq 0 ] && [ -t 0 ]; then
        INTERACTIVE=1
    fi
elif [ "$INTERACTIVE_MODE" = "yes" ]; then
    [ -t 0 ] || die "--interactive needs a terminal"
    INTERACTIVE=1
fi

[ "$(uname -s)" = "Linux" ] || die "this installer supports Linux only"
HOST_MACHINE="$(uname -m)"
case "$HOST_MACHINE" in
    x86_64|amd64)
        RUST_TARGET="x86_64-unknown-linux-gnu"
        ;;
    aarch64|arm64)
        RUST_TARGET="aarch64-unknown-linux-gnu"
        ;;
    *)
        die "unsupported architecture: $HOST_MACHINE. Supported: x86_64, aarch64"
        ;;
esac

GLIBC_VERSION="$(getconf GNU_LIBC_VERSION 2>/dev/null | awk '{ print $2 }')"
if [ -n "$GLIBC_VERSION" ]; then
    OLDEST="$(printf '%s\n%s\n' "2.17" "$GLIBC_VERSION" | LC_ALL=C sort -V | head -n 1)"
    [ "$OLDEST" = "2.17" ] || die "glibc $GLIBC_VERSION is too old; Rust needs glibc 2.17 or newer"
else
    warn "cannot detect the glibc version; Rust needs glibc 2.17 or newer"
fi

read_versions_env() {
    local key="$1"
    local file="$BUNDLE_ROOT/versions.env"
    [ -f "$file" ] || return 0
    awk -F= -v key="$key" '
        /^[[:space:]]*#/ { next }
        /^[[:space:]]*$/ { next }
        {
            name = $1
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", name)
            if (name == key) {
                sub(/^[^=]*=/, "")
                gsub(/^[[:space:]]+|[[:space:]]+$/, "")
                print
                exit
            }
        }
    ' "$file"
}

if [ -f "$RUST_VERSION_FILE" ]; then
    RUST_VERSION="$(tr -d '[:space:]' < "$RUST_VERSION_FILE")"
elif [ -f "$VERSION_FILE" ]; then
    RUST_VERSION="$(tr -d '[:space:]' < "$VERSION_FILE")"
else
    RUST_VERSION="$(read_versions_env RUST_VERSION | tr -d '\r')"
    [ -n "$RUST_VERSION" ] || die "missing file: $RUST_VERSION_FILE"
fi
[[ "$RUST_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid RUST_VERSION: $RUST_VERSION"

if [ -f "$RELEASE_VERSION_FILE" ]; then
    RELEASE_VERSION="$(tr -d '[:space:]' < "$RELEASE_VERSION_FILE")"
else
    RELEASE_VERSION="$(read_versions_env RELEASE_VERSION | tr -d '\r')"
    [ -n "$RELEASE_VERSION" ] || RELEASE_VERSION="$RUST_VERSION"
fi
[[ "$RELEASE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-r[0-9]+)?$ ]] \
    || die "invalid RELEASE_VERSION: $RELEASE_VERSION"
case "$RELEASE_VERSION" in
    "$RUST_VERSION"|"$RUST_VERSION"-r[0-9]*) ;;
    *) die "RELEASE_VERSION $RELEASE_VERSION must start with RUST_VERSION $RUST_VERSION" ;;
esac

# Read the target from the package metadata, or from the component names.
BUNDLE_TARGET=""
if [ -f "$BUNDLE_ROOT/BUILD-INFO.txt" ]; then
    BUNDLE_TARGET="$(awk '/^Rust target:/ { print $3; exit }' "$BUNDLE_ROOT/BUILD-INFO.txt" | tr -d '\r')"
fi
if [ -z "$BUNDLE_TARGET" ] && [ -d "$PACKAGES_DIR" ]; then
    for package in "$PACKAGES_DIR"/*.tar.xz; do
        [ -f "$package" ] || continue
        case "$(basename -- "$package")" in
            *-x86_64-unknown-linux-gnu.tar.xz) BUNDLE_TARGET="x86_64-unknown-linux-gnu" ;;
            *-aarch64-unknown-linux-gnu.tar.xz) BUNDLE_TARGET="aarch64-unknown-linux-gnu" ;;
        esac
        [ -z "$BUNDLE_TARGET" ] || break
    done
fi
if [ -n "$BUNDLE_TARGET" ] && [ "$BUNDLE_TARGET" != "$RUST_TARGET" ]; then
    case "$RUST_TARGET" in
        *aarch64*) EXPECTED_ASSET="linux-arm64" ;;
        *) EXPECTED_ASSET="linux-x64" ;;
    esac
    die "this package is for $BUNDLE_TARGET, but this machine is $RUST_TARGET. Download the $EXPECTED_ASSET package."
fi

for file in env.sh doctor.sh uninstall.sh add-component.sh README.md; do
    [ -f "$SCRIPT_DIR/$file" ] || die "the package is incomplete: missing linux/$file"
done
[ -f "$BUNDLE_ROOT/shared/tests/smoke.c" ] || die "the package is incomplete: missing shared/tests/smoke.c"
[ -f "$PACKAGES_DIR/SHA256SUMS" ] || die "the package is incomplete: missing linux/packages/SHA256SUMS"
set -- "$PACKAGES_DIR"/*.tar.xz
[ -e "$1" ] || die "the package is incomplete: no component archives in linux/packages"
set --

if [ "$INTERACTIVE" -eq 1 ]; then
    run_interactive_setup
fi

PACKAGE_MANAGER=""
DEP_PACKAGES=()
DEP_UPDATE=0
if command -v dnf >/dev/null 2>&1; then
    PACKAGE_MANAGER="dnf"
    DEP_PACKAGES=(gcc gcc-c++ make tar xz findutils)
elif command -v yum >/dev/null 2>&1; then
    PACKAGE_MANAGER="yum"
    DEP_PACKAGES=(gcc gcc-c++ make tar xz findutils)
elif command -v apt-get >/dev/null 2>&1; then
    PACKAGE_MANAGER="apt-get"
    DEP_PACKAGES=(gcc g++ make tar xz-utils findutils)
    DEP_UPDATE=1
fi

package_hint() {
    case "$PACKAGE_MANAGER" in
        dnf|yum)
            printf 'sudo %s install -y %s' "$PACKAGE_MANAGER" "$*"
            ;;
        apt-get)
            printf 'sudo apt-get update && sudo apt-get install -y %s' "$*"
            ;;
        *)
            printf 'your package manager'
            ;;
    esac
}

run_as_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        die "run as root, or install the packages manually"
    fi
}

MISSING_DEPS=""
for tool in gcc g++ make tar xz find; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        MISSING_DEPS="${MISSING_DEPS:+$MISSING_DEPS }$tool"
    fi
done
if [ -n "$MISSING_DEPS" ]; then
    if [ "$INSTALL_DEPS" -eq 1 ]; then
        [ -n "$PACKAGE_MANAGER" ] \
            || die "cannot find dnf, yum or apt-get; install gcc, g++, make, tar, xz and find manually"
        log "Installing tools: ${DEP_PACKAGES[*]}"
        if [ "$DEP_UPDATE" -eq 1 ]; then
            run_as_root "$PACKAGE_MANAGER" update
        fi
        run_as_root env DEBIAN_FRONTEND=noninteractive \
            "$PACKAGE_MANAGER" install -y "${DEP_PACKAGES[@]}"
    else
        warn "missing tools: $MISSING_DEPS"
        if [ -n "$PACKAGE_MANAGER" ]; then
            warn "install them with: $(package_hint "${DEP_PACKAGES[@]}")"
        else
            warn "install gcc, g++, make, tar, xz and find with your package manager"
        fi
    fi
fi

for tool in tar xz sha256sum find; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        case "$PACKAGE_MANAGER" in
            apt-get) PACKAGE_HINT="coreutils tar xz-utils findutils" ;;
            dnf|yum) PACKAGE_HINT="coreutils tar xz findutils" ;;
            *) PACKAGE_HINT="coreutils, tar, xz and findutils" ;;
        esac
        if [ -n "$PACKAGE_MANAGER" ]; then
            die "missing required tool: $tool. Install it with: $(package_hint "$PACKAGE_HINT")"
        else
            die "missing required tool: $tool. Install $PACKAGE_HINT with your package manager"
        fi
    fi
done

if [ -z "$PREFIX" ]; then
    if [ "$(id -u)" -eq 0 ]; then
        PREFIX="/opt/rust-portable"
    else
        [ -n "${HOME:-}" ] || die "HOME is not set; use --prefix"
        PREFIX="$HOME/.local/rust-portable"
    fi
fi

case "$PREFIX" in
    "~") [ -n "${HOME:-}" ] || die "HOME is not set; use an absolute --prefix"
         PREFIX="$HOME" ;;
    "~/"*) [ -n "${HOME:-}" ] || die "HOME is not set; use an absolute --prefix"
           PREFIX="$HOME/${PREFIX#~/}" ;;
esac
case "$PREFIX" in
    /*) ;;
    *) die "--prefix must be an absolute path: $PREFIX" ;;
esac
case "$PREFIX" in
    *[[:space:]]*) die "the prefix must not contain spaces: $PREFIX" ;;
esac
while [ "${PREFIX%/}" != "$PREFIX" ]; do
    PREFIX="${PREFIX%/}"
done
[ -n "$PREFIX" ] || PREFIX="/"
[ "$PREFIX" != "/" ] || die "refusing to install to /"

HELPERS_DIR="$PREFIX/share/rust-portable"
RELEASE_MARKER="$HELPERS_DIR/RELEASE_VERSION"
LEGACY_MARKER="$HELPERS_DIR/VERSION"
INSTALLED_RELEASE_VERSION=""
if [ -f "$RELEASE_MARKER" ]; then
    INSTALLED_RELEASE_VERSION="$(tr -d '[:space:]' < "$RELEASE_MARKER")"
elif [ -f "$LEGACY_MARKER" ]; then
    INSTALLED_RELEASE_VERSION="$(tr -d '[:space:]' < "$LEGACY_MARKER")"
    if [ -f "$HELPERS_DIR/BUILD-INFO.txt" ]; then
        INSTALLED_REVISION="$(awk '/^Bundle revision:/ { print $3; exit }' \
            "$HELPERS_DIR/BUILD-INFO.txt" | tr -d '\r')"
        if [ -n "$INSTALLED_REVISION" ] && [ "$INSTALLED_REVISION" != "none" ]; then
            INSTALLED_RELEASE_VERSION="$INSTALLED_RELEASE_VERSION-$INSTALLED_REVISION"
        fi
    fi
fi

if [ -e "$PREFIX" ] && [ ! -d "$PREFIX" ]; then
    die "the prefix exists and is not a directory: $PREFIX"
fi
if [ -d "$PREFIX" ] && [ -n "$(ls -A "$PREFIX" 2>/dev/null)" ]; then
    if [ -z "$INSTALLED_RELEASE_VERSION" ] && [ "$FORCE" -ne 1 ]; then
        if [ "$INTERACTIVE" -eq 1 ] \
            && ask_yes_no "The prefix is not empty and is not a rust-portable installation. Continue" "n"; then
            FORCE=1
        else
            die "the prefix is not empty and is not a rust-portable installation: $PREFIX. Use --force or another --prefix."
        fi
    fi
    if [ -n "$INSTALLED_RELEASE_VERSION" ] \
        && [ "$INSTALLED_RELEASE_VERSION" != "$RELEASE_VERSION" ] \
        && [ "$FORCE" -ne 1 ]; then
        if [ "$INTERACTIVE" -eq 1 ] \
            && ask_yes_no "The prefix contains rust-portable $INSTALLED_RELEASE_VERSION. Replace it with $RELEASE_VERSION" "n"; then
            FORCE=1
        else
            die "the prefix contains rust-portable $INSTALLED_RELEASE_VERSION; use --force to replace it with $RELEASE_VERSION."
        fi
    fi
fi

PROBE="$PREFIX"
while [ ! -d "$PROBE" ]; do
    PROBE="$(dirname -- "$PROBE")"
done
AVAILABLE_KB="$(df -Pk "$PROBE" 2>/dev/null | awk 'NR == 2 { print $4 }')"
if [ -n "$AVAILABLE_KB" ] && [ "$AVAILABLE_KB" -lt 2097152 ]; then
    die "not enough free space in $PROBE; at least 2 GiB is required"
fi

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/rust-portable-install.XXXXXX")"
cleanup() {
    rm -rf "$TMP_DIR"
}
trap cleanup EXIT

log "Verifying component packages"
(
    cd "$PACKAGES_DIR"
    sha256sum -c SHA256SUMS >/dev/null
) || die "component checksum verification failed"

for package in "$PACKAGES_DIR"/*.tar.xz; do
    package_name="$(basename -- "$package")"
    awk -v name="$package_name" '$2 == name { found = 1 } END { exit(found ? 0 : 1) }' \
        "$PACKAGES_DIR/SHA256SUMS" \
        || die "package is not listed in SHA256SUMS: $package_name"
done

log "Installing Rust $RUST_VERSION ($RELEASE_VERSION) to $PREFIX"
mkdir -p "$PREFIX"

for package in "$PACKAGES_DIR"/*.tar.xz; do
    package_name="$(basename -- "$package" .tar.xz)"
    log "Installing component: $package_name"

    COMPONENT_TMP="$TMP_DIR/$package_name"
    mkdir -p "$COMPONENT_TMP"
    tar -xJf "$package" -C "$COMPONENT_TMP" || die "cannot extract $package"

    COMPONENT_DIR="$(find "$COMPONENT_TMP" -mindepth 1 -maxdepth 1 -type d -print -quit)"
    [ -n "$COMPONENT_DIR" ] || die "no component directory in $package"
    [ -f "$COMPONENT_DIR/install.sh" ] || die "no install.sh in $package"

    bash "$COMPONENT_DIR/install.sh" --prefix="$PREFIX" --disable-ldconfig \
        || die "component installation failed: $package_name"
    rm -rf "$COMPONENT_TMP"
done

log "Installing helper files"
mkdir -p "$HELPERS_DIR"
cp -f "$SCRIPT_DIR/env.sh" "$HELPERS_DIR/env.sh"
cp -f "$SCRIPT_DIR/doctor.sh" "$HELPERS_DIR/doctor.sh"
cp -f "$SCRIPT_DIR/uninstall.sh" "$HELPERS_DIR/uninstall.sh"
cp -f "$SCRIPT_DIR/add-component.sh" "$HELPERS_DIR/add-component.sh"
cp -f "$SCRIPT_DIR/README.md" "$HELPERS_DIR/README-linux.md"
printf '%s\n' "$RUST_VERSION" > "$HELPERS_DIR/VERSION"
printf '%s\n' "$RUST_VERSION" > "$HELPERS_DIR/RUST_VERSION"
printf '%s\n' "$RELEASE_VERSION" > "$HELPERS_DIR/RELEASE_VERSION"
for name in BUILD-INFO.txt README.md LICENSE CHANGELOG.md; do
    if [ -f "$BUNDLE_ROOT/$name" ]; then
        cp -f "$BUNDLE_ROOT/$name" "$HELPERS_DIR/$name"
    fi
done
rm -rf "$HELPERS_DIR/shared"
cp -R "$BUNDLE_ROOT/shared" "$HELPERS_DIR/shared"
chmod 755 "$HELPERS_DIR/env.sh" "$HELPERS_DIR/doctor.sh" \
    "$HELPERS_DIR/uninstall.sh" "$HELPERS_DIR/add-component.sh"

ACTUAL_VERSION="$("$PREFIX/bin/rustc" --version 2>/dev/null | awk '{ print $2 }')" \
    || die "cannot run $PREFIX/bin/rustc"
[ "$ACTUAL_VERSION" = "$RUST_VERSION" ] \
    || die "rustc reports $ACTUAL_VERSION, expected $RUST_VERSION"

remove_shell_block() {
    local file="$1"
    [ -f "$file" ] || return 0
    local temp_file
    temp_file="$(mktemp "${TMPDIR:-/tmp}/rust-portable-rc.XXXXXX")"
    awk '
        /^# >>> rust-portable >>>$/ { skip = 1; next }
        /^# <<< rust-portable <<<$/ { skip = 0; next }
        !skip { print }
    ' "$file" > "$temp_file"
    cat "$temp_file" > "$file"
    rm -f "$temp_file"
}

configure_user_shell() {
    local shell_name rc
    local -a shell_files=()
    [ -n "${HOME:-}" ] || die "HOME is not set; use --no-path"
    shell_name="$(basename -- "${SHELL:-/bin/bash}")"
    case "$shell_name" in
        zsh) shell_files=("$HOME/.zshrc") ;;
        bash) shell_files=("$HOME/.bashrc" "$HOME/.bash_profile") ;;
        *) shell_files=("$HOME/.profile") ;;
    esac

    for rc in "${shell_files[@]}"; do
        touch "$rc" || die "cannot write $rc"
        remove_shell_block "$rc"
        {
            printf '\n# >>> rust-portable >>>\n'
            printf 'if [ -r "%s" ]; then\n' "$HELPERS_DIR/env.sh"
            printf '    . "%s"\n' "$HELPERS_DIR/env.sh"
            printf 'fi\n'
            printf '# <<< rust-portable <<<\n'
        } >> "$rc"
        log "Updated $rc"
    done
}

if [ "$CONFIGURE_PATH" -eq 1 ]; then
    if [ "$(id -u)" -eq 0 ]; then
        PROFILE_FILE="/etc/profile.d/rust-portable.sh"
        if [ -f "$PROFILE_FILE" ] && ! grep -q "Generated by rust-portable" "$PROFILE_FILE"; then
            cp -f "$PROFILE_FILE" "$PROFILE_FILE.bak"
            warn "backed up the old $PROFILE_FILE to $PROFILE_FILE.bak"
        fi
        {
            printf '# Generated by rust-portable. Do not edit.\n'
            printf 'if [ -r "%s" ]; then\n' "$HELPERS_DIR/env.sh"
            printf '    . "%s"\n' "$HELPERS_DIR/env.sh"
            printf 'fi\n'
        } > "$PROFILE_FILE"
        chmod 644 "$PROFILE_FILE"
        log "Updated $PROFILE_FILE"
    else
        configure_user_shell
    fi
fi

echo
log "Rust $RUST_VERSION installed. Release $RELEASE_VERSION."
printf '  Prefix:   %s\n' "$PREFIX"
printf '  Release:  %s\n' "$RELEASE_VERSION"
printf '  Rust:     %s\n' "$RUST_VERSION"
printf '  Activate: . "%s"\n' "$HELPERS_DIR/env.sh"
printf '  Check:    "%s"\n' "$HELPERS_DIR/doctor.sh"

if [ "$RUN_DOCTOR" -eq 1 ]; then
    log "Running the self-check"
    bash "$HELPERS_DIR/doctor.sh"
fi

echo
log "Done. Open a new terminal, or source env.sh now."
