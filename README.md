# Phân tích & Thiết kế Hệ thống Thông tin Quản lý Kho và Đơn hàng Bán lẻ

Dự án mẫu chuyên sâu về **Phân tích Nghiệp vụ & Thiết kế Hệ thống Thông tin (Business Analysis / System Analysis & Design)** cho bài toán quản lý chuỗi cung ứng nội bộ: **Mua hàng (PO) – Quản lý Tồn kho Đa kho – Xử lý Đơn bán hàng (SO) – Cảnh báo Tồn tối thiểu (Reorder Point)**.

- **Tác giả:** Dương Thế Sang – Ngành Hệ thống thông tin, Đại học Cần Thơ (CTU)
- **Trọng tâm kỹ năng:** Khảo sát & Đặc tả Yêu cầu (SRS), Mô hình hóa Quy trình Nghiệp vụ (BPMN/Flow), Thiết kế CSDL chuẩn 3NF, Kiểm soát toàn vẹn tồn kho bằng Transaction & Trigger.

---

## 1. Luồng Quy trình Nghiệp vụ Tổng thể (End-to-End Flow)

```mermaid
flowchart TD
    SUP["Nhà cung cấp"] -->|"Giao hàng theo PO"| GRN["Thủ kho: Nhập kho & Kiểm đếm"]
    GRN -->|"Cập nhật +Tồn thực tế & Ghi thẻ kho"| INV[("Tồn kho Đa kho\nINVENTORY_STOCK")]
    CUS["Khách hàng / Kênh bán"] -->|"Tạo đơn đặt hàng (SO)"| CHECK{"Kiểm tra Tồn khả dụng\n(OnHand - Reserved >= Qty)?"}
    CHECK -->|"Đủ hàng"| RES["Giữ chỗ tồn kho (Reserved)\n& Duyệt phiếu xuất"]
    CHECK -->|"Thiếu hàng"| BACK["Báo thiếu & Đề xuất lập PO mua hàng"]
    RES -->|"Xuất kho giao hàng"| SHIP["Trừ tồn thực tế & Ghi sổ nhật ký kho"]
    SHIP --> ROP{"Tồn khả dụng <=\nĐịnh mức tối thiểu (ROP)?"}
    ROP -->|"Có"| ALERT["Phát cảnh báo nhập hàng tự động"]
    ROP -->|"Không"| DONE["Hoàn tất chu trình đơn hàng"]
```

---

## 2. Cấu trúc Hồ sơ Thiết kế Hệ thống

- `docs/SRS_DacTaYeuCauHeThong.md`:
  - Xác định các bên liên quan (**Actors**: Quản lý mua hàng, Thủ kho, Nhân viên bán hàng, Kế toán kho).
  - Đặc tả Yêu cầu Chức năng (**FR01 – FR10**), Yêu cầu Phi chức năng (**NFR01 – NFR05**) và Quy tắc Nghiệp vụ (**BR01 – BR06**).
  - Đặc tả chi tiết Use Case chính (*Duyệt đơn bán hàng & giữ chỗ tồn kho chống bán vượt tồn*).
- `sql/inventory_3nf_schema.sql`:
  - Thiết kế 10 bảng CSDL chuẩn hóa **3NF** trên MySQL/MariaDB.
  - Cài đặt **Stored Procedure giao dịch (`sp_confirm_sales_order`)** sử dụng khóa dòng `SELECT ... FOR UPDATE` chống xung đột đồng thời (Race Condition / Overselling) và tự động ghi nhật ký thẻ kho (`STOCK_MOVEMENT_LOG`).
