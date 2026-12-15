# Cài Titos từ trình duyệt của Kindle

Mục tiêu: người dùng đã jailbreak (có KPM, xem `docs/00-jailbreak.md`) mở trình duyệt của Kindle,
vào **https://titoetoet.github.io/titos/**, bấm **Install Titos**, và không phải làm gì thêm.
Không cần PC, không cần SSH. Cài xong, Titos hỏi có tự mở khi khởi động máy không. Dù trả lời thế nào,
**Titos** luôn có trong Library để mở bằng tay.

## 1. Cách nó chạy

```
Trình duyệt Kindle ── bấm Install ──► documents/Titos.sh   (file .sh nhỏ, ~17 KB)
Library index nó ── sh_integration thấy "# UseHooks" ──► on_install (root)
on_install ── ghi installer.sh vào /var/tmp, chạy tách rời (setsid) rồi trả về ngay
installer.sh:
  /proc/usid → oasis2 | oasis3 (Oasis 3 và Paperwhite 12 dùng chung gói hard-float)
  GET releases/latest/download/latest.json (curl của Kindle, HTTPS)
  kiểm tra chỗ trống trên /mnt/us (gói) và /var/local (giải nén)
  tải gói → /mnt/us/.titos-install (tiếp tục được), kiểm tra size + sha256
  giải nén vào /var/local/.titos-install, kiểm tra build trong titos/VERSION
  cài từng thư mục bằng kindle-install.sh của chính gói (titos trước, rồi các app)
  post-update.sh → kindle-setup.sh: /mnt/us/custom, launcher ;kpm launch titos
  ghi titos/.welcome + hand-off {"app": "settings"}, mở titos.sh
titos.sh: tắt UI Amazon, chạy Settings trước (hand-off)
Settings: thấy .welcome → hỏi "Open Titos at startup?" → autostart.sh on (hoặc không)
rồi Titos.
```

Ba hook của **một file** `Titos.sh` (sh_integration, `extractor/main.c` và `launcher/main.c`
của KindleModding/sh_integration):

| Hook | Khi nào | Titos làm gì |
|---|---|---|
| `on_install` | Library vừa index file (vừa tải xong). sh_integration **chờ** nó xong | chạy installer tách rời, trả về ngay |
| `on_run` | bấm "Titos" trong Library | mở Titos; chưa cài thì cài |
| `on_remove` | xoá "Titos" khỏi Library | tắt Open at startup (Titos, sách, ghi chú vẫn còn) |

sh_integration chỉ đọc header ở **6 dòng đầu**: `#!/bin/sh`, `# Name:`, `# Author:`, `# Icon:` (ảnh
PNG dạng `data:`), `# UseHooks`, `# DontUseFBInk`. `deploy/installer-build.sh` kiểm tra điều này.
sh_integration bản cũ không có hook thì chạy cả file khi bấm vào: dòng cuối của `Titos.sh` làm như
`on_run`.

Máy có Titos mà không qua trang này (cài từ máy tính, hoặc bản cũ lên bằng Software update) cũng
có **Titos** trong Library: `kindle-setup.sh` đặt `documents/Titos.sh` từ `system/library-titos.sh`
(không có `# UseHooks`, chỉ mở Titos khi bấm vào), một lần (xoá rồi thì thôi, dấu ở
`/mnt/us/custom/.titos-library-entry`), và không đặt khi đã có một mục Titos.

`on_install` có thể chạy lại (Library index lại, tải trùng thành `Titos(1).sh`). Nếu Titos đã cài thì
installer chỉ chạy lại `kindle-setup.sh` rồi mở Titos. Bản mới đến bằng Software update của Titos
(`UPDATE.md`), không qua trang này. `on_remove` không tắt tự chạy khi vẫn còn một bản `Titos*.sh` khác
trong `documents/`.

## 2. Tự mở khi khởi động (`system/scripts/autostart.sh`)

`sh /var/local/titos/scripts/autostart.sh on|off|status`. Gọi từ Settings → This Kindle →
**Open at startup**, và từ câu hỏi lần đầu.

- **Oasis 2 / Oasis 3**: `kmc.conf` của jailbreak chạy `/mnt/us/emergency.sh` ở `framework_ready`.
  File đó có thể là của người khác, nên Titos chỉ giữ **một khối có đánh dấu** gọi
  `/mnt/us/custom/titos-autostart.sh` (chính là `system/emergency.sh`). Khối nằm ngay sau shebang,
  trước mọi `exit` của họ. `off` gỡ khối, file chỉ còn shebang thì xoá file. `emergency.sh` cũ của
  Titos (cả file, từ `mise run kindle:install`) được tính là "on" và được thay bằng khối.
- **Paperwhite 12**: `/mnt/us` chưa đọc được lúc `framework_ready` (`docs/pw12/PORT.md` §7c), nên
  dùng job upstart `/etc/upstart/titos.conf` (`mntroot rw`, chép, `mntroot ro`).
- Lối thoát vẫn như cũ: có `/mnt/us/DISABLE_LAUNCHER` thì không tự mở.

## 3. Các file

| File | Gì |
|---|---|
| `system/install/Titos.sh` | khung của scriptlet: header, 3 hook, `@ICON@`, `@INSTALLER@` |
| `system/install/installer.sh` | phần làm việc (install / run / remove) |
| `system/install/icon.png` | icon trong Library (300×400, xám) |
| `system/install/index.html` | trang cài đặt (HTML thuần, không script, hợp e-ink) |
| `system/install/test.html`, `hook-test.sh` | trang thử, §4 |
| `deploy/installer-build.sh` | ghép tất cả vào `target/site/` (`mise run installer:build`) |
| `.github/workflows/pages.yml` | test, build, đăng GitHub Pages; `release.yml` gọi nó sau mỗi bản |
| `system/scripts/autostart.sh` | bật/tắt tự mở khi khởi động |
| `system/scripts/kindle-setup.sh` | những gì Titos cần trên `/mnt/us`, từ `scripts/kindle/` của bản phát hành |
| `apps/home/dist.sh` | thêm `scripts/kindle/`: custom-mode.sh, kaf-holder.lua, progress, titos-autostart.sh, launcher, titos.conf |
| `apps/settings`: `sys::autostart`, `set_autostart`, `take_welcome` | công tắc và câu hỏi lần đầu |
| `tools/test-installer.sh` | test trên host (`mise run installer:test`) |

`kindle-setup.sh` chạy sau **mỗi** deploy và cập nhật (`post-update.sh`), nên `custom-mode.sh` và màn
hình tiến trình trên `/mnt/us/custom` luôn cùng phiên bản với Titos. File được thay bằng file mới
(`mv`, inode khác), không ghi đè lên chỗ cũ: `progress.sh` đang chạy nền vẫn đọc trọn bản cũ.

## 4. Phải thử trên máy thật

Chưa kiểm chứng trên Kindle (2026-12-15). Thứ tự thử:

1. **Hook test**: trên Kindle mở `https://titoetoet.github.io/titos/test.html`, bấm Download the
   test, chờ vài giây rồi vào Library. Có **titos-hook-test** là trình duyệt lưu `.sh` vào
   `documents/` và `on_install` chạy được. Mở nó xem: user là root, đường dẫn file, fbink, curl,
   sha256sum, GitHub có tới được không. Bấm **Titos hook test** một lần rồi xoá nó: ghi chú có thêm
   dòng `on_run`, `on_remove`. Dọn: xoá cả hai.
   - Không thấy gì: xem file tải về nằm đâu (`find /mnt/us -mmin -5 -type f` qua SSH), và
     `ls -l /var/local/mkk/su /var/local/kmc/lib/sh_integration_extractor.so`.
2. **Cài thật** trên một máy chưa có Titos (hoặc sau khi chuyển `/var/local/titos` và các app đi chỗ khác):
   bấm Install, xem màn hình (FBInk), Titos có mở không, câu hỏi có hiện không, `titos-install.log`.
3. **Open at startup**: bật, reboot, Titos tự mở; tắt, reboot, không mở. Với `emergency.sh` của người khác.
4. **Lỗi**: tắt Wi-Fi giữa lúc tải (tiếp tục được khi bấm Titos), máy đầy, xoá "Titos" khỏi Library.

## 5. An toàn và giới hạn

- File tải về chạy bằng root ngay khi tải xong: đó là cách sh_integration chạy mọi scriptlet có hook.
  Trang chỉ đăng từ repo này qua GitHub Pages (HTTPS).
- Lần cài đầu chỉ kiểm tra **sha256** trong `latest.json`, tải qua HTTPS từ GitHub. Chữ ký minisign
  chưa kiểm tra được bằng shell trên Kindle. Từ lần cập nhật đầu tiên trở đi, Titos kiểm tra chữ ký như
  `UPDATE.md` §6.
- GitHub Pages: repo public, và một lần trong Settings → Pages chọn Source = **GitHub Actions**.
- Không làm qua `;kpm`: muốn thêm repo KPM riêng thì phải gõ URL, mà ô tìm kiếm của Kindle bỏ dấu `:`
  (KPM issue #5), nên vẫn cần SSH.
