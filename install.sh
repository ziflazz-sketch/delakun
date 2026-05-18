#!/bin/bash
# ============================================================
#  ZIVPN - Installer Auto Hapus Akun Expired
#  Repo   : https://github.com/ziflazz-sketch/delakun
#  Support: Ubuntu 16/18/20/22/24 | Debian 9/10/11/12
#
#  Install dengan satu perintah:
#  bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh)
# ============================================================

REPO_RAW="https://raw.githubusercontent.com/ziflazz-sketch/delakun/main"
SCRIPT_PATH="/usr/local/bin/zivpn_auto_expired.sh"
LOG_FILE="/var/log/zivpn_auto_expired.log"
CRON_TAG="zivpn-auto-expired"
CRON_TIME="* * * * *"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# ── Banner ────────────────────────────────────────────────────
banner() {
    clear
    echo -e "${BOLD}${CYAN}"
    echo "  ╔══════════════════════════════════════════════╗"
    echo "  ║                                              ║"
    echo "  ║    ZIVPN - Auto Hapus Akun Expired           ║"
    echo "  ║    github.com/ziflazz-sketch/delakun         ║"
    echo "  ║                                              ║"
    echo "  ╚══════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# ── Cek root ──────────────────────────────────────────────────
check_root() {
    if [ "$EUID" -ne 0 ]; then
        echo -e "${RED}[ERROR] Harus dijalankan sebagai root.${NC}"
        echo -e "Gunakan: ${CYAN}sudo bash install.sh${NC}"
        exit 1
    fi
}

# ── Deteksi OS ────────────────────────────────────────────────
OS_NAME=""
OS_VERSION=""
OS_CODENAME=""
PKG_MANAGER=""

detect_os() {
    if [ -f /etc/os-release ]; then
        # shellcheck disable=SC1091
        . /etc/os-release
        OS_NAME="${ID}"
        OS_VERSION="${VERSION_ID:-}"
        OS_CODENAME="${VERSION_CODENAME:-${UBUNTU_CODENAME:-unknown}}"
    elif [ -f /etc/lsb-release ]; then
        . /etc/lsb-release
        OS_NAME=$(echo "${DISTRIB_ID}" | tr '[:upper:]' '[:lower:]')
        OS_VERSION="${DISTRIB_RELEASE:-}"
        OS_CODENAME="${DISTRIB_CODENAME:-unknown}"
    elif [ -f /etc/debian_version ]; then
        OS_NAME="debian"
        OS_VERSION=$(cat /etc/debian_version)
        OS_CODENAME="unknown"
    else
        echo -e "${RED}[ERROR] OS tidak dikenali. Hanya support Ubuntu & Debian.${NC}"
        exit 1
    fi

    case "$OS_NAME" in
        ubuntu|debian|raspbian|linuxmint|kali|pop)
            # Semua turunan Debian/Ubuntu menggunakan apt-get
            PKG_MANAGER="apt-get"
            ;;
        *)
            echo -e "${RED}[ERROR] OS '${OS_NAME}' tidak didukung.${NC}"
            echo -e "${YELLOW}Didukung: Ubuntu, Debian, dan turunannya.${NC}"
            exit 1
            ;;
    esac

    # Tampilkan info OS
    local os_display
    os_display=$(echo "$OS_NAME" | sed 's/\b\(.\)/\u\1/g')
    echo -e "${GREEN}[✓] OS terdeteksi  :${NC} ${os_display} ${OS_VERSION} (${OS_CODENAME})"
    echo -e "${GREEN}[✓] Package manager:${NC} ${PKG_MANAGER}"
}

# ── Cek versi minimum ─────────────────────────────────────────
check_os_version() {
    local major
    major=$(echo "$OS_VERSION" | cut -d. -f1 | tr -d '[:alpha:]')

    case "$OS_NAME" in
        ubuntu)
            if [ -n "$major" ] && [ "$major" -lt 16 ] 2>/dev/null; then
                echo -e "${YELLOW}[WARN] Ubuntu ${OS_VERSION} sangat lama. Disarankan 18.04+.${NC}"
            else
                echo -e "${GREEN}[✓] Ubuntu ${OS_VERSION} — didukung penuh${NC}"
            fi
            ;;
        debian|raspbian)
            if [ -n "$major" ] && [ "$major" -lt 9 ] 2>/dev/null; then
                echo -e "${YELLOW}[WARN] Debian ${OS_VERSION} sangat lama. Disarankan Debian 9+.${NC}"
            else
                echo -e "${GREEN}[✓] Debian/turunan ${OS_VERSION} — didukung penuh${NC}"
            fi
            ;;
        *)
            echo -e "${GREEN}[✓] Turunan Debian/Ubuntu — kompatibel${NC}"
            ;;
    esac
}

# ── Cek & install dependensi ───────────────────────────────────
check_deps() {
    echo ""
    echo -e "${CYAN}[*] Mengecek dependensi...${NC}"

    # Update repo (silent, abaikan error)
    $PKG_MANAGER update -qq -y 2>/dev/null || true

    local missing=()

    command -v curl   &>/dev/null || missing+=("curl")
    command -v jq     &>/dev/null || missing+=("jq")
    command -v flock  &>/dev/null || missing+=("util-linux")
    command -v crontab &>/dev/null || missing+=("cron")

    if [ ${#missing[@]} -gt 0 ]; then
        echo -e "${YELLOW}[INFO] Menginstall: ${missing[*]}${NC}"
        if ! $PKG_MANAGER install -y -qq "${missing[@]}"; then
            echo -e "${RED}[ERROR] Gagal install: ${missing[*]}${NC}"
            echo -e "${YELLOW}Coba jalankan manual: apt-get install -y ${missing[*]}${NC}"
            exit 1
        fi
    fi

    # Pastikan cron service berjalan
    if command -v systemctl &>/dev/null; then
        # Nama service cron berbeda di Ubuntu vs Debian minimal
        for svc in cron crond; do
            if systemctl list-unit-files "${svc}.service" &>/dev/null; then
                systemctl enable "$svc" 2>/dev/null || true
                systemctl start  "$svc" 2>/dev/null || true
                break
            fi
        done
    elif command -v service &>/dev/null; then
        service cron start 2>/dev/null || service crond start 2>/dev/null || true
    fi

    echo -e "${GREEN}[✓] Semua dependensi terpenuhi${NC}"
}

# ── Download script utama ──────────────────────────────────────
download_script() {
    echo ""
    echo -e "${CYAN}[*] Mendownload script dari GitHub...${NC}"

    if curl -fsSL "${REPO_RAW}/zivpn_auto_expired.sh" -o "$SCRIPT_PATH"; then
        chmod +x "$SCRIPT_PATH"
        echo -e "${GREEN}[✓] Script disimpan: ${SCRIPT_PATH}${NC}"
    else
        echo -e "${RED}[ERROR] Gagal download!${NC}"
        echo -e "URL: ${REPO_RAW}/zivpn_auto_expired.sh"
        echo -e "${YELLOW}Cek koneksi internet dan pastikan repo GitHub sudah ada.${NC}"
        exit 1
    fi
}

# ── Buat log file ──────────────────────────────────────────────
setup_log() {
    touch "$LOG_FILE"
    chmod 644 "$LOG_FILE"
    echo -e "${GREEN}[✓] Log file  : ${LOG_FILE}${NC}"
}

# ── Pilih interval cron ────────────────────────────────────────
choose_interval() {
    echo ""
    echo -e "${BOLD}Pilih interval pengecekan otomatis:${NC}"
    echo "  1) Setiap menit     (* * * * *)     ← paling cepat (default)"
    echo "  2) Setiap 5 menit   (*/5 * * * *)"
    echo "  3) Setiap 15 menit  (*/15 * * * *)"
    echo "  4) Setiap jam       (0 * * * *)"
    echo ""
    read -rp "Pilih [1-4] (Enter = default tiap menit): " choice

    case "$choice" in
        2) CRON_TIME="*/5 * * * *"  ;;
        3) CRON_TIME="*/15 * * * *" ;;
        4) CRON_TIME="0 * * * *"    ;;
        *) CRON_TIME="* * * * *"    ;;
    esac
}

# ── Daftarkan ke crontab ───────────────────────────────────────
setup_cron() {
    echo ""
    echo -e "${CYAN}[*] Mendaftarkan ke crontab...${NC}"

    # Hapus entri lama
    crontab -l 2>/dev/null | grep -v "$CRON_TAG" | crontab -

    # Tambah entri baru
    (
        crontab -l 2>/dev/null
        echo "${CRON_TIME} bash ${SCRIPT_PATH} --run >> ${LOG_FILE} 2>&1 # ${CRON_TAG}"
    ) | crontab -

    echo -e "${GREEN}[✓] Cron job aktif: ${CRON_TIME}${NC}"

    # Verifikasi
    echo -e "${CYAN}Crontab sekarang:${NC}"
    crontab -l | grep "$CRON_TAG"
}

# ── Ringkasan setelah install ──────────────────────────────────
show_summary() {
    local os_display
    os_display=$(echo "$OS_NAME" | sed 's/\b\(.\)/\u\1/g')

    echo ""
    echo -e "${BOLD}${GREEN}╔══════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}${GREEN}║         ✓  Instalasi Selesai!                ║${NC}"
    echo -e "${BOLD}${GREEN}╚══════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  OS      : ${CYAN}${os_display} ${OS_VERSION} (${OS_CODENAME})${NC}"
    echo -e "  Script  : ${CYAN}${SCRIPT_PATH}${NC}"
    echo -e "  Log     : ${CYAN}${LOG_FILE}${NC}"
    echo -e "  Interval: ${CYAN}${CRON_TIME}${NC}"
    echo ""
    echo -e "${BOLD}Perintah berguna:${NC}"
    echo -e "  ${CYAN}sudo bash ${SCRIPT_PATH} --status${NC}   → lihat status & ringkasan akun"
    echo -e "  ${CYAN}sudo bash ${SCRIPT_PATH} --run${NC}      → cek & hapus expired sekarang"
    echo -e "  ${CYAN}sudo bash ${SCRIPT_PATH} --log${NC}      → lihat log terakhir"
    echo ""
    echo -e "${BOLD}Update ke versi terbaru:${NC}"
    echo -e "  ${CYAN}bash <(curl -sL ${REPO_RAW}/install.sh) --update${NC}"
    echo ""
    echo -e "${BOLD}Uninstall:${NC}"
    echo -e "  ${CYAN}bash <(curl -sL ${REPO_RAW}/install.sh) --uninstall${NC}"
    echo ""
}

# ── Uninstall ──────────────────────────────────────────────────
uninstall() {
    banner
    check_root
    echo -e "${YELLOW}[INFO] Menghapus zivpn_auto_expired dari sistem...${NC}"

    crontab -l 2>/dev/null | grep -v "$CRON_TAG" | crontab -
    rm -f "$SCRIPT_PATH"

    echo -e "${GREEN}[✓] Cron dihapus.${NC}"
    echo -e "${GREEN}[✓] Script dihapus.${NC}"
    echo -e "${YELLOW}Log masih ada di: ${LOG_FILE}${NC}"
    echo -e "Hapus log manual: ${CYAN}rm -f ${LOG_FILE}${NC}"
    echo ""
}

# ── Update ─────────────────────────────────────────────────────
update_script() {
    banner
    check_root
    detect_os
    echo ""
    echo -e "${CYAN}[*] Update script dari GitHub...${NC}"

    if curl -fsSL "${REPO_RAW}/zivpn_auto_expired.sh" -o "$SCRIPT_PATH"; then
        chmod +x "$SCRIPT_PATH"
        echo -e "${GREEN}[✓] Script berhasil diupdate ke versi terbaru!${NC}"
        echo -e "    ${SCRIPT_PATH}"
    else
        echo -e "${RED}[ERROR] Gagal update. Cek koneksi internet.${NC}"
        exit 1
    fi
}

# ── Entry point ────────────────────────────────────────────────
main() {
    case "${1:-}" in
        --uninstall)
            uninstall
            ;;
        --update)
            update_script
            ;;
        --help|-h)
            echo ""
            echo -e "${BOLD}Penggunaan:${NC}"
            echo "  bash install.sh             # Install interaktif"
            echo "  bash install.sh --update    # Update script ke versi terbaru"
            echo "  bash install.sh --uninstall # Hapus dari sistem"
            echo ""
            ;;
        *)
            banner
            check_root
            detect_os
            check_os_version
            check_deps
            download_script
            setup_log
            choose_interval
            setup_cron
            show_summary
            ;;
    esac
}

main "$@"
