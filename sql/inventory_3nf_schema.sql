-- ============================================================================
-- inventory_3nf_schema.sql
-- Thiết kế CSDL Chuẩn 3NF & Stored Procedure Giao dịch Quản lý Kho - Đơn hàng
-- ============================================================================

CREATE DATABASE IF NOT EXISTS erp_retail_inventory
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE erp_retail_inventory;

CREATE TABLE IF NOT EXISTS warehouse (
    warehouse_id INT NOT NULL AUTO_INCREMENT,
    warehouse_code VARCHAR(20) NOT NULL,
    warehouse_name VARCHAR(120) NOT NULL,
    address VARCHAR(255) NOT NULL,
    is_active TINYINT(1) NOT NULL DEFAULT 1,
    PRIMARY KEY (warehouse_id),
    UNIQUE KEY uq_warehouse_code (warehouse_code)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS supplier (
    supplier_id INT NOT NULL AUTO_INCREMENT,
    supplier_code VARCHAR(20) NOT NULL,
    supplier_name VARCHAR(150) NOT NULL,
    phone VARCHAR(20) NULL,
    email VARCHAR(120) NULL,
    PRIMARY KEY (supplier_id),
    UNIQUE KEY uq_supplier_code (supplier_code)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS product_category (
    category_id INT NOT NULL AUTO_INCREMENT,
    category_name VARCHAR(100) NOT NULL,
    PRIMARY KEY (category_id),
    UNIQUE KEY uq_category_name (category_name)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS product (
    product_id INT NOT NULL AUTO_INCREMENT,
    sku VARCHAR(30) NOT NULL,
    product_name VARCHAR(180) NOT NULL,
    category_id INT NOT NULL,
    unit_name VARCHAR(30) NOT NULL DEFAULT 'Cái',
    cost_price DECIMAL(15,2) NOT NULL DEFAULT 0,
    sale_price DECIMAL(15,2) NOT NULL DEFAULT 0,
    reorder_point INT NOT NULL DEFAULT 10,
    PRIMARY KEY (product_id),
    UNIQUE KEY uq_product_sku (sku),
    CONSTRAINT fk_product_category FOREIGN KEY (category_id) REFERENCES product_category (category_id),
    CONSTRAINT ck_product_prices CHECK (cost_price >= 0 AND sale_price >= 0 AND reorder_point >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS inventory_stock (
    warehouse_id INT NOT NULL,
    product_id INT NOT NULL,
    qty_on_hand INT NOT NULL DEFAULT 0,
    qty_reserved INT NOT NULL DEFAULT 0,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (warehouse_id, product_id),
    CONSTRAINT fk_stock_warehouse FOREIGN KEY (warehouse_id) REFERENCES warehouse (warehouse_id),
    CONSTRAINT fk_stock_product FOREIGN KEY (product_id) REFERENCES product (product_id),
    CONSTRAINT ck_stock_valid CHECK (qty_on_hand >= 0 AND qty_reserved >= 0 AND qty_on_hand >= qty_reserved)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS purchase_order (
    po_id BIGINT NOT NULL AUTO_INCREMENT,
    po_code VARCHAR(30) NOT NULL,
    supplier_id INT NOT NULL,
    warehouse_id INT NOT NULL,
    order_date DATE NOT NULL,
    status VARCHAR(25) NOT NULL DEFAULT 'DRAFT',
    PRIMARY KEY (po_id),
    UNIQUE KEY uq_po_code (po_code),
    CONSTRAINT fk_po_supplier FOREIGN KEY (supplier_id) REFERENCES supplier (supplier_id),
    CONSTRAINT fk_po_warehouse FOREIGN KEY (warehouse_id) REFERENCES warehouse (warehouse_id),
    CONSTRAINT ck_po_status CHECK (status IN ('DRAFT', 'APPROVED', 'RECEIVED', 'CANCELLED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS purchase_order_item (
    po_item_id BIGINT NOT NULL AUTO_INCREMENT,
    po_id BIGINT NOT NULL,
    product_id INT NOT NULL,
    ordered_qty INT NOT NULL,
    unit_cost DECIMAL(15,2) NOT NULL,
    PRIMARY KEY (po_item_id),
    UNIQUE KEY uq_po_product (po_id, product_id),
    CONSTRAINT fk_poi_po FOREIGN KEY (po_id) REFERENCES purchase_order (po_id) ON DELETE CASCADE,
    CONSTRAINT fk_poi_product FOREIGN KEY (product_id) REFERENCES product (product_id),
    CONSTRAINT ck_poi_qty CHECK (ordered_qty > 0 AND unit_cost >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sales_order (
    so_id BIGINT NOT NULL AUTO_INCREMENT,
    so_code VARCHAR(30) NOT NULL,
    customer_name VARCHAR(120) NOT NULL,
    customer_phone VARCHAR(20) NULL,
    warehouse_id INT NOT NULL,
    order_date DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(25) NOT NULL DEFAULT 'DRAFT',
    PRIMARY KEY (so_id),
    UNIQUE KEY uq_so_code (so_code),
    CONSTRAINT fk_so_warehouse FOREIGN KEY (warehouse_id) REFERENCES warehouse (warehouse_id),
    CONSTRAINT ck_so_status CHECK (status IN ('DRAFT', 'CONFIRMED', 'SHIPPED', 'CANCELLED'))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS sales_order_item (
    so_item_id BIGINT NOT NULL AUTO_INCREMENT,
    so_id BIGINT NOT NULL,
    product_id INT NOT NULL,
    ordered_qty INT NOT NULL,
    unit_price DECIMAL(15,2) NOT NULL,
    PRIMARY KEY (so_item_id),
    UNIQUE KEY uq_so_product (so_id, product_id),
    CONSTRAINT fk_soi_so FOREIGN KEY (so_id) REFERENCES sales_order (so_id) ON DELETE CASCADE,
    CONSTRAINT fk_soi_product FOREIGN KEY (product_id) REFERENCES product (product_id),
    CONSTRAINT ck_soi_qty CHECK (ordered_qty > 0 AND unit_price >= 0)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS stock_movement_log (
    movement_id BIGINT NOT NULL AUTO_INCREMENT,
    warehouse_id INT NOT NULL,
    product_id INT NOT NULL,
    movement_type VARCHAR(20) NOT NULL,     -- PO_RECEIPT / SO_SHIPMENT / ADJUSTMENT
    ref_code VARCHAR(30) NOT NULL,
    qty_change INT NOT NULL,
    balance_after INT NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (movement_id),
    KEY idx_movement_lookup (warehouse_id, product_id, created_at),
    CONSTRAINT fk_mov_warehouse FOREIGN KEY (warehouse_id) REFERENCES warehouse (warehouse_id),
    CONSTRAINT fk_mov_product FOREIGN KEY (product_id) REFERENCES product (product_id)
) ENGINE=InnoDB;

-- View Cảnh báo Mặt hàng chạm ngưỡng Đặt hàng bổ sung (Reorder Point Alert)
CREATE OR REPLACE VIEW vw_reorder_alerts AS
SELECT
    w.warehouse_code,
    w.warehouse_name,
    p.sku,
    p.product_name,
    s.qty_on_hand,
    s.qty_reserved,
    (s.qty_on_hand - s.qty_reserved) AS qty_available,
    p.reorder_point,
    (p.reorder_point * 2 - (s.qty_on_hand - s.qty_reserved)) AS suggested_order_qty
FROM inventory_stock s
JOIN warehouse w ON w.warehouse_id = s.warehouse_id
JOIN product p ON p.product_id = s.product_id
WHERE (s.qty_on_hand - s.qty_reserved) <= p.reorder_point;

-- Stored Procedure: Xác nhận Đơn bán hàng & Giữ chỗ Tồn kho an toàn Transaction
DELIMITER $$
CREATE PROCEDURE sp_confirm_sales_order(IN p_so_id BIGINT)
BEGIN
    DECLARE v_warehouse_id INT;
    DECLARE v_status VARCHAR(25);
    DECLARE v_shortage_count INT DEFAULT 0;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    SELECT warehouse_id, status
      INTO v_warehouse_id, v_status
      FROM sales_order
     WHERE so_id = p_so_id
       FOR UPDATE;

    IF v_status IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Đơn bán hàng không tồn tại.';
    END IF;

    IF v_status <> 'DRAFT' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Chỉ có thể xác nhận đơn hàng ở trạng thái DRAFT.';
    END IF;

    -- Khóa các dòng tồn kho tương ứng và kiểm tra thiếu hàng
    SELECT COUNT(*)
      INTO v_shortage_count
      FROM sales_order_item soi
      LEFT JOIN inventory_stock s
        ON s.warehouse_id = v_warehouse_id AND s.product_id = soi.product_id
     WHERE soi.so_id = p_so_id
       AND (COALESCE(s.qty_on_hand, 0) - COALESCE(s.qty_reserved, 0)) < soi.ordered_qty;

    IF v_shortage_count > 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Không đủ tồn kho khả dụng để xác nhận đơn hàng.';
    END IF;

    UPDATE inventory_stock s
      JOIN sales_order_item soi
        ON s.product_id = soi.product_id
       SET s.qty_reserved = s.qty_reserved + soi.ordered_qty
     WHERE s.warehouse_id = v_warehouse_id
       AND soi.so_id = p_so_id;

    UPDATE sales_order
       SET status = 'CONFIRMED'
     WHERE so_id = p_so_id;

    COMMIT;
END$$
DELIMITER ;
