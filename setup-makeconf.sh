#!/bin/bash
# setup-makeconf.sh
# Builds /etc/portage/make.conf for leathdav's gaming rig
# Hardware: 9800X3D | 7800 XT | X870 Taichi Lite
# Run as root from a booted Gentoo install or a Gentoo install environment (e.g. live USB with target mounted at /mnt/gentoo)

set -euo pipefail

# ── colours ───────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GRN='\033[0;32m'; YLW='\033[0;33m'
CYN='\033[0;36m'; RST='\033[0m'; BLD='\033[1m'

info() { echo -e "${CYN}[INFO]${RST}  $*"; }
ok()   { echo -e "${GRN}[OK]${RST}    $*"; }
warn() { echo -e "${YLW}[WARN]${RST}  $*"; }
die()  { echo -e "${RED}[FAIL]${RST}  $*" >&2; exit 1; }

# ── root check ────────────────────────────────────────────────────────────────
[[ $EUID -ne 0 ]] && die "Run this script as root."

# ── detect environment (install env vs booted system) ─────────────────────────
if [[ -d /mnt/gentoo/etc/portage ]]; then
    ROOT_PREFIX="/mnt/gentoo"
    info "Detected install environment — targeting /mnt/gentoo"
elif [[ -d /etc/portage ]]; then
    ROOT_PREFIX=""
    info "Running on booted Gentoo system"
else
    die "Neither /mnt/gentoo/etc/portage nor /etc/portage found — is this a Gentoo system?"
fi
command -v emerge &>/dev/null || die "emerge not found — is this a Gentoo system?"

# ── backup existing make.conf ─────────────────────────────────────────────────
CONF="${ROOT_PREFIX}/etc/portage/make.conf"
if [[ -f "$CONF" ]]; then
    BACKUP="${CONF}.bak.$(date +%Y%m%d-%H%M%S)"
    warn "Existing make.conf found — backing up to ${BACKUP}"
    cp -- "$CONF" "$BACKUP" || die "Could not write backup to ${BACKUP}"
    ok "Backup written: ${BACKUP}"
fi

# ── write make.conf ───────────────────────────────────────────────────────────
info "Writing ${CONF}..."

# Use a heredoc so the file is written in one atomic operation.
# CPU_FLAGS_X86 is left as a placeholder — filled in later by cpuid2cpuflags.
cat > "$CONF" << 'EOF'
# /etc/portage/make.conf
# leathdav gaming rig — 9800X3D | 7800 XT | X870 Taichi Lite

# ── compiler ──────────────────────────────────────────────────────────────────
CHOST="x86_64-pc-linux-gnu"
CFLAGS="-march=znver4 -O2 -pipe"
CXXFLAGS="${CFLAGS}"

# ── build jobs — 9800X3D: 8 cores / 16 threads ───────────────────────────────
MAKEOPTS="-j16 -l16"

# Keep system responsive during long compiles
PORTAGE_NICENESS=15
PORTAGE_IONICE_CLASS=3

# ── USE flags ─────────────────────────────────────────────────────────────────
USE="X wayland vulkan opengl alsa pipewire dbus udev -kde -gnome -bluetooth -cups -doc -test"

# ── multilib — required for Steam and Proton ──────────────────────────────────
ABI_X86="64 32"

# ── keywords and licenses ─────────────────────────────────────────────────────
ACCEPT_KEYWORDS="amd64"
ACCEPT_LICENSE="*"

# ── GPU — AMDGPU open driver for 7800 XT ─────────────────────────────────────
VIDEO_CARDS="amdgpu radeonsi"

# ── input ─────────────────────────────────────────────────────────────────────
INPUT_DEVICES="libinput"

# ── portage behaviour ─────────────────────────────────────────────────────────
# --ask is intentionally omitted here so emerge calls in scripts are not
# interactive. Pass --ask manually when running emerge yourself.
EMERGE_DEFAULT_OPTS="--verbose --jobs=4"
FEATURES="parallel-fetch candy"

# ── mirrors ───────────────────────────────────────────────────────────────────
GENTOO_MIRRORS="https://mirrors.kernel.org/gentoo"

# ── CPU instruction flags — appended below by cpuid2cpuflags ─────────────────
EOF

ok "Base make.conf written."

# ── install cpuid2cpuflags ────────────────────────────────────────────────────
info "Installing app-portage/cpuid2cpuflags..."

# Run emerge with output visible — if it fails, the user sees why.
# --ask=n suppresses the confirmation prompt only.
if ! emerge --ask=n app-portage/cpuid2cpuflags; then
    die "emerge cpuid2cpuflags failed — check output above."
fi

ok "cpuid2cpuflags installed."

# ── detect CPU flags and append ───────────────────────────────────────────────
info "Reading CPU flags from hardware..."

CPU_FLAGS_RAW="$(cpuid2cpuflags)" || die "cpuid2cpuflags exited with an error."

[[ -z "$CPU_FLAGS_RAW" ]] && die "cpuid2cpuflags returned empty output."

# cpuid2cpuflags outputs "CPU_FLAGS_X86: flag1 flag2 ..."
# make.conf needs       CPU_FLAGS_X86="flag1 flag2 ..."
if [[ "$CPU_FLAGS_RAW" == CPU_FLAGS_X86:* ]]; then
    # Convert colon format → make.conf assignment format
    flags="${CPU_FLAGS_RAW#CPU_FLAGS_X86: }"
    CPU_FLAGS="CPU_FLAGS_X86=\"${flags}\""
elif [[ "$CPU_FLAGS_RAW" == CPU_FLAGS_X86=* ]]; then
    CPU_FLAGS="$CPU_FLAGS_RAW"
else
    die "Unexpected cpuid2cpuflags output format: ${CPU_FLAGS_RAW}"
fi

echo "$CPU_FLAGS" >> "$CONF"
ok "Appended: ${CPU_FLAGS}"

# ── print result ──────────────────────────────────────────────────────────────
echo ""
echo -e "${BLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
echo -e "${BLD}  Final ${CONF}${RST}"
echo -e "${BLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
cat "$CONF"
echo -e "${BLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RST}"
echo ""
ok "make.conf is ready."
info "Next steps:"
echo "    emerge --sync"
echo "    emerge -avuDN @world"
