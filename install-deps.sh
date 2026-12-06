#!/usr/bin/env bash
# Install build/runtime dependencies for LXPanel.
# Supports Debian/Ubuntu/Raspbian, Fedora/RHEL, openSUSE, and Arch.

set -euo pipefail

# --- dependency lists -------------------------------------------------------

# Build dependencies required by ./configure
# Debian trixie: configure.ac defaults to GTK3 (libgtk-3-dev, libfm-gtk3-dev,
# libwnck-3-dev, keybinder-3.0). Use --enable-gtk3=no for GTK2 builds.
DEB_BUILD_PKGS=(
    build-essential
    libtool pkg-config intltool
    libx11-dev libglib2.0-dev libgtk-3-dev
    libfm-gtk3-dev libwnck-3-dev libkeybinder-3.0-dev
)
DEB_OPT_PKGS=(
    libmenu-cache-dev libasound2-dev libiw-dev
    libxml2-dev libcurl4-openssl-dev
)
# Runtime deps; 'libfm-gtk3-*' glob matches the
# versioned shared-lib package (e.g. libfm-gtk3-4t64) and its data package.
DEB_RUNTIME_PKGS=(libmenu-cache-bin 'libfm-gtk3-*' lxmenu-data)

FEDORA_BUILD_PKGS=(
    gcc make libtool pkgconfig intltool
    libX11-devel glib2-devel gtk3-devel
    libfm-devel libfm-gtk-devel libwnck3-devel keybinder3-devel
)
FEDORA_OPT_PKGS=(
    libmenu-cache-devel alsa-lib-devel wireless-tools-devel
    libxml2-devel libcurl-devel
)
FEDORA_RUNTIME_PKGS=(menu-cache libfm-gtk lxmenu-data)

SUSE_BUILD_PKGS=(
    gcc-c++ make libtool pkg-config intltool
    libX11-devel glib2-devel gtk3-devel
    libfm-devel libfm-gtk3-devel libwnck-devel keybinder-devel
)
SUSE_OPT_PKGS=(
    libmenu-cache-devel alsa-devel wireless-tools-devel
    libxml2-devel libcurl-devel
)
SUSE_RUNTIME_PKGS=(menu-cache libfm-gtk3 lxmenu-data)

ARCH_BUILD_PKGS=(
    base-devel libtool pkg-config intltool
    libx11 glib2 gtk3 libfm libfm-gtk3 libwnck3 libkeybinder3
)
ARCH_OPT_PKGS=(
    libmenu-cache alsa-lib iw libxml2 libcurl
)
ARCH_RUNTIME_PKGS=(menu-cache libfm-gtk3 lxmenu-data)

# --- helpers -----------------------------------------------------------------

# Run a command as root: directly if already root, via sudo if available.
run_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        echo "error: root privileges required (no sudo found); re-run as root" >&2
        exit 1
    fi
}

# --- distro detection -------------------------------------------------------

detect_distro() {
    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        case "${ID:-}" in
            debian|ubuntu|linuxmint|pop|elementary|zorin|neon|kali| \
            raspbian|raspberrypi|deepin|devuan|tails) echo deb ;;
            fedora|rhel|centos*|rocky|almalinux|ol|nobara|amzn) echo fedora ;;
            opensuse*|sles|sled|suse*) echo suse ;;
            arch|archarm|manjaro|endeavouros|garuda|arco|cachyos|artix) echo arch ;;
            *)
                # Fall back to ID_LIKE (e.g. derivatives that don't match above)
                case " ${ID_LIKE:-} " in
                    *debian*|*ubuntu*) echo deb ;;
                    *fedora*|*rhel*|*centos*) echo fedora ;;
                    *suse*|*opensuse*) echo suse ;;
                    *arch*) echo arch ;;
                    *) echo "unknown:${ID:-unidentified}" ;;
                esac
                ;;
        esac
    elif [ -f /etc/debian_version ]; then
        echo deb
    elif [ -f /etc/redhat-release ] || [ -f /etc/fedora-release ]; then
        echo fedora
    elif [ -f /etc/SuSE-release ] || [ -f /etc/os-release ]; then
        echo suse
    elif [ -f /etc/arch-release ]; then
        echo arch
    else
        echo "unknown:unidentified"
    fi
}

usage() {
    cat <<'EOF'
Usage: install-deps.sh [--runtime-only|--optional] [--yes]

  --runtime-only   install only runtime deps (menu-cache, libfm-gtk, lxmenu-data)
  --optional       install only the optional plugin dependencies
  --yes            skip confirmation prompt
EOF
}

install_deb() {
    local pkgs=("${DEB_BUILD_PKGS[@]}")
    if [ "$RUNTIME_ONLY" = 1 ]; then pkgs=("${DEB_RUNTIME_PKGS[@]}"); fi
    if [ "$OPTIONAL_ONLY" = 1 ]; then pkgs=("${DEB_OPT_PKGS[@]}"); fi

    # Ubuntu keeps lxpanel deps in 'universe'; warn if it looks disabled.
    case "${DISTRO_ID:-}" in
        ubuntu*|linuxmint*|pop*|zorin*|neon*|elementary*|kali*)
            if ! grep -rqs "universe" /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null; then
                echo "warning: 'universe' repo may be disabled; some packages may not be found." >&2
                echo "         enable it with: sudo add-apt-repository universe" >&2
            fi
            ;;
    esac

    run_root env DEBIAN_FRONTEND=noninteractive apt-get update
    run_root env DEBIAN_FRONTEND=noninteractive apt-get install -y "${pkgs[@]}"
}

install_fedora() {
    local pkgs=("${FEDORA_BUILD_PKGS[@]}")
    if [ "$RUNTIME_ONLY" = 1 ]; then pkgs=("${FEDORA_RUNTIME_PKGS[@]}"); fi
    if [ "$OPTIONAL_ONLY" = 1 ]; then pkgs=("${FEDORA_OPT_PKGS[@]}"); fi
    local cmd="dnf"
    command -v dnf >/dev/null 2>&1 || cmd="yum"
    run_root "$cmd" install -y "${pkgs[@]}"
}

install_suse() {
    local pkgs=("${SUSE_BUILD_PKGS[@]}")
    if [ "$RUNTIME_ONLY" = 1 ]; then pkgs=("${SUSE_RUNTIME_PKGS[@]}"); fi
    if [ "$OPTIONAL_ONLY" = 1 ]; then pkgs=("${SUSE_OPT_PKGS[@]}"); fi
    run_root zypper --non-interactive install "${pkgs[@]}"
}

install_arch() {
    local pkgs=("${ARCH_BUILD_PKGS[@]}")
    if [ "$RUNTIME_ONLY" = 1 ]; then pkgs=("${ARCH_RUNTIME_PKGS[@]}"); fi
    if [ "$OPTIONAL_ONLY" = 1 ]; then pkgs=("${ARCH_OPT_PKGS[@]}"); fi
    if command -v pacman >/dev/null 2>&1; then
        run_root pacman -S --needed --noconfirm "${pkgs[@]}"
    elif command -v yay >/dev/null 2>&1; then
        yay -S --needed --noconfirm "${pkgs[@]}"
    elif command -v paru >/dev/null 2>&1; then
        paru -S --needed --noconfirm "${pkgs[@]}"
    else
        echo "error: no Arch package manager found (pacman/yay/paru)" >&2
        exit 1
    fi
}

# --- main -------------------------------------------------------------------

RUNTIME_ONLY=0
OPTIONAL_ONLY=0
ASSUME_YES=0

for arg in "$@"; do
    case "$arg" in
        --runtime-only) RUNTIME_ONLY=1 ;;
        --optional)     OPTIONAL_ONLY=1 ;;
        --yes|-y)       ASSUME_YES=1 ;;
        -h|--help)      usage; exit 0 ;;
        *)              echo "unknown option: $arg" >&2; usage >&2; exit 1 ;;
    esac
done

DISTRO="$(detect_distro)"
DISTRO_NAME="${DISTRO%%:*}"
DISTRO_ID="${DISTRO#*:}"

case "$DISTRO_NAME" in
    deb)     FAMILY=deb ;;
    fedora)  FAMILY=fedora ;;
    suse)    FAMILY=suse ;;
    arch)    FAMILY=arch ;;
    *)
        echo "error: unsupported distribution '$DISTRO_ID'" >&2
        echo "Supported: Debian/Ubuntu/Raspbian, Fedora/RHEL, openSUSE, Arch." >&2
        exit 1
        ;;
esac

echo "Detected distro: $DISTRO_ID (family: $FAMILY)"

if [ "$ASSUME_YES" != 1 ]; then
    echo
    read -r -p "Proceed with installation? [Y/n] " reply
    case "${reply:-Y}" in
        [yY]*|"") ;;
        *) echo "Aborted."; exit 0 ;;
    esac
fi

"install_$FAMILY"

echo
echo "Done. You can now run:"
echo "  ./autogen.sh && ./configure && make"
