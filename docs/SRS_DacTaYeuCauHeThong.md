# ĐẶC TẢ YÊU CẦU PHẦN MỀM (SRS)
## Hệ thống Quản lý Kho & Đơn hàng Bán lẻ (Retail Inventory & Order Management System)

**Người thực hiện:** Dương Thế Sang – Ngành Hệ thống thông tin, Đại học Cần Thơ

---

## 1. Mục tiêu & Phạm vi Hệ thống
Giải quyết tình trạng lệch số liệu tồn kho giữa bộ phận bán hàng và kho thực tế, ngăn chặn lỗi **bán vượt tồn kho khả dụng (Overselling)** khi có nhiều đơn hàng đồng thời, và tự động hóa cảnh báo bổ sung hàng hóa theo ngưỡng tồn tối thiểu (**Reorder Point – ROP**).

## 2. Danh mục Tác nhân (Actors)

| Mã Actor | Tên vai trò | Trách nhiệm chính |
| :--- | :--- | :--- |
| `ACT-01` | **Nhân viên Bán hàng** | Tra cứu tồn khả dụng (`Available = OnHand - Reserved`), tạo & xác nhận đơn bán hàng (`SO`). |
| `ACT-02` | **Nhân viên Mua hàng** | Theo dõi cảnh báo sắp hết hàng, lập đơn đặt mua nhà cung cấp (`PO`). |
| `ACT-03` | **Thủ kho** | Thực hiện nhập kho theo `PO`, xuất kho theo `SO`, kiểm kê định kỳ và đối chiếu thẻ kho. |
| `ACT-04` | **Quản lý Điều hành** | Theo dõi báo cáo vòng quay hàng tồn kho, giá trị tồn và nhật ký biến động (`Audit Trail`). |

---

## 3. Quy tắc Nghiệp vụ Cốt lõi (Business Rules)

- **BR-01 (Công thức tồn khả dụng):** Số lượng tồn khả dụng để bán được tính bằng `qty_available = qty_on_hand - qty_reserved`. Mọi giao dịch xác nhận đơn bán không được làm `qty_available < 0`.
- **BR-02 (Bất biến nhật ký thẻ kho):** Mọi thay đổi lên `qty_on_hand` phải sinh ra đúng một bản ghi đối ứng trong `STOCK_MOVEMENT_LOG` (không cho phép sửa/xóa dòng nhật ký đã ghi).
- **BR-03 (Kiểm soát đồng thời):** Khi xác nhận đơn bán hàng (`SO`), các dòng tồn kho liên quan phải được khóa bi quan (`SELECT ... FOR UPDATE`) theo thứ tự tăng dần của `product_id` để tránh Deadlock và Overselling.
- **BR-04 (Cảnh báo Reorder Point):** Khi `qty_on_hand - qty_reserved <= reorder_point`, mặt hàng tự động xuất hiện trong danh sách cảnh báo cần đặt mua bổ sung.

---

## 4. Đặc tả Use Case Tiêu biểu: `UC-03 – Xác nhận Đơn bán & Giữ chỗ Tồn kho`

- **Tác nhân chính:** Nhân viên Bán hàng (`ACT-01`)
- **Tiền điều kiện:** Đơn hàng ở trạng thái `DRAFT`, có ít nhất 1 dòng chi tiết hợp lệ (`qty > 0`).
- **Hậu điều kiện thành công:** Đơn hàng chuyển sang `CONFIRMED`, lượng `qty_reserved` tại kho xuất tăng tương ứng theo từng mặt hàng.
- **Luồng sự kiện chính (Main Flow):**
  1. Nhân viên Bán hàng chọn **Xác nhận đơn hàng** trên một đơn `DRAFT`.
  2. Hệ thống mở giao dịch CSDL (`START TRANSACTION`) và khóa các bản ghi tồn kho liên quan tại kho chỉ định.
  3. Hệ thống kiểm tra điều kiện `qty_on_hand - qty_reserved >= order_qty` cho từng mặt hàng trong đơn.
  4. Hệ thống cộng dồn `order_qty` vào `qty_reserved` và cập nhật trạng thái đơn sang `CONFIRMED`.
  5. Hệ thống `COMMIT` giao dịch và trả về thông báo xác nhận thành công.
- **Luồng ngoại lệ (Exception Flow E1 – Không đủ tồn khả dụng):**
  - Tại bước 3, nếu bất kỳ mặt hàng nào thiếu tồn khả dụng, hệ thống `ROLLBACK` toàn bộ giao dịch, giữ nguyên trạng thái `DRAFT` và hiển thị mã sản phẩm thiếu kèm số lượng khả dụng hiện tại.

---

## 5. Sơ đồ Tuần tự Xử lý Đơn hàng (Sequence Diagram)

```mermaid
sequenceDiagram
    actor Sales as Nhân viên Bán hàng
    participant App as Order Service
    participant DB as MySQL (InnoDB)

    Sales->>App: Yêu cầu xác nhận đơn hàng (SO_ID)
    App->>DB: START TRANSACTION
    App->>DB: SELECT qty_on_hand, qty_reserved FROM inventory_stock FOR UPDATE
    alt Đủ tồn khả dụng cho mọi dòng hàng
        App->>DB: UPDATE inventory_stock SET qty_reserved = qty_reserved + order_qty
        App->>DB: UPDATE sales_order SET status = 'CONFIRMED'
        App->>DB: COMMIT
        App-->>Sales: Xác nhận đơn thành công & giữ chỗ kho
    else Thiếu hàng ở ít nhất 1 mặt hàng
        App->>DB: ROLLBACK
        App-->>Sales: Từ chối xác nhận & báo chi tiết mã hàng thiếu
    end
```
