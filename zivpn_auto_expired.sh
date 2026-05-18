#!/bin/bash
# ============================================================
#  ZIVPN - Auto Hapus Akun Expired
#  Repo   : https://github.com/ziflazz-sketch/delakun
#  Support: Ubuntu 16/18/20/22/24 | Debian 9/10/11/12
#  Install: bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh)
# ============================================================

DB_FILE="/etc/zivpn/users.db"
CONFIG_FILE="/etc/zivpn/config.json"
LOCK_FILE="/etc/zivpn/users.db.lock"
TMP_CONFIG="${CONFIG_FILE}.tmp"
LOG_FILE="/var/log/zivpn_auto_expired.log"
SCRIPT_PATH="/usr/local/bin/zivpn_auto_expired.sh"
MAX_LOG_LINES=500

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# ── Deteksi OS (untuk info status) ───────────────────────────
detect_os_info() {
    OS_INFO="Unknown"
    if [ -f /etc/os-release ]; then
        . /etc/os-release
        OS_INFO="${PRETTY_NAME:-${ID} ${VERSION_ID}}"
    elif [ -f /etc/lsb-release ]; then
        . /etc/lsb-release
        OS_INFO="${DISTRIB_DESCRIPTION:-${DISTRIB_ID} ${DISTRIB_RELEASE}}"
    elif [ -f /etc/debian_version ]; then
        OS_INFO="Debian $(cat /etc/debian_version)"
    fi
}

# ── Log ──────────────────────────────────────────────────────
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"
    # Potong log agar tidak membengkak
    local lines
    lines=$(wc -l < "$LOG_FILE" 2>/dev/null || echo 0)
    if [ "$lines" -gt "$MAX_LOG_LINES" ]; then
        tail -n $((MAX_LOG_LINES / 2)) "$LOG_FILE" > "${LOG_FILE}.tmp" \
            && mv "${LOG_FILE}.tmp" "$LOG_FILE"
    fi
}

# ── File lock (kompatibel semua distro Debian/Ubuntu) ────────
acquire_lock() {
    exec 9>"$LOCK_FILE"
    # flock tersedia di semua versi Ubuntu & Debian via util-linux
    flock -n 9 || return 1
}
release_lock() {
    flock -u 9
    exec 9>&-
}

# ── Restart ZIVPN ────────────────────────────────────────────
restart_zivpn() {
    if command -v systemctl &>/dev/null; then
        # systemd (Ubuntu 16+ / Debian 8+)
        if systemctl is-active --quiet zivpn.service 2>/dev/null; then
            systemctl restart zivpn.service
        fi
    elif command -v service &>/dev/null; then
        # SysVinit fallback (Debian/Ubuntu lama)
        service zivpn restart 2>/dev/null || true
    fi
}

# ── Core: scan & hapus akun expired ─────────────────────────
run_check() {
    # Validasi file & tools
    [ ! -f "$DB_FILE" ]      && return 0
    [ ! -f "$CONFIG_FILE" ]  && return 0
    command -v jq &>/dev/null || { log "[ERROR] jq tidak terinstall. Jalankan: apt-get install jq"; return 1; }

    local current_ts
    current_ts=$(date +%s)
    local expired_list=()

    # Scan users.db — format: password:timestamp_unix
    while IFS=':' read -r password expiry_ts; do
        # Skip baris kosong
        [[ -z "$password" || -z "$expiry_ts" ]] && continue
        # Skip baris yang bukan angka (timestamp tidak valid)
        [[ "$expiry_ts" =~ ^[0-9]+$ ]] || continue
        # Cek apakah sudah expired
        [ "$expiry_ts" -le "$current_ts" ] && expired_list+=("$password")
    done < "$DB_FILE"

    # Tidak ada yang expired — diam saja (tidak log agar tidak banjir)
    [ ${#expired_list[@]} -eq 0 ] && return 0

    # ── Hapus dari users.db ──
    acquire_lock || { log "[ERROR] Gagal acquire lock users.db"; return 1; }
    for pass in "${expired_list[@]}"; do
        sed -i "/^${pass}:/d" "$DB_FILE"
    done
    release_lock

    # ── Hapus dari config.json ──
    cp "$CONFIG_FILE" "$TMP_CONFIG"
    for pass in "${expired_list[@]}"; do
        jq --arg p "$pass" \
            'del(.auth.config[] | select(. == $p))' \
            "$TMP_CONFIG" > "${TMP_CONFIG}.2" \
            && mv "${TMP_CONFIG}.2" "$TMP_CONFIG"
    done

    if mv "$TMP_CONFIG" "$CONFIG_FILE"; then
        restart_zivpn
        log "[OK] Hapus ${#expired_list[@]} akun expired: ${expired_list[*]}"
    else
        rm -f "$TMP_CONFIG" "${TMP_CONFIG}.2"
        log "[ERROR] Gagal update config.json"
        return 1
    fi
}

# ── Tampilkan status ─────────────────────────────────────────
show_status() {
    detect_os_info

    echo -e "${BOLD}${CYAN}"
    echo "  ╔══════════════════════════════════════════════╗"
    echo "  ║      ZIVPN Auto Expired - STATUS             ║"
    echo "  ╚══════════════════════════════════════════════╝"
    echo -e "${NC}"

    # Info OS
    echo -e "  OS      : ${CYAN}${OS_INFO}${NC}"

    # Status cron
    if crontab -l 2>/dev/null | grep -q "zivpn-auto-expired"; then
        local cron_entry
        cron_entry=$(crontab -l | grep "zivpn-auto-expired")
        echo -e "  ${GREEN}[✓] Cron aktif${NC}: ${cron_entry%%#*}"
    else
        echo -e "  ${RED}[✗] Cron TIDAK aktif${NC}"
        echo -e "      Jalankan installer: bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh)"
    fi

    # Status script
    if [ -f "$SCRIPT_PATH" ]; then
        echo -e "  ${GREEN}[✓] Script ada${NC}: ${SCRIPT_PATH}"
    else
        echo -e "  ${RED}[✗] Script tidak ada di ${SCRIPT_PATH}${NC}"
    fi

    # Status ZIVPN service
    if command -v systemctl &>/dev/null; then
        if systemctl is-active --quiet zivpn.service 2>/dev/null; then
            echo -e "  ${GREEN}[✓] ZIVPN service${NC}: aktif (running)"
        else
            echo -e "  ${RED}[✗] ZIVPN service${NC}: tidak berjalan"
        fi
    fi

    # Ringkasan akun dari users.db
    if [ -f "$DB_FILE" ]; then
        local current_ts
        current_ts=$(date +%s)
        local total=0 expired=0 aktif=0

        while IFS=':' read -r password expiry_ts; do
            [[ -z "$password" || -z "$expiry_ts" ]] && continue
            [[ "$expiry_ts" =~ ^[0-9]+$ ]]          || continue
            ((total++))
            if [ "$expiry_ts" -le "$current_ts" ]; then
                ((expired++))
            else
                ((aktif++))
            fi
        done < "$DB_FILE"

        echo ""
        echo -e "  ┌─────────────────────────┐"
        printf  "  │ Total akun  : %-9s │\n" "${total}"
        printf  "  │ Aktif       : \033[0;32m%-9s\033[0m │\n" "${aktif}"
        printf  "  │ Expired     : \033[0;31m%-9s\033[0m │\n" "${expired}"
        echo -e "  └─────────────────────────┘"
    else
        echo -e "\n  ${YELLOW}[!] users.db tidak ditemukan: ${DB_FILE}${NC}"
    fi

    # Log terakhir
    echo ""
    if [ -f "$LOG_FILE" ] && [ -s "$LOG_FILE" ]; then
        echo -e "${BOLD}Log 5 baris terakhir:${NC}"
        tail -n 5 "$LOG_FILE"
    else
        echo -e "${YELLOW}Belum ada log (belum ada akun yang dihapus).${NC}"
    fi
    echo ""
}

# ── Entry point ───────────────────────────────────────────────
case "${1:-}" in
    --run)
        # Dipanggil oleh cron setiap menit/interval
        run_check
        ;;
    --status)
        show_status
        ;;
    --log)
        if [ -f "$LOG_FILE" ] && [ -s "$LOG_FILE" ]; then
            echo -e "${BOLD}=== Log: ${LOG_FILE} ===${NC}"
            tail -n 50 "$LOG_FILE"
        else
            echo -e "${YELLOW}Log belum ada atau masih kosong.${NC}"
        fi
        ;;
    --help|-h)
        echo ""
        echo -e "${BOLD}ZIVPN Auto Expired Cleaner${NC}"
        echo -e "Support: Ubuntu 16/18/20/22/24 | Debian 9/10/11/12"
        echo ""
        echo -e "${BOLD}Penggunaan:${NC}"
        echo "  sudo bash $0 --run      # Cek & hapus expired sekarang"
        echo "  sudo bash $0 --status   # Lihat status + ringkasan akun"
        echo "  sudo bash $0 --log      # Lihat 50 baris log terakhir"
        echo ""
        echo -e "${BOLD}Install/Update/Uninstall:${NC}"
        echo "  bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh)"
        echo "  bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh) --update"
        echo "  bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh) --uninstall"
        echo ""
        ;;
    *)
        show_status
        ;;
esac
