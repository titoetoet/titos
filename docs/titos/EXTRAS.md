# Extras: tải icon pack, font, tranh từ Settings

Thiết kế và làm 2026-12-15. Nội dung gói nằm ở repo riêng
[titoetoet/titos-extras](https://github.com/titoetoet/titos-extras) (README ở đó: định dạng gói,
cách phát hành). Tài liệu này là phía Titos.

## Người dùng thấy gì

- **Settings → Home → Icons**: các icon pack trên máy (chọn bằng vòng tròn như trước). Gói tải
  từ catalog hiện tên và phiên bản; có bản mới thì nút **Update** nằm cạnh vòng tròn. Bên dưới:
  **Download icon packs**, các gói của catalog chưa có trên máy, mỗi gói một nút **Download**.
- **Settings → Home → Downloads**: mọi loại gói. Gói đã tải có **Update** (nếu có bản mới) hoặc
  **Remove** (hỏi lại trước khi xóa); gói chưa tải có **Download**. Dòng phụ của mục Downloads
  trên trang Home ghi số bản cập nhật.
- **Settings → Reading → Fonts**, và cuối các trang chọn tranh (Sleep screen, Home picture →
  Pictures): lối vào trang Downloads của đúng loại đó.
- **Look for new packs**: hỏi lại catalog (bật Wi-Fi nếu Wi-Fi chỉ tắt để tiết kiệm pin). Tự hỏi
  khi mở các trang trên nếu catalog đã cũ hơn 6 giờ và Wi-Fi đang nối; không thì dùng catalog lưu
  lần trước (đọc được khi không có mạng).

Gỡ icon pack đang dùng thì Titos quay về icon mặc định.

## Code

- `crates/ui/src/extras.rs`: catalog (tải, kiểm tra chữ ký, lưu), cài (tải bằng curl, kiểm tra
  kích thước và sha256 trong index, giải nén `.tar.gz`, chỉ lấy file thường dưới `files/`, đường
  dẫn không ra khỏi thư mục, chỉ những loại file loại gói đó được mang), cập nhật (xóa đúng các file
  của phiên bản cũ), gỡ. `installed.json` ghi gói nào, phiên bản nào, file nào.
- `apps/settings`: `Page::Extras(Option<ExtraKind>)`, `Kind::Pack` (dòng có vòng chọn và một nút
  riêng: Download / Update / Remove), `Action::ExtraInstall`, `ExtraRemove`, `ExtrasRefresh`;
  việc tải chạy trên thread (`Done::Catalog`, `Done::ExtraInstalled`).

## Nơi để

| | Kindle | Giả lập Settings |
|---|---|---|
| Icon pack | `/mnt/us/icons/<id>/` | `settings-data/icons/` |
| Font | `/mnt/us/fonts/<id>/` (hoặc `reading.font-folder`) | `settings-data/fonts/` |
| Tranh | `/mnt/us/wallpapers/home/`, `…/sleep/` | `settings-data/wallpapers/` |
| Catalog đã lưu, `installed.json`, file tải tạm | `/mnt/us/.titos-extras/` | `settings-data/extras/` |

Tranh nằm chung thư mục với tranh của người dùng: gói không bao giờ ghi đè một file không phải
của nó (cài báo lỗi thay vì đè).

## Cấu hình (`titos.toml`)

```toml
[extras]
catalog = "https://github.com/titoetoet/titos-extras/releases/download/catalog/"  # mặc định
# catalog = ""   # tắt
```

Một thư mục (đọc `index.json` trong đó) hoặc URL của chính file index. Đổi sang server khác
(R2, server riêng) chỉ cần chép các file của release `catalog` sang đó và đổi URL này.

## Chữ ký

`deploy/titos-extras.pub` (định dạng của minisign: dòng chú thích rồi dòng khóa) được nhúng vào
Settings lúc build. Catalog phải có `index.json.minisig` hợp lệ với trusted comment bắt đầu bằng
`titos-extras catalog`, không thì bị từ chối. Action của titos-extras ký bằng secret
`MINISIGN_SECRET_KEY` (đặt từ 2026-12-15). Nếu file `.pub` để trống khóa, catalog được nhận như
tải qua HTTPS, sha256 từng gói vẫn được kiểm tra. Khóa này khác khóa
cập nhật hệ thống (`titos-update.pub`): lộ khóa extras cũng không cài được code lên máy.

## Chưa làm

- **Themes**: một gói gồm icon pack, tranh, font và một bộ cài đặt (layout Home, font hệ thống…)
  áp dụng một lần. Cần `kind = "themes"` ở cả hai phía; Titos hiện bỏ qua kind lạ, nên catalog
  có thể thêm themes mà không làm hỏng các bản Titos cũ.
- Ảnh xem trước (preview) trong danh sách.
- Thanh tiến độ khi tải (gói hiện chỉ vài MB).
- Chưa thử trên Kindle thật. Trên giả lập: catalog phục vụ từ máy (tải, cập nhật 1.0.0 → 1.1.0, trang Downloads) và catalog thật trên GitHub, có ký (tải Wibu).
