#!/usr/bin/env bash
# Build the Linux offline installer archive.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
RUST_VERSION=""
RELEASE_VERSION=""
REVISION=""
ARCH=""
OUTPUT_DIR="$REPO_ROOT/dist"
PACKAGES_DIR=""
TARGET_HOST=""
SKIP_DOCTOR=0
KEEP_STAGING=0

log() {
    printf '[build] %s\n' "$*"
}

warn() {
    printf '[build] WARNING: %s\n' "$*" >&2
}

die() {
    printf '[build] ERROR: %s\n' "$*" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Usage: scripts/build-linux.sh [options]

Build the Linux offline installer archive.

Options:
  --arch ARCH         Target architecture: x64 or arm64.
                      Default: the architecture of this machine.
  --output-dir DIR    Output directory. Default: dist
  --skip-doctor       Do not run the install and self-check test.
  --keep-staging      Keep the staging directory.
  -h, --help          Show this help.
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --arch)
            [ $# -ge 2 ] || die "--arch needs a value"
            ARCH="$2"
            shift 2
            ;;
        --arch=*)
            ARCH="${1#*=}"
            shift
            ;;
        --output-dir)
            [ $# -ge 2 ] || die "--output-dir needs a value"
            OUTPUT_DIR="$2"
            shift 2
            ;;
        --output-dir=*)
            OUTPUT_DIR="${1#*=}"
            shift
            ;;
        --skip-doctor)
            SKIP_DOCTOR=1
            shift
            ;;
        --keep-staging)
            KEEP_STAGING=1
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

read_version() {
    local key="$1"
    local file="$REPO_ROOT/versions.env"
    [ -f "$file" ] || die "missing version file: $file"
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

RUST_VERSION="$(read_version RUST_VERSION | tr -d '\r')"
RELEASE_VERSION="$(read_version RELEASE_VERSION | tr -d '\r')"
[ -n "$RUST_VERSION" ] || die "missing RUST_VERSION in versions.env"
[ -n "$RELEASE_VERSION" ] || die "missing RELEASE_VERSION in versions.env"
[[ "$RUST_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "invalid RUST_VERSION: $RUST_VERSION"
[[ "$RELEASE_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-r[0-9]+)?$ ]] || die "invalid RELEASE_VERSION: $RELEASE_VERSION"
case "$RELEASE_VERSION" in
    "$RUST_VERSION"|"$RUST_VERSION"-r[0-9]*) ;;
    *) die "RELEASE_VERSION $RELEASE_VERSION must start with RUST_VERSION $RUST_VERSION" ;;
esac
case "$RELEASE_VERSION" in
    *-r[0-9]*) REVISION="${RELEASE_VERSION##*-}" ;;
esac

if [ -z "$ARCH" ]; then
    case "$(uname -m)" in
        x86_64|amd64) ARCH="x64" ;;
        aarch64|arm64) ARCH="arm64" ;;
        *) die "cannot detect a supported architecture; use --arch x64 or --arch arm64" ;;
    esac
fi
case "$ARCH" in
    x64|amd64|x86_64)
        ARCH="x64"
        TARGET_HOST="x86_64-unknown-linux-gnu"
        ;;
    arm64|aarch64)
        ARCH="arm64"
        TARGET_HOST="aarch64-unknown-linux-gnu"
        ;;
    *)
        die "invalid arch: $ARCH. Use x64 or arm64."
        ;;
esac

ASSET_VERSION="$RELEASE_VERSION"

# The install self-check runs only when this machine can run the target binaries.
CAN_RUN_TESTS=0
HOST_TARGET=""
if [ "$(uname -s)" = "Linux" ]; then
    case "$(uname -m)" in
        x86_64|amd64) HOST_TARGET="x86_64-unknown-linux-gnu" ;;
        aarch64|arm64) HOST_TARGET="aarch64-unknown-linux-gnu" ;;
    esac
    if [ "$HOST_TARGET" = "$TARGET_HOST" ]; then
        CAN_RUN_TESTS=1
    fi
fi

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd -- "$OUTPUT_DIR" && pwd -P)"

if [ -z "$PACKAGES_DIR" ]; then
    PACKAGES_DIR="$REPO_ROOT/build/linux-packages/$RUST_VERSION/$ARCH"
    LEGACY_DIR="$REPO_ROOT/build/linux-packages/$RUST_VERSION"
    if [ ! -f "$PACKAGES_DIR/SHA256SUMS" ] && [ "$ARCH" = "x64" ] \
        && [ -f "$LEGACY_DIR/SHA256SUMS" ] \
        && [ -n "$(find "$LEGACY_DIR" -maxdepth 1 -name '*.tar.xz' -print -quit)" ]; then
        log "Using the legacy component directory: $LEGACY_DIR"
        PACKAGES_DIR="$LEGACY_DIR"
    fi
fi

REQUIRED=(
    "$REPO_ROOT/linux/install.sh"
    "$REPO_ROOT/linux/env.sh"
    "$REPO_ROOT/linux/doctor.sh"
    "$REPO_ROOT/linux/uninstall.sh"
    "$REPO_ROOT/linux/add-component.sh"
    "$REPO_ROOT/linux/README.md"
    "$REPO_ROOT/shared/tests/smoke.c"
)
for file in "${REQUIRED[@]}"; do
    [ -f "$file" ] || die "missing build input: $file"
done

if [ ! -f "$PACKAGES_DIR/SHA256SUMS" ] \
    || [ -z "$(find "$PACKAGES_DIR" -maxdepth 1 -name '*.tar.xz' -print -quit)" ]; then
    log "Component packages are missing; running prepare-linux.sh"
    bash "$REPO_ROOT/scripts/prepare-linux.sh" \
        --arch "$ARCH" --output-dir "$PACKAGES_DIR"
fi

STAGE_ROOT="$OUTPUT_DIR/_stage"
PACKAGE_ROOT="$STAGE_ROOT/rust-portable"
ASSET="$OUTPUT_DIR/rust-portable-v$ASSET_VERSION-linux-$ARCH.tar.gz"
SUMS_PATH="$OUTPUT_DIR/SHA256SUMS.linux-$ARCH"

sha256_of() {
    local file="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$file" | awk '{ print $1 }'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$file" | awk '{ print $1 }'
    else
        die "sha256sum or shasum is required"
    fi
}

log "Preparing staging directory for v$RELEASE_VERSION"
rm -rf "$STAGE_ROOT"
mkdir -p "$PACKAGE_ROOT"

cp -R "$REPO_ROOT/linux" "$PACKAGE_ROOT/linux"
rm -rf "$PACKAGE_ROOT/linux/packages"
mkdir -p "$PACKAGE_ROOT/linux/packages"
cp "$PACKAGES_DIR"/*.tar.xz "$PACKAGE_ROOT/linux/packages/"
cp "$PACKAGES_DIR/SHA256SUMS" "$PACKAGE_ROOT/linux/packages/SHA256SUMS"

cp -R "$REPO_ROOT/shared" "$PACKAGE_ROOT/shared"
for name in README.md LICENSE CHANGELOG.md; do
    if [ -f "$REPO_ROOT/$name" ]; then
        cp "$REPO_ROOT/$name" "$PACKAGE_ROOT/$name"
    fi
done

printf '%s\n' "$RUST_VERSION" > "$PACKAGE_ROOT/VERSION"
printf '%s\n' "$RUST_VERSION" > "$PACKAGE_ROOT/RUST_VERSION"
printf '%s\n' "$RELEASE_VERSION" > "$PACKAGE_ROOT/RELEASE_VERSION"

(
    cd "$PACKAGE_ROOT/linux/packages"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum -c SHA256SUMS >/dev/null
    else
        shasum -a 256 -c SHA256SUMS >/dev/null
    fi
) || die "component checksum verification failed"

for package in "$PACKAGE_ROOT"/linux/packages/*.tar.xz; do
    tar -tJf "$package" >/dev/null || die "invalid component archive: $package"
    case "$(basename -- "$package")" in
        *-x86_64-unknown-linux-gnu.tar.xz) PACKAGE_TARGET="x86_64-unknown-linux-gnu" ;;
        *-aarch64-unknown-linux-gnu.tar.xz) PACKAGE_TARGET="aarch64-unknown-linux-gnu" ;;
        *) PACKAGE_TARGET="" ;;
    esac
    if [ -n "$PACKAGE_TARGET" ] && [ "$PACKAGE_TARGET" != "$TARGET_HOST" ]; then
        die "component $(basename -- "$package") is for $PACKAGE_TARGET, expected $TARGET_HOST"
    fi
done

GIT_COMMIT="$(git -C "$REPO_ROOT" rev-parse --short HEAD 2>/dev/null || true)"
[ -n "$GIT_COMMIT" ] || GIT_COMMIT="unknown"
BUILT_AT="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
BUILDER="$(uname -srm)"
BUILD_GCC="$(gcc --version 2>/dev/null | head -n 1 || true)"
[ -n "$BUILD_GCC" ] || BUILD_GCC="unavailable"
BUILD_GLIBC="$(getconf GNU_LIBC_VERSION 2>/dev/null || true)"
[ -n "$BUILD_GLIBC" ] || BUILD_GLIBC="unavailable"
COMPONENT_LIST="$(cd "$PACKAGE_ROOT/linux/packages" && ls -1 ./*.tar.xz | sed 's|^\./||')"

{
    printf 'rust-portable %s\n' "$ASSET_VERSION"
    printf 'Platform: linux-%s\n' "$ARCH"
    printf 'Rust version: %s\n' "$RUST_VERSION"
    printf 'Release version: %s\n' "$RELEASE_VERSION"
    printf 'Bundle revision: %s\n' "${REVISION:-none}"
    printf 'Built (UTC): %s\n' "$BUILT_AT"
    printf 'Git commit: %s\n' "$GIT_COMMIT"
    printf 'Rust target: %s\n' "$TARGET_HOST"
    printf 'Builder: %s\n' "$BUILDER"
    printf 'Build GCC: %s\n' "$BUILD_GCC"
    printf 'Build glibc: %s\n' "$BUILD_GLIBC"
    printf '\nBundled components:\n'
    printf '%s\n' "$COMPONENT_LIST"
} > "$PACKAGE_ROOT/BUILD-INFO.txt"

TEST_ROOT=""
cleanup() {
    if [ -n "$TEST_ROOT" ] && [ -d "$TEST_ROOT" ]; then
        rm -rf "$TEST_ROOT"
    fi
}
trap cleanup EXIT

if [ "$SKIP_DOCTOR" -eq 0 ] && [ "$CAN_RUN_TESTS" -eq 0 ]; then
    warn "this machine ($(uname -s)/$(uname -m)) cannot run $TARGET_HOST binaries; skipping the install test"
    SKIP_DOCTOR=1
fi

if [ "$SKIP_DOCTOR" -eq 0 ]; then
    log "Testing the staged installation"
    TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/rust-portable-build.XXXXXX")"
    bash "$PACKAGE_ROOT/linux/install.sh" \
        --prefix "$TEST_ROOT/prefix" --no-path --skip-doctor
    bash "$TEST_ROOT/prefix/share/rust-portable/doctor.sh"

    log "Running the example project"
    (
        export PATH="$TEST_ROOT/prefix/bin:$PATH"
        export CARGO_HOME="$TEST_ROOT/cargo-home"
        export CARGO_NET_OFFLINE=true
        cargo run --quiet --manifest-path \
            "$TEST_ROOT/prefix/share/rust-portable/shared/examples/hello/Cargo.toml"
    )
fi

log "Creating the Linux installer archive"
rm -f "$ASSET"
TAR_VERSION="$(tar --version 2>/dev/null | head -n 1 || true)"
case "$TAR_VERSION" in
    *GNU*) GNU_TAR=1 ;;
    *) GNU_TAR=0 ;;
esac
if [ "$GNU_TAR" -eq 1 ]; then
    tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner \
        -C "$STAGE_ROOT" -cf - rust-portable | gzip -9 -n > "$ASSET"
else
    tar -C "$STAGE_ROOT" -cf - rust-portable | gzip -9 -n > "$ASSET"
fi
[ -s "$ASSET" ] || die "the archive is empty"
tar -tzf "$ASSET" >/dev/null || die "the archive is invalid"

HASH="$(sha256_of "$ASSET")"
printf '%s  %s\n' "$HASH" "rust-portable-v$ASSET_VERSION-linux-$ARCH.tar.gz" > "$SUMS_PATH"
SIZE_BYTES="$(wc -c < "$ASSET" | tr -d '[:space:]')"
SIZE_MIB="$(awk -v bytes="$SIZE_BYTES" 'BEGIN { printf "%.1f", bytes / 1048576 }')"

if [ "$KEEP_STAGING" -eq 0 ]; then
    rm -rf "$STAGE_ROOT"
fi

log "Linux package created."
printf '  Release : %s\n' "$RELEASE_VERSION"
printf '  Rust    : %s\n' "$RUST_VERSION"
if [ -n "$REVISION" ]; then
    printf '  Revision: %s\n' "$REVISION"
fi
printf '  Arch    : %s (%s)\n' "$ARCH" "$TARGET_HOST"
printf '  Asset   : %s\n' "$ASSET"
printf '  Size    : %s MiB\n' "$SIZE_MIB"
printf '  SHA256  : %s\n' "$HASH"
printf '  Sums    : %s\n' "$SUMS_PATH"
