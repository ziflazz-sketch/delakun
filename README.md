# 🗑️ ZIVPN Auto Hapus Akun Expired

Script otomatis untuk mendeteksi dan menghapus akun expired di ZIVPN server.

---

## ⚡ Install (1 Perintah)

```bash
bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh)
```

> Jalankan sebagai **root** atau dengan `sudo`.

---

## 🖥️ OS yang Didukung

| OS | Versi | Status |
|----|-------|--------|
| Ubuntu | 16.04 (Xenial) | ✅ Didukung |
| Ubuntu | 18.04 (Bionic) | ✅ Didukung |
| Ubuntu | 20.04 (Focal)  | ✅ Didukung |
| Ubuntu | 22.04 (Jammy)  | ✅ Didukung |
| Ubuntu | 24.04 (Noble)  | ✅ Didukung |
| Debian | 9  (Stretch)   | ✅ Didukung |
| Debian | 10 (Buster)    | ✅ Didukung |
| Debian | 11 (Bullseye)  | ✅ Didukung |
| Debian | 12 (Bookworm)  | ✅ Didukung |
| Raspbian | Semua versi  | ✅ Kompatibel |

---

## ✅ Yang Dilakukan Script

- Scan `/etc/zivpn/users.db` (format `password:timestamp_unix`)
- Hapus akun expired dari `users.db` (dengan file lock aman)
- Hapus akun expired dari `config.json` (field `.auth.config[]`)
- Restart ZIVPN service otomatis agar perubahan langsung efektif
- Simpan log di `/var/log/zivpn_auto_expired.log`
- Auto potong log agar tidak membengkak

---

## 🕐 Pilihan Interval Cek Otomatis

Saat install, pilih sesuai kebutuhan:

| Pilihan | Interval | Keterangan |
|---------|----------|------------|
| 1 | Setiap menit | Paling cepat (default) |
| 2 | Setiap 5 menit | Ringan |
| 3 | Setiap 15 menit | Sangat ringan |
| 4 | Setiap jam | Minimal |

---

## 📋 Perintah Setelah Install

```bash
# Lihat status + ringkasan akun aktif/expired
sudo bash /usr/local/bin/zivpn_auto_expired.sh --status

# Jalankan pengecekan manual sekarang
sudo bash /usr/local/bin/zivpn_auto_expired.sh --run

# Lihat 50 baris log terakhir
sudo bash /usr/local/bin/zivpn_auto_expired.sh --log
```

---

## 🔄 Update Script

```bash
bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh) --update
```

---

## ❌ Uninstall

```bash
bash <(curl -sL https://raw.githubusercontent.com/ziflazz-sketch/delakun/main/install.sh) --uninstall
```

---

## 📁 File yang Diinstall

```
/usr/local/bin/zivpn_auto_expired.sh   ← script utama
/var/log/zivpn_auto_expired.log        ← log otomatis
```

---

## 🛠️ Dependensi (Diinstall Otomatis)

- `curl` — untuk download script
- `jq` — untuk parsing & edit `config.json`
- `cron` — untuk jadwal otomatis
- `util-linux` — untuk `flock` (file locking aman)

---

## 📄 Lisensi

MIT — bebas digunakan dan dimodifikasi.
