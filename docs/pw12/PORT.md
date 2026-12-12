# Port Titos sang Kindle Paperwhite 12 (2024)

Repo này là bản clone của `../tito`, nhánh **`pw12`** (remote `tito` trỏ về `../tito`), để lấy
thay đổi mới bằng `git fetch tito && git merge tito/main`. Code nhận diện máy lúc chạy, nên
cùng một binary chạy được cả Oasis 3 lẫn Paperwhite 12. Cả hai đều dùng firmware hard-float
(≥ 5.16.3), nên **target build giữ nguyên** (`arm-unknown-linux-gnueabihf`, glibc 2.19), khác với
bản Oasis 2 (`../kindle2-oasis`, soft-float).

Tra cứu ngày 2026-12-12. Nguồn: KOReader `frontend/device/kindle/device.lua` (`KindlePaperWhite6`),
FBInk `fbink_device_id.c`, `eink/mtk-kindle.h`, `fbink.c` (`refresh_kindle_mtk`).
KOReader/FBInk gọi máy này là **PaperWhite 6** (codename *Sangria*, nền *Bellatrix4*).

## 1. Paperwhite 12 so với Oasis 3, nhìn từ phần mềm

| | Oasis 3 | Paperwhite 12 | Titos làm gì |
|---|---|---|---|
| SoC | i.MX7D "Zelda" | MediaTek MT8113 "Bellatrix4" | `Device::is_mtk()` |
| Màn hình | 1264×1680, 300 dpi | 7", 300 dpi, **giả định** 1264×1680 | Titos vẽ theo kích thước thật của framebuffer; `dims` dùng cho emulator, cỡ chữ tiêu đề và gợi ý ảnh nền — **cần probe** |
| EPDC | `MXCFB_SEND_UPDATE_ZELDA` (struct 88 byte) | hwtcon `MXCFB_SEND_UPDATE_MTK` (struct 96 byte, thêm `swipe_data`) | `update_kindle_mtk` trong `kindle_fb/kindle.rs` |
| REAGL | cờ `EPDC_FLAG_USE_REGAL` | không cần cờ; driver tự nâng lên REAGL nếu không tắt | lúc mở fb gửi `MXCFB_SET_UPDATE_FLAGS_MTK` = FAST_MODE (như KOReader `_MTK_ToggleFastMode(true)`) |
| Chờ update | `MXCFB_WAIT_FOR_UPDATE_COMPLETE` 0x2F | như Zelda (FBInk `wait_for_complete_kindle`) | không đổi |
| Đảo màu (night) | `EPDC_FLAG_ENABLE_INVERSION`, GCK16/GLKW16 | như Zelda (FBInk: `canHWInvert`, `hasEclipseWfm`) | không đổi |
| Touch | cyttsp5, `platform-30a30000.i2c-event` | đường dẫn thay đổi theo máy | quét capability (`scan_inputs`), bỏ fallback KOA3 |
| Nút lật trang | 104 / 109 | **không có** | `has_page_turn_buttons()` = false: ẩn menu nút |
| Gia tốc kế | bma2x2 | **không có** | `has_gyroscope()` = false: không tìm, ẩn tự xoay |
| Đèn | `lm3697-bl1` trắng + `lm3697-bl0` ấm | `fp9967-bl1` trắng + `fp9967-bl0` ấm | qua lipc powerd (`flIntensity`, `currentAmberLevel`) như cũ |
| Cảm biến sáng | 2 × MAX44009 | **không có** (chỉ bản Signature) | `has_lightsensor()` = false: ẩn "Auto brightness" |
| Pin | `max77796-battery`, `max77796-charger` | `bd71827_bat` (capacity, status) | chọn thư mục tồn tại (Titos, Settings, `power-watch.sh`) |
| Serial (ký tự 4–6 của `/proc/usid`) | 11L 0WL 0WM 0WN 0WP 0WQ | 33W 33X 346 349 3H3 3H5 3H8 3HA 3J5 3JS | `Device::detect()` |

> Máy có mã không nằm trong danh sách bị coi là Oasis 3 (sẽ gửi ioctl Zelda và **không vẽ được**):
> nếu Paperwhite của bạn có mã khác, thêm vào `PW12_CODES` trong `crates/graphics/src/device.rs`,
> hoặc tạm đặt `TITOS_MODEL=pw12` trong `system/titos.sh`.

## 2. Đã làm (nhánh `pw12`)

- `crates/graphics/src/device.rs`: `Model::KindlePaperwhite12`, `Device::detect()` (`$TITOS_MODEL` =
  `koa3`/`pw12`, rồi `/proc/usid`, mặc định Oasis 3), `marketing_name()`, `is_mtk()`; nút, gia tốc kế,
  cảm biến sáng theo model. Có test.
- `crates/platform/src/kindle_fb/`: struct + ioctl MTK (test kích thước 96 byte), `update_kindle_mtk`
  theo `refresh_kindle_mtk` của FBInk, tắt auto-REAGL lúc khởi tạo.
- `crates/platform/src/battery/kindle.rs`, `apps/settings/src/sys.rs`, `system/scripts/power-watch.sh`:
  đường dẫn pin BD71827.
- `crates/platform/src/kindle.rs`: không tìm gia tốc kế khi máy không có; không dùng đường dẫn touch của KOA3.
- Settings: tên máy theo model; ẩn "Auto brightness" khi không có cảm biến.
- `tools/probe-kindle.sh`: thêm phần dò `device`, `display`, `input`, `light`, `power`.

**Đã kiểm chứng trên PC:** `cargo test --workspace` qua (trừ 2 test font của file-manager, do thư mục
`apps/*/fonts` không có trong git), `mise run titos:build` build xong binary ARM hard-float.

**Chưa kiểm chứng (cần máy thật):** mọi thứ chạy trên Paperwhite 12.

## 3. Các bước tiếp theo — làm cùng nhau

1. **Bạn**: cho mình biết firmware (Settings → Device Options → Device Info) và 6 ký tự đầu serial.
   Jailbreak theo kindlemodding.org (trình wizard hỏi serial + firmware để chọn cách: WinterBreak,
   AdBreak…). Bật SSH (USBNetwork hoặc dropbear của Jobman/KPM, tuỳ gói jailbreak).
2. **Bạn**: `tools/probe-kindle.sh <host>`, gửi thư mục `probe/<thời điểm>/` (có serial, MAC: đừng chia sẻ công khai).
   Từ đó **mình** xác nhận: mã serial, kích thước/bpp framebuffer, tên input touch, `flMaxIntensity`
   (Titos giả định 24), pin, UDC USB, glibc / `ld-linux-armhf.so.3`.
3. **Bạn**: `mise run titos:deploy`, mở Titos; kiểm tra: màn hình vẽ đúng (không bị bóng/nhấp nháy lạ),
   chạm 4 góc đúng vị trí, đèn trắng + ấm, ngủ/thức bằng nút nguồn, pin, chế độ tối.
4. **Sau đó**: các app khác, phần USB/SSH và `custom-mode.sh` (danh sách job Amazon đo trên Oasis 3 FW 5.18.2).

## 4. Chỗ còn phụ thuộc Oasis 3 (chưa sửa, chờ probe)

- `system/scripts/usb-ssh.sh`: đường dẫn USB i.MX (`30b10000.usb`, `ci_hdrc.0`, `max77796-charger`).
  Đã có nhánh dự phòng đọc `/sys/class/udc/*/state`; phần tắt runtime PM tự bỏ qua vì không có file.
- `system/custom-mode.sh`: danh sách job upstart đo trên Oasis 3 FW 5.18.2.
- Touch: giả định panel báo toạ độ theo framebuffer dọc (như KOA3, `mirroring_scheme`). Nếu chạm bị
  lệch/ngược, sửa `should_mirror_axes` / `should_swap_axes` theo model.
- Swipe animation của MTK (`MTK_EPDC_FLAG_ENABLE_SWIPE`) chưa dùng.

## 5. Emulator

`TITOS_MODEL=pw12 mise run titos:emulator` để xem giao diện như Paperwhite 12 (không có menu nút
lật trang, tự xoay, auto brightness).

## 6. Kết quả probe trên máy (2026-12-12, `probe/20261212T084854Z/`)

Máy thử là **Paperwhite 12 Signature Edition** (có sạc không dây `idt_wireless_power`), FW **5.20.2.0.1**,
mã serial `33W` (cùng danh sách với bản thường, nên bản Signature được nhận ra qua cảm biến lúc chạy).
Jailbreak xong, SSH qua Wi-Fi (khoá `~/.ssh/kindle_ed25519`, user root).

| Hạng mục | Kết quả | Đã sửa |
|---|---|---|
| SoC / kernel | "Mediatek Cortex-A7", Linux 5.15.41-lab126, `/dev/fb0` của `14000000.hwtcon_v2` | — |
| libc | glibc 2.35, `/lib/ld-linux-armhf.so.3` (hard-float) | build 2.19 dùng được |
| Màn hình | **1272×1696**, 8 bpp, stride 1272, virtual 1272×3392, rotate 0 | `dims` = (1272, 1696) |
| Touch | event1 `pt_mt` (Parade, `platform-1001e000.i2c-event`), MT slot + tracking id + X/Y, không pressure → MultiB | quét capability đúng; **dải toạ độ X/Y chưa đọc được** (evtest hỏng, /tmp và /var/tmp noexec) |
| Nút | event0 `bd71828-pwrkey` (nút nguồn, để powerd); event2 `kindle-input-pt` ảo, khai **mọi** phím; event3 `gesture_tap` | chỉ tìm nút lật trang khi máy có |
| Gia tốc kế | `lis2du12` dạng **IIO** (accel, tap, 6d…), không phải input | chưa dùng: không tự xoay |
| Cảm biến sáng | OPT3001 (IIO, `0-0044`), powerd `alsLux` = 42, `flAuto` = 1 | `has_lightsensor()` dò `opt3001` lúc chạy; fallback sysfs IIO |
| Đèn | `fp9967-bl1` trắng, `fp9967-bl0` ấm (max 2047 ở sysfs); powerd `flMaxIntensity` = 24 | đúng giả định |
| Pin | `bd71827_bat` (capacity, status, charging), `bd71827_ac`, `Wireless` | đúng giả định |
| USB | UDC `11211000.usb` | `usb-ssh.sh` chưa sửa |
| Upstart | `x.conf`, `framework.conf`, `lab126_gui.conf`, `kmc.conf`… | `custom-mode.sh` chưa sửa |

## 7. Chạy trên máy (2026-12-12, nhánh `pw12` 5719c95, Paperwhite 12 Signature, FW 5.20.2.0.1)

Cài tay qua SSH Wi-Fi: dist vào `/var/local/titos` (`deploy/kindle-install.sh`), `custom-mode.sh`,
`kaf-holder.lua`, `progress*` vào `/mnt/us/custom`. **Chưa** cài `emergency.sh` (tự mở khi boot) và
launcher KPM: reboot là về UI Amazon.

Log: `Titos is running on a Kindle Paperwhite 12`, framebuffer 1272×1696; custom-mode tắt UI Amazon
bình thường trên 5.20.2. Người dùng thử: chạm 4 góc đúng (không cần đảo trục), vuốt lật trang, đèn
trắng + ấm, ngủ/thức bằng nút nguồn, pin — **tất cả ổn**.

Chú ý: ngay sau khi Titos mở (máy đang ở màn hình chờ), Wi-Fi rớt và phải bật lại trong Settings
của Titos; chưa rõ nguyên nhân (log không ghi). Còn lại: app khác (`apps:deploy`), tự mở khi boot
(`kindle:install` với `KINDLE_HOST` trỏ tới Paperwhite), tự xoay qua IIO, USB drive qua MTP.

### 7b. Các app và tự mở khi boot (2026-12-12)

`deploy/app-dist.sh` + `deploy/app-deploy.sh` cho cả 9 app (calculator, calendar, flashcards, audiobooks,
settings, notes, sudoku, wifi-transfer, file-manager), dedupe sau từng app (765 MB còn trống trên
/var/local); mọi binary nạp đủ thư viện (`ldd`). Rồi các bước của `kindle:install`: launcher KPM
`;kpm launch titos` (kpm.db sửa được bằng sqlite3 của FW 5.20.2, khác Oasis 2) và `/mnt/us/emergency.sh`
(`kmc.conf` của jailbreak có sẵn trên máy này). Lối thoát vẫn là `/mnt/us/DISABLE_LAUNCHER`.

Cách deploy đã dùng: **không** chạy task mise với `KINDLE_HOST` (mise.toml đặt `KINDLE_HOST = "kindle"`
trong `[env]`, có thể đè biến môi trường → cài nhầm lên Oasis 3), mà gọi thẳng các script với
`KINDLE_HOST=root@<ip>` và ssh/scp chỉ nhận khoá máy của Paperwhite. Nên thêm một Host `pw12` trong
~/.ssh/config (như `koa2`) trước khi dùng các task mise.

### 7c. Tự mở khi boot: `/etc/upstart/titos.conf` (2026-12-12)

Lần reboot đầu Titos không tự mở: `/mnt/us` (FUSE `fsp`) báo "Stale file handle" từ 16:34:18 tới
16:34:41, và `kmc.conf` chạy lúc 16:34:31 nên không thấy `emergency.sh` (log: "so uncivilized").
`;kpm launch titos` có mở Titos, nhưng sau khi UI Amazon dừng `/mnt/us` lại stale ~4 phút: Titos không
mở được thư viện, crash 3 lần → màn hình cứu hộ. Sửa:
- `system/titos.sh`: "Stale file handle" ở cuối log = chờ 5 s rồi mở lại (tối đa 5 phút), không tính crash.
- `system/upstart/titos.conf`, cài tay vào `/etc/upstart/` (`mntroot rw` … `mntroot ro`), với sự đồng ý của
  người dùng: ở `framework_ready`, chờ `/mnt/us` đọc được rồi mở `titos.sh`, một lần mỗi boot (dấu
  `/var/tmp/titos-autostarted` dùng chung với `emergency.sh`), `DISABLE_LAUNCHER` vẫn chặn. Gỡ: xoá file.
  Bản cập nhật firmware có thể xoá nó.
- SSH Wi-Fi: `usb-ssh.sh wifi on` (cờ `/var/local/usb-ssh/wifi`), titos.sh bật lại mỗi lần mở.

Reboot thử lại: Titos tự mở sau ~90 s, SSH Wi-Fi có lại, không có lỗi stale.
