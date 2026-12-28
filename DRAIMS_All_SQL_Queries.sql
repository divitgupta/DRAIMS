-- ==========================================================================
--  DRAIMS: Disaster Resource Allocation and Dynamic Inventory Management System
--  Every SQL statement used in the project, in one file
--  Database Management Systems (CD252IA) mini project, Dept. of CSE, RVCE, 2026-27
-- ==========================================================================
--
--  PART 1  The database: 11 tables, 1 function, 4 stored procedures, 6 triggers,
--          4 views and the demo data (same as DRAIMS_database.sql)
--  PART 2  Restricted MySQL account used by the web app (create_app_user.sql)
--  PART 3  Queries the web application runs, page by page (draims_app/app.py)
--  PART 4  Query bank Q1-Q17 (midterm report, section 8.4)
--  PART 5  Constraint and trigger tests N1-N14 (every statement must be REJECTED)
--  PART 6  Stored programs in action P1-P7, including the two-user concurrency test
--  PART 7  Backup and restore check
--  PART 8  Checks used by the automated web tests (tests/test_forms_security.py)
--
--  How to use this file
--  * Do not run the whole file at once. Run PART 1 to build the database, then copy
--    the statements you want into the MySQL client or MySQL Workbench.
--  * PART 3 and PART 8 keep the %s placeholders exactly as in the Python code: PyMySQL
--    sends the values separately, which is what stops SQL injection. To try one by
--    hand, replace each %s with a value.
--  * PARTS 5-7 change data. Run them on a fresh database, then run PART 1 again.
--  * Every statement in this file was run on MySQL 26.7.0 on 25-11-2026; the row
--    counts and error messages in the comments are from that run on the demo data.


-- ==========================================================================
--  PART 1. THE DATABASE (same as DRAIMS_database.sql)
--  Creates the draims database from scratch. WARNING: drops any existing draims database.
--  Run with:  mysql -u root -p < DRAIMS_database.sql
-- ==========================================================================

-- =====================================================================
--  Disaster Resource Allocation and Dynamic Inventory Management System
--  (DRAIMS) - MySQL database script
--  Course : Database Management Systems (CD252IA) - Mini Project, RVCE
--  Needs  : MySQL Community Server 8.0.16 or later. Runs fully offline.
--  Run    : mysql -u root -p < DRAIMS_database.sql
--  Builds : 11 tables, 1 function, 4 procedures, 6 triggers, 4 views
--           and a simulated flood scenario for testing.
-- =====================================================================

DROP DATABASE IF EXISTS draims;
CREATE DATABASE draims CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE draims;

-- =====================================================================
-- 1. TABLES
-- =====================================================================

CREATE TABLE app_user (
  user_id        INT           AUTO_INCREMENT PRIMARY KEY,
  full_name      VARCHAR(80)   NOT NULL,
  username       VARCHAR(30)   NOT NULL UNIQUE,
  password_hash  VARCHAR(255)  NOT NULL,
  role           ENUM('ADMIN','COORDINATOR','WAREHOUSE_MANAGER','FIELD_OFFICER') NOT NULL
);

CREATE TABLE disaster (
  disaster_id    INT           AUTO_INCREMENT PRIMARY KEY,
  disaster_name  VARCHAR(100)  NOT NULL,
  disaster_type  ENUM('FLOOD','CYCLONE','EARTHQUAKE','LANDSLIDE','DROUGHT','FIRE','OTHER') NOT NULL,
  start_date     DATE          NOT NULL,
  status         ENUM('ACTIVE','CLOSED') NOT NULL DEFAULT 'ACTIVE'
);

-- an area affected by one disaster
CREATE TABLE zone (
  zone_id              INT          AUTO_INCREMENT PRIMARY KEY,
  disaster_id          INT          NOT NULL,
  zone_name            VARCHAR(80)  NOT NULL,
  district             VARCHAR(50)  NOT NULL,
  affected_population  INT          NOT NULL,
  damage_level         TINYINT      NOT NULL,
  CONSTRAINT uq_zone          UNIQUE (disaster_id, zone_name),
  CONSTRAINT chk_zone_pop     CHECK (affected_population >= 0),
  CONSTRAINT chk_zone_damage  CHECK (damage_level BETWEEN 1 AND 5),
  CONSTRAINT fk_zone_disaster FOREIGN KEY (disaster_id) REFERENCES disaster (disaster_id)
);

CREATE TABLE warehouse (
  warehouse_id    INT          AUTO_INCREMENT PRIMARY KEY,
  warehouse_name  VARCHAR(80)  NOT NULL UNIQUE,
  district        VARCHAR(50)  NOT NULL,
  phone           CHAR(10)     NOT NULL,
  CONSTRAINT chk_wh_phone CHECK (phone REGEXP '^[6-9][0-9]{9}$')
);

CREATE TABLE item (
  item_id    INT          AUTO_INCREMENT PRIMARY KEY,
  item_name  VARCHAR(80)  NOT NULL UNIQUE,
  category   ENUM('FOOD','WATER','MEDICAL','SHELTER','HYGIENE') NOT NULL,
  unit       VARCHAR(20)  NOT NULL
);

-- M:N "STOCKS" between WAREHOUSE and ITEM: the live stock level
CREATE TABLE inventory (
  warehouse_id   INT  NOT NULL,
  item_id        INT  NOT NULL,
  quantity       INT  NOT NULL DEFAULT 0,
  reorder_level  INT  NOT NULL DEFAULT 0,
  PRIMARY KEY (warehouse_id, item_id),
  CONSTRAINT chk_inv_qty     CHECK (quantity >= 0),
  CONSTRAINT chk_inv_reorder CHECK (reorder_level >= 0),
  CONSTRAINT fk_inv_wh   FOREIGN KEY (warehouse_id) REFERENCES warehouse (warehouse_id),
  CONSTRAINT fk_inv_item FOREIGN KEY (item_id)      REFERENCES item (item_id)
);

CREATE TABLE donor (
  donor_id    INT           AUTO_INCREMENT PRIMARY KEY,
  donor_name  VARCHAR(100)  NOT NULL,
  donor_type  ENUM('INDIVIDUAL','NGO','CORPORATE','GOVERNMENT') NOT NULL,
  phone       CHAR(10)      NULL,
  CONSTRAINT chk_donor_phone CHECK (phone IS NULL OR phone REGEXP '^[6-9][0-9]{9}$')
);

-- one item received from one donor at one warehouse
CREATE TABLE donation (
  donation_id    INT   AUTO_INCREMENT PRIMARY KEY,
  donor_id       INT   NOT NULL,
  warehouse_id   INT   NOT NULL,
  item_id        INT   NOT NULL,
  quantity       INT   NOT NULL,
  donation_date  DATE  NOT NULL,
  CONSTRAINT chk_don_qty  CHECK (quantity > 0),
  CONSTRAINT fk_don_donor FOREIGN KEY (donor_id)     REFERENCES donor (donor_id),
  CONSTRAINT fk_don_wh    FOREIGN KEY (warehouse_id) REFERENCES warehouse (warehouse_id),
  CONSTRAINT fk_don_item  FOREIGN KEY (item_id)      REFERENCES item (item_id)
);

CREATE TABLE relief_request (
  request_id    INT       AUTO_INCREMENT PRIMARY KEY,
  zone_id       INT       NOT NULL,
  raised_by     INT       NOT NULL,
  request_date  DATETIME  NOT NULL DEFAULT CURRENT_TIMESTAMP,
  urgency       TINYINT   NOT NULL,
  status        ENUM('PENDING','PARTIAL','ALLOCATED','DELIVERED','CANCELLED') NOT NULL DEFAULT 'PENDING',
  CONSTRAINT chk_req_urgency CHECK (urgency BETWEEN 1 AND 5),
  CONSTRAINT fk_req_zone FOREIGN KEY (zone_id)   REFERENCES zone (zone_id),
  CONSTRAINT fk_req_user FOREIGN KEY (raised_by) REFERENCES app_user (user_id)
);

-- M:N "REQUESTS" between RELIEF_REQUEST and ITEM
CREATE TABLE request_item (
  request_id     INT  NOT NULL,
  item_id        INT  NOT NULL,
  qty_requested  INT  NOT NULL,
  PRIMARY KEY (request_id, item_id),
  CONSTRAINT chk_ri_qty CHECK (qty_requested > 0),
  CONSTRAINT fk_ri_req  FOREIGN KEY (request_id) REFERENCES relief_request (request_id) ON DELETE CASCADE,
  CONSTRAINT fk_ri_item FOREIGN KEY (item_id)    REFERENCES item (item_id)
);

-- stock given from one warehouse to one line of a request
CREATE TABLE allocation (
  allocation_id  INT       AUTO_INCREMENT PRIMARY KEY,
  request_id     INT       NOT NULL,
  item_id        INT       NOT NULL,
  warehouse_id   INT       NOT NULL,
  quantity       INT       NOT NULL,
  allocated_on   DATETIME  NOT NULL DEFAULT CURRENT_TIMESTAMP,
  status         ENUM('ALLOCATED','DISPATCHED','DELIVERED','CANCELLED') NOT NULL DEFAULT 'ALLOCATED',
  CONSTRAINT chk_alloc_qty   CHECK (quantity > 0),
  -- the item must be on the request, and the warehouse must stock the item
  CONSTRAINT fk_alloc_line  FOREIGN KEY (request_id, item_id)
                            REFERENCES request_item (request_id, item_id),
  CONSTRAINT fk_alloc_stock FOREIGN KEY (warehouse_id, item_id)
                            REFERENCES inventory (warehouse_id, item_id)
);

DELIMITER $$

-- =====================================================================
-- 2. FUNCTION: priority score (0-100) of a relief request
--    35% damage level + 30% urgency + 20% affected population
--    (full marks at 10,000 people) + 15% waiting time (full marks at 48 h)
-- =====================================================================
CREATE FUNCTION fn_priority_score (p_request_id INT)
RETURNS DECIMAL(5,2)
NOT DETERMINISTIC READS SQL DATA
BEGIN
  DECLARE v_damage, v_urgency, v_people INT;
  DECLARE v_hours DECIMAL(10,2);

  SELECT z.damage_level, r.urgency, z.affected_population,
         TIMESTAMPDIFF(MINUTE, r.request_date, NOW()) / 60
    INTO v_damage, v_urgency, v_people, v_hours
    FROM relief_request r
    JOIN zone z ON z.zone_id = r.zone_id
   WHERE r.request_id = p_request_id;

  RETURN ROUND(100 * ( 0.35 * v_damage / 5
                     + 0.30 * v_urgency / 5
                     + 0.20 * LEAST(v_people / 10000, 1)
                     + 0.15 * LEAST(GREATEST(v_hours, 0) / 48, 1) ), 2);
END$$

-- =====================================================================
-- 3. STORED PROCEDURES
-- =====================================================================

-- Sets a request's status from its allocations (called by triggers).
CREATE PROCEDURE sp_refresh_request_status (IN p_request_id INT)
BEGIN
  DECLARE v_requested, v_allocated, v_delivered INT DEFAULT 0;

  SELECT COALESCE(SUM(qty_requested), 0) INTO v_requested
    FROM request_item WHERE request_id = p_request_id;

  SELECT COALESCE(SUM(quantity), 0),
         COALESCE(SUM(CASE WHEN status = 'DELIVERED' THEN quantity ELSE 0 END), 0)
    INTO v_allocated, v_delivered
    FROM allocation
   WHERE request_id = p_request_id AND status <> 'CANCELLED';

  UPDATE relief_request
     SET status = CASE
                    WHEN v_allocated = 0            THEN 'PENDING'
                    WHEN v_allocated < v_requested  THEN 'PARTIAL'
                    WHEN v_delivered = v_requested  THEN 'DELIVERED'
                    ELSE 'ALLOCATED'
                  END
   WHERE request_id = p_request_id AND status <> 'CANCELLED';
END$$

-- Allocates the unmet quantity of each item of one request.
-- Rule: a warehouse in the same district first, then the one with most stock.
CREATE PROCEDURE sp_allocate_request (IN p_request_id INT)
BEGIN
  DECLARE v_district VARCHAR(50);
  DECLARE v_item, v_unmet INT;
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE cur_items CURSOR FOR
    SELECT ri.item_id,
           ri.qty_requested - COALESCE((SELECT SUM(a.quantity) FROM allocation a
                                         WHERE a.request_id = ri.request_id
                                           AND a.item_id = ri.item_id
                                           AND a.status <> 'CANCELLED'), 0)
      FROM request_item ri
     WHERE ri.request_id = p_request_id;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;

  START TRANSACTION;
  SELECT z.district INTO v_district
    FROM relief_request r JOIN zone z ON z.zone_id = r.zone_id
   WHERE r.request_id = p_request_id AND r.status IN ('PENDING', 'PARTIAL');
  IF v_district IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Request is not open for allocation';
  END IF;
  SET v_done = FALSE;

  OPEN cur_items;
  item_loop: LOOP
    FETCH cur_items INTO v_item, v_unmet;
    IF v_done THEN LEAVE item_loop; END IF;
    IF v_unmet > 0 THEN
      BEGIN
        DECLARE v_wh, v_stock INT;
        DECLARE v_wh_done BOOLEAN DEFAULT FALSE;
        DECLARE cur_wh CURSOR FOR
          SELECT i.warehouse_id, i.quantity
            FROM inventory i JOIN warehouse w ON w.warehouse_id = i.warehouse_id
           WHERE i.item_id = v_item AND i.quantity > 0
           ORDER BY (w.district = v_district) DESC, i.quantity DESC;
        DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_wh_done = TRUE;

        OPEN cur_wh;
        wh_loop: LOOP
          FETCH cur_wh INTO v_wh, v_stock;
          IF v_wh_done OR v_unmet = 0 THEN LEAVE wh_loop; END IF;
          INSERT INTO allocation (request_id, item_id, warehouse_id, quantity)
          VALUES (p_request_id, v_item, v_wh, LEAST(v_stock, v_unmet));
          SET v_unmet = v_unmet - LEAST(v_stock, v_unmet);
        END LOOP;
        CLOSE cur_wh;
      END;
    END IF;
  END LOOP;
  CLOSE cur_items;
  COMMIT;
END$$

-- Allocates every open request of active disasters, highest priority first.
CREATE PROCEDURE sp_allocate_pending ()
BEGIN
  DECLARE v_request INT;
  DECLARE v_done BOOLEAN DEFAULT FALSE;
  DECLARE cur_requests CURSOR FOR
    SELECT r.request_id
      FROM relief_request r
      JOIN zone z     ON z.zone_id = r.zone_id
      JOIN disaster d ON d.disaster_id = z.disaster_id
     WHERE r.status IN ('PENDING', 'PARTIAL') AND d.status = 'ACTIVE'
     ORDER BY fn_priority_score(r.request_id) DESC, r.request_date;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

  OPEN cur_requests;
  request_loop: LOOP
    FETCH cur_requests INTO v_request;
    IF v_done THEN LEAVE request_loop; END IF;
    CALL sp_allocate_request(v_request);
  END LOOP;
  CLOSE cur_requests;
END$$

-- Cancels a request; stock that has not left the warehouse goes back.
CREATE PROCEDURE sp_cancel_request (IN p_request_id INT)
BEGIN
  DECLARE EXIT HANDLER FOR SQLEXCEPTION BEGIN ROLLBACK; RESIGNAL; END;
  START TRANSACTION;
  IF EXISTS (SELECT 1 FROM allocation
              WHERE request_id = p_request_id AND status IN ('DISPATCHED', 'DELIVERED')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock for this request is already dispatched';
  END IF;
  UPDATE allocation SET status = 'CANCELLED'
   WHERE request_id = p_request_id AND status = 'ALLOCATED';
  UPDATE relief_request SET status = 'CANCELLED' WHERE request_id = p_request_id;
  COMMIT;
END$$

-- =====================================================================
-- 4. TRIGGERS
-- =====================================================================

-- T1 a donation adds to the warehouse stock immediately
CREATE TRIGGER trg_donation_ai AFTER INSERT ON donation
FOR EACH ROW
BEGIN
  INSERT INTO inventory (warehouse_id, item_id, quantity)
  VALUES (NEW.warehouse_id, NEW.item_id, NEW.quantity)
  ON DUPLICATE KEY UPDATE quantity = quantity + NEW.quantity;
END$$

-- T2 requests only for active disasters, only by field officers or coordinators
CREATE TRIGGER trg_request_bi BEFORE INSERT ON relief_request
FOR EACH ROW
BEGIN
  DECLARE v_status VARCHAR(10);
  DECLARE v_role VARCHAR(20);
  SELECT d.status INTO v_status
    FROM zone z JOIN disaster d ON d.disaster_id = z.disaster_id
   WHERE z.zone_id = NEW.zone_id;
  SELECT role INTO v_role FROM app_user WHERE user_id = NEW.raised_by;
  IF v_status <> 'ACTIVE' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Requests can be raised only for active disasters';
  END IF;
  IF v_role NOT IN ('FIELD_OFFICER', 'COORDINATOR') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Only field officers or coordinators can raise requests';
  END IF;
  SET NEW.status = 'PENDING';
END$$

-- T3 never allocate more than is requested or more than is in stock
CREATE TRIGGER trg_allocation_bi BEFORE INSERT ON allocation
FOR EACH ROW
BEGIN
  DECLARE v_status VARCHAR(20);
  DECLARE v_requested, v_already, v_stock INT DEFAULT 0;

  SELECT status INTO v_status FROM relief_request WHERE request_id = NEW.request_id;
  IF v_status NOT IN ('PENDING', 'PARTIAL') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Request is not open for allocation';
  END IF;

  SELECT COALESCE(SUM(qty_requested), 0) INTO v_requested
    FROM request_item WHERE request_id = NEW.request_id AND item_id = NEW.item_id;
  IF v_requested = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This item is not part of the request';
  END IF;
  SELECT COALESCE(SUM(quantity), 0) INTO v_already
    FROM allocation
   WHERE request_id = NEW.request_id AND item_id = NEW.item_id AND status <> 'CANCELLED';
  IF v_already + NEW.quantity > v_requested THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Allocation exceeds the unmet quantity of the request';
  END IF;

  -- lock the stock row so two coordinators cannot take the same units
  SELECT COALESCE(SUM(quantity), 0) INTO v_stock
    FROM inventory WHERE warehouse_id = NEW.warehouse_id AND item_id = NEW.item_id
     FOR UPDATE;
  IF NEW.quantity > v_stock THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Not enough stock in the warehouse';
  END IF;
  SET NEW.status = 'ALLOCATED';
END$$

-- T4 take the stock out and refresh the request status
CREATE TRIGGER trg_allocation_ai AFTER INSERT ON allocation
FOR EACH ROW
BEGIN
  UPDATE inventory SET quantity = quantity - NEW.quantity
   WHERE warehouse_id = NEW.warehouse_id AND item_id = NEW.item_id;
  CALL sp_refresh_request_status(NEW.request_id);
END$$

-- T5 allowed changes: ALLOCATED -> DISPATCHED / CANCELLED, DISPATCHED -> DELIVERED
CREATE TRIGGER trg_allocation_bu BEFORE UPDATE ON allocation
FOR EACH ROW
BEGIN
  IF NEW.request_id <> OLD.request_id OR NEW.item_id <> OLD.item_id
     OR NEW.warehouse_id <> OLD.warehouse_id OR NEW.quantity <> OLD.quantity THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An allocation cannot be edited; cancel it and allocate again';
  END IF;
  IF NEW.status <> OLD.status AND NOT (
       (OLD.status = 'ALLOCATED'  AND NEW.status IN ('DISPATCHED', 'CANCELLED')) OR
       (OLD.status = 'DISPATCHED' AND NEW.status = 'DELIVERED')) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid allocation status change';
  END IF;
END$$

-- T6 a cancelled allocation returns its stock; any change refreshes the request
CREATE TRIGGER trg_allocation_au AFTER UPDATE ON allocation
FOR EACH ROW
BEGIN
  IF NEW.status = 'CANCELLED' AND OLD.status = 'ALLOCATED' THEN
    UPDATE inventory SET quantity = quantity + NEW.quantity
     WHERE warehouse_id = NEW.warehouse_id AND item_id = NEW.item_id;
  END IF;
  IF NEW.status <> OLD.status THEN
    CALL sp_refresh_request_status(NEW.request_id);
  END IF;
END$$

DELIMITER ;

-- =====================================================================
-- 5. VIEWS
-- =====================================================================

-- stock of every warehouse-item pair with a reorder flag
CREATE VIEW v_stock_status AS
SELECT w.warehouse_name, i.item_name, i.unit, inv.quantity, inv.reorder_level,
       IF(inv.quantity < inv.reorder_level, 'REORDER', 'OK') AS stock_status
  FROM inventory inv
  JOIN warehouse w ON w.warehouse_id = inv.warehouse_id
  JOIN item i      ON i.item_id = inv.item_id;

-- only the rows that need restocking
CREATE VIEW v_low_stock AS
SELECT warehouse_name, item_name, quantity, reorder_level
  FROM v_stock_status
 WHERE stock_status = 'REORDER';

-- each request with its priority score and how much of it is covered
CREATE VIEW v_request_summary AS
SELECT r.request_id, z.zone_name, d.disaster_name, r.urgency, r.status, r.request_date,
       fn_priority_score(r.request_id) AS priority_score,
       rq.requested,
       COALESCE(al.allocated, 0) AS allocated,
       ROUND(100 * COALESCE(al.allocated, 0) / rq.requested, 1) AS fulfilment_pct
  FROM relief_request r
  JOIN zone z     ON z.zone_id = r.zone_id
  JOIN disaster d ON d.disaster_id = z.disaster_id
  JOIN (SELECT request_id, SUM(qty_requested) AS requested
          FROM request_item GROUP BY request_id) rq ON rq.request_id = r.request_id
  LEFT JOIN (SELECT request_id, SUM(quantity) AS allocated
               FROM allocation WHERE status <> 'CANCELLED'
              GROUP BY request_id) al ON al.request_id = r.request_id;

-- demand still not covered, per item, for open requests
CREATE VIEW v_unmet_demand AS
SELECT i.item_name,
       SUM(ri.qty_requested)                             AS requested,
       SUM(COALESCE(al.allocated, 0))                    AS allocated,
       SUM(ri.qty_requested - COALESCE(al.allocated, 0)) AS unmet
  FROM request_item ri
  JOIN relief_request r ON r.request_id = ri.request_id
                       AND r.status IN ('PENDING', 'PARTIAL', 'ALLOCATED')
  JOIN item i ON i.item_id = ri.item_id
  LEFT JOIN (SELECT request_id, item_id, SUM(quantity) AS allocated
               FROM allocation WHERE status <> 'CANCELLED'
              GROUP BY request_id, item_id) al
         ON al.request_id = ri.request_id AND al.item_id = ri.item_id
 GROUP BY i.item_name;

-- =====================================================================
-- 6. SIMULATED SCENARIO (test data). Dates are relative to the day the
--    script runs. Demo login for every user: password Relief@2026
-- =====================================================================
SET @today = CURDATE();
SET @now   = NOW();

INSERT INTO app_user (full_name, username, password_hash, role) VALUES
 ('System Administrator', 'admin',          'pbkdf2:sha256:600000$aaxGGykd22Hqyz6o$0bd00210fb5cc93b1b36a9d53cd69a63aa28e0160f74aeeee951c7c25d95b3de', 'ADMIN'),
 ('Ananya Rao',           'coord.kodagu',   'pbkdf2:sha256:600000$X1ym3AOPt5HQvzZW$a2615c74415df3b0ee313a032e07b32a7abbc65bd37ed273500a1b41e2653edc', 'COORDINATOR'),
 ('Imran Sheikh',         'coord.belagavi', 'pbkdf2:sha256:600000$DWFF1tL902UlsgaL$26052ae5072000a359601e00032b378067860dbcdfd07144de296eae475023e2', 'COORDINATOR'),
 ('Prakash Gowda',        'wm.madikeri',    'pbkdf2:sha256:600000$nCnKPSiw6CNseeMW$9ba4ab2eb3ba4b001bb496a30da90485000db7eee13d9673da7b1c4066717672', 'WAREHOUSE_MANAGER'),
 ('Lakshmi Narayan',      'wm.mysuru',      'pbkdf2:sha256:600000$PymeShEOYYNomDAc$68629a0aaeb0e333a0db32537cd540980c55f4108787179494306af2e7bc3f4c', 'WAREHOUSE_MANAGER'),
 ('Santosh Patil',        'wm.belagavi',    'pbkdf2:sha256:600000$dvVb40EVnXqwxQp9$a42e515eae02277b0cf9293727ffb9a230c9489b4e8770d0f4ca51173b7f6cb3', 'WAREHOUSE_MANAGER'),
 ('Kavya Poonacha',       'fo.kodagu',      'pbkdf2:sha256:600000$gfwl3SN73sk4txdq$0a49cd078bbda883d7e68150cf3db9eb5cb4cb9db5ff5e6ebdae2d772bedf8b0', 'FIELD_OFFICER'),
 ('Rahul Kulkarni',       'fo.belagavi',    'pbkdf2:sha256:600000$8wXLerMfF1BBHcay$2c341a2409f6de20699fa1aa23ac3e6d69f87652d849f1b9b820a287ad9e4939', 'FIELD_OFFICER');

INSERT INTO disaster (disaster_name, disaster_type, start_date) VALUES
 ('Udupi Coastal Cyclone', 'CYCLONE', @today - INTERVAL 25 DAY),
 ('Kodagu Flash Floods',   'FLOOD',   @today - INTERVAL 14 DAY),
 ('Krishna River Floods',  'FLOOD',   @today - INTERVAL 9 DAY);

INSERT INTO zone (disaster_id, zone_name, district, affected_population, damage_level) VALUES
 (1, 'Malpe Coast',   'Udupi',     2000, 2),
 (2, 'Madikeri Town', 'Kodagu',   12000, 5),
 (2, 'Virajpet',      'Kodagu',    6500, 3),
 (2, 'Somwarpet',     'Kodagu',    5200, 4),
 (2, 'Kushalnagar',   'Kodagu',    3000, 2),
 (3, 'Athani',        'Belagavi', 15000, 4),
 (3, 'Chikkodi',      'Belagavi',  9000, 3),
 (3, 'Gokak',         'Belagavi',  4500, 2);

INSERT INTO warehouse (warehouse_name, district, phone) VALUES
 ('Madikeri Relief Depot',       'Kodagu',   '9845100001'),
 ('Mysuru Central Warehouse',    'Mysuru',   '9845100002'),
 ('Belagavi District Warehouse', 'Belagavi', '9845100003');

INSERT INTO item (item_name, category, unit) VALUES
 ('Rice Bag 25 kg',             'FOOD',    'bag'),
 ('Ready-to-Eat Meal Pack',     'FOOD',    'packet'),
 ('Drinking Water 1 L',         'WATER',   'bottle'),
 ('Water Purification Tablets', 'WATER',   'strip'),
 ('ORS Sachet',                 'MEDICAL', 'sachet'),
 ('First Aid Kit',              'MEDICAL', 'kit'),
 ('Tarpaulin Sheet',            'SHELTER', 'piece'),
 ('Blanket',                    'SHELTER', 'piece'),
 ('Family Hygiene Kit',         'HYGIENE', 'kit');

-- reorder levels for every warehouse-item pair (stock starts at zero)
INSERT INTO inventory (warehouse_id, item_id, reorder_level) VALUES
 (1, 1,  20), (1, 2,  800), (1, 3, 1500), (1, 4,  300), (1, 5,  500),
 (1, 6,  40), (1, 7,  100), (1, 8,  200), (1, 9,  100),
 (2, 1, 100), (2, 2, 2000), (2, 3, 4000), (2, 4, 1000), (2, 5, 2000),
 (2, 6, 100), (2, 7,  300), (2, 8,  500), (2, 9,  300),
 (3, 1,  50), (3, 2, 1500), (3, 3, 3000), (3, 4,  800), (3, 5, 1500),
 (3, 6,  50), (3, 7,  150), (3, 8,  400), (3, 9,  300);

INSERT INTO donor (donor_name, donor_type, phone) VALUES
 ('State Disaster Response Fund', 'GOVERNMENT', NULL),
 ('Sahaya Relief Foundation',     'NGO',        '9900011122'),
 ('GreenLeaf Foods Pvt Ltd',      'CORPORATE',  '9900033344'),
 ('Medicare Distributors',        'CORPORATE',  '9900055566'),
 ('Ravi Kumar',                   'INDIVIDUAL', '9900077788'),
 ('Jal Seva Trust',               'NGO',        '9900099900');

-- ---- Udupi cyclone (handled and closed) ------------------------------
INSERT INTO donation (donor_id, warehouse_id, item_id, quantity, donation_date) VALUES
 (2, 2, 7, 600, @today - INTERVAL 26 DAY),
 (2, 2, 8, 800, @today - INTERVAL 26 DAY);

SET TIMESTAMP = UNIX_TIMESTAMP(TIMESTAMP(@today - INTERVAL 24 DAY, '09:00:00'));
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (1, 2, 3);       -- request 1
INSERT INTO request_item VALUES (1, 7, 150), (1, 8, 300);
SET TIMESTAMP = UNIX_TIMESTAMP(TIMESTAMP(@today - INTERVAL 24 DAY, '11:00:00'));
CALL sp_allocate_request(1);
UPDATE allocation SET status = 'DISPATCHED' WHERE request_id = 1;
UPDATE allocation SET status = 'DELIVERED'  WHERE request_id = 1;
UPDATE disaster SET status = 'CLOSED' WHERE disaster_id = 1;

-- ---- donations for the floods ----------------------------------------
INSERT INTO donation (donor_id, warehouse_id, item_id, quantity, donation_date) VALUES
 (1, 2, 1,   600, @today - INTERVAL 12 DAY),
 (1, 2, 3, 12000, @today - INTERVAL 12 DAY),
 (1, 2, 4,  5000, @today - INTERVAL 12 DAY),
 (1, 2, 9,  1200, @today - INTERVAL 12 DAY),
 (1, 2, 8,  2000, @today - INTERVAL 12 DAY),
 (3, 2, 2,  9000, @today - INTERVAL 11 DAY),
 (4, 2, 5,  6000, @today - INTERVAL 10 DAY),
 (4, 2, 6,   400, @today - INTERVAL 10 DAY),
 (2, 1, 2,  2500, @today - INTERVAL 10 DAY),
 (2, 1, 5,  1500, @today - INTERVAL 10 DAY),
 (2, 1, 6,   120, @today - INTERVAL 10 DAY),
 (2, 1, 7,   450, @today - INTERVAL 10 DAY),
 (2, 1, 8,   800, @today - INTERVAL 10 DAY),
 (6, 1, 3,  5500, @today - INTERVAL 9 DAY),
 (1, 3, 3,  9000, @today - INTERVAL 8 DAY),
 (1, 3, 2,  7500, @today - INTERVAL 8 DAY),
 (1, 3, 4,  2500, @today - INTERVAL 8 DAY),
 (1, 3, 9,   600, @today - INTERVAL 8 DAY),
 (5, 3, 8,   300, @today - INTERVAL 7 DAY),
 (4, 3, 5,  2500, @today - INTERVAL 6 DAY);

-- ---- last 30 hours: field requests ------------------------------------
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 30 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (2, 7, 5);       -- request 2
INSERT INTO request_item VALUES (2, 3, 3000), (2, 2, 2000), (2, 6, 60);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 28 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (4, 7, 4);       -- request 3
INSERT INTO request_item VALUES (3, 7, 400), (3, 8, 700), (3, 1, 120);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 26 HOUR);
CALL sp_allocate_request(2);
CALL sp_allocate_request(3);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 24 HOUR);
UPDATE allocation SET status = 'DISPATCHED' WHERE request_id = 2;
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 22 HOUR);
UPDATE allocation SET status = 'DELIVERED' WHERE request_id = 2;
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 20 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (3, 7, 3);       -- request 4
INSERT INTO request_item VALUES (4, 3, 2500), (4, 5, 1200);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 19 HOUR);
UPDATE allocation SET status = 'DISPATCHED' WHERE request_id = 3 AND warehouse_id = 1;
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 18 HOUR);
CALL sp_allocate_request(4);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 10 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (6, 8, 5);       -- request 5
INSERT INTO request_item VALUES (5, 3, 6000), (5, 5, 2500), (5, 9, 1500);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 8 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (7, 8, 4);       -- request 6
INSERT INTO request_item VALUES (6, 2, 5000), (6, 8, 600);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 5 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (8, 8, 2);       -- request 7
INSERT INTO request_item VALUES (7, 4, 1500), (7, 9, 600);
SET TIMESTAMP = UNIX_TIMESTAMP(@now - INTERVAL 3 HOUR);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (5, 7, 3);       -- request 8
INSERT INTO request_item VALUES (8, 6, 50), (8, 1, 80);
SET TIMESTAMP = DEFAULT;


-- ==========================================================================
--  PART 2. RESTRICTED APPLICATION ACCOUNT (draims_app/create_app_user.sql)
--  Run once as root, after changing the password. The app can read, insert, update and
--  call procedures, but it can never DELETE rows or DROP / ALTER tables.
-- ==========================================================================

-- Least-privilege MySQL account for the DRAIMS web application.
-- Run once as root:  mysql -u root -p < create_app_user.sql   (change the password first)
-- The app can read, insert and update rows and call the procedures, but it cannot
-- DELETE rows, DROP or ALTER tables, or create users.
CREATE USER IF NOT EXISTS 'draims_app'@'localhost' IDENTIFIED BY 'Change-This-Password-1';
GRANT SELECT, INSERT, UPDATE ON draims.* TO 'draims_app'@'localhost';
GRANT EXECUTE ON draims.* TO 'draims_app'@'localhost';
FLUSH PRIVILEGES;

-- What the restricted account sees if it tries to delete (shown in the Checkpoint 8 report):
--   mysql -u draims_app -p draims -e "DELETE FROM donation WHERE donation_id = 1;"
--   ERROR 1142 (42000): DELETE command denied to user 'draims_app'@'localhost' for table 'donation'


-- ==========================================================================
--  PART 3. QUERIES RUN BY THE WEB APPLICATION (draims_app/app.py)
--  37 database calls, grouped by page. Line numbers refer to app.py. Every value comes in
--  through a %s placeholder; no SQL is ever built from text the user typed.
-- ==========================================================================

-- ----------------------------------------------------------------------
-- Login page (POST /login)   [app.py, login()]
-- ----------------------------------------------------------------------
-- line 69: %s = the username typed on the login form
SELECT user_id, username, full_name, role, password_hash
  FROM app_user
 WHERE username = %s;


-- ----------------------------------------------------------------------
-- Dashboard (GET /)   [app.py, dashboard()]
-- ----------------------------------------------------------------------
-- line 93: the four headline figures
SELECT (SELECT COUNT(*) FROM disaster WHERE status = 'ACTIVE') AS disasters,
       (SELECT COUNT(*) FROM relief_request WHERE status IN ('PENDING','PARTIAL')) AS open_requests,
       (SELECT COUNT(*) FROM v_low_stock) AS low_stock,
       (SELECT COUNT(*) FROM allocation WHERE status = 'DISPATCHED') AS in_transit;

-- line 98: request queue, highest priority first
SELECT request_id, zone_name, disaster_name, urgency, status, priority_score
  FROM v_request_summary WHERE status IN ('PENDING','PARTIAL')
 ORDER BY priority_score DESC LIMIT 6;

-- line 101: low-stock list
SELECT * FROM v_low_stock ORDER BY quantity / reorder_level, reorder_level DESC LIMIT 8;

-- line 102: unmet demand per item
SELECT * FROM v_unmet_demand WHERE unmet > 0 ORDER BY unmet DESC;

-- line 103: demand covered (allocated / requested)
SELECT COALESCE(SUM(requested),0) AS requested, COALESCE(SUM(allocated),0) AS allocated
  FROM v_unmet_demand;

-- line 105: one card per active disaster
SELECT d.disaster_id, d.disaster_name, d.disaster_type, d.start_date,
       COUNT(z.zone_id) AS zones, COALESCE(SUM(z.affected_population),0) AS people,
       (SELECT COUNT(*) FROM relief_request r JOIN zone rz ON rz.zone_id = r.zone_id
         WHERE rz.disaster_id = d.disaster_id
           AND r.status IN ('PENDING','PARTIAL')) AS open_requests
  FROM disaster d LEFT JOIN zone z ON z.disaster_id = d.disaster_id
 WHERE d.status = 'ACTIVE'
 GROUP BY d.disaster_id ORDER BY people DESC;


-- ----------------------------------------------------------------------
-- Users page, administrator only (/users)   [app.py, users()]
-- ----------------------------------------------------------------------
-- line 134: %s = full name, username, PBKDF2 password hash, role
INSERT INTO app_user (full_name, username, password_hash, role) VALUES (%s, %s, %s, %s);

-- line 141: list of users
SELECT user_id, full_name, username, role FROM app_user ORDER BY user_id;


-- ----------------------------------------------------------------------
-- Disasters & Zones page (/disasters)   [app.py, disasters()]
-- ----------------------------------------------------------------------
-- line 156: %s = disaster name, type, start date
INSERT INTO disaster (disaster_name, disaster_type, start_date) VALUES (%s, %s, %s);

-- line 164: lists active disasters so the zone form only accepts one of them
SELECT disaster_id FROM disaster WHERE status='ACTIVE';

-- line 172: %s = disaster id, zone name, district, affected population, damage level
INSERT INTO zone (disaster_id, zone_name, district, affected_population, damage_level)
VALUES (%s, %s, %s, %s, %s);

-- line 179: list of all disasters with zone and population totals
SELECT d.*, COUNT(z.zone_id) AS zones, COALESCE(SUM(z.affected_population),0) AS people
  FROM disaster d LEFT JOIN zone z ON z.disaster_id = d.disaster_id
 GROUP BY d.disaster_id ORDER BY d.status, d.start_date DESC;


-- ----------------------------------------------------------------------
-- Close a disaster (POST /disasters/<id>/close)   [app.py, close_disaster()]
-- ----------------------------------------------------------------------
-- line 187: %s = disaster id
UPDATE disaster SET status='CLOSED' WHERE disaster_id=%s;


-- ----------------------------------------------------------------------
-- Donations page (/donations)   [app.py, donations()]
-- ----------------------------------------------------------------------
-- line 196: drop-down lists for the donation form
SELECT donor_id, donor_name FROM donor ORDER BY donor_name;

-- line 197
SELECT warehouse_id, warehouse_name FROM warehouse ORDER BY warehouse_name;

-- line 198
SELECT item_id, item_name, unit FROM item ORDER BY item_name;

-- line 206: %s = donor name, type, phone (phone may be NULL)
INSERT INTO donor (donor_name, donor_type, phone) VALUES (%s,%s,%s);

-- line 223: %s = donor id, warehouse id, item id, quantity, date. Trigger trg_donation_ai then adds the quantity to stock.
INSERT INTO donation (donor_id, warehouse_id, item_id, quantity, donation_date)
VALUES (%s,%s,%s,%s,%s);

-- line 231: recent donations (receipt list)
SELECT d.donation_id, d.donation_date, dn.donor_name, w.warehouse_name, i.item_name,
       d.quantity, i.unit
  FROM donation d JOIN donor dn USING (donor_id) JOIN warehouse w USING (warehouse_id)
  JOIN item i USING (item_id) ORDER BY d.donation_id DESC LIMIT 8;


-- ----------------------------------------------------------------------
-- New relief request (/requests/new)   [app.py, new_request()]
-- ----------------------------------------------------------------------
-- line 242: drop-down lists for the request form (zones of ACTIVE disasters only)
SELECT z.zone_id, z.zone_name, z.district, d.disaster_name FROM zone z
  JOIN disaster d ON d.disaster_id = z.disaster_id
 WHERE d.status = 'ACTIVE' ORDER BY d.disaster_name, z.zone_name;

-- line 245
SELECT item_id, item_name, unit FROM item ORDER BY item_name;

-- line 256: %s = zone id, id of the logged-in user, urgency. Trigger trg_request_bi checks the disaster is ACTIVE and the role.
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (%s,%s,%s);

-- line 259: run once per item row, in the same transaction as the request; %s = request id, item id, quantity
INSERT INTO request_item (request_id, item_id, qty_requested) VALUES (%s,%s,%s);


-- ----------------------------------------------------------------------
-- Requests list with search and status tabs (GET /requests)   [app.py, requests_list()]
-- ----------------------------------------------------------------------
-- line 284: number of requests in each status tab
SELECT status, COUNT(*) AS n FROM relief_request GROUP BY status;

-- line 285: the request list; the two AND lines are added only when that filter is used
SELECT * FROM v_request_summary WHERE 1=1
   AND status = %s                                    -- only when a status tab is chosen
   AND (zone_name LIKE %s OR disaster_name LIKE %s)  -- only when search text is typed: '%text%'
 ORDER BY FIELD(status,'PENDING','PARTIAL','ALLOCATED','DELIVERED','CANCELLED'), priority_score DESC;


-- ----------------------------------------------------------------------
-- Cancel a request (POST /requests/<id>/cancel)   [app.py, cancel_request()]
-- ----------------------------------------------------------------------
-- line 291: %s = request id
CALL sp_cancel_request(%s);


-- ----------------------------------------------------------------------
-- Allocation page (GET /allocation)   [app.py, allocation()]
-- ----------------------------------------------------------------------
-- line 299: waiting requests
SELECT request_id, zone_name, disaster_name, urgency, status, priority_score,
       requested, allocated FROM v_request_summary
 WHERE status IN ('PENDING','PARTIAL') ORDER BY priority_score DESC;

-- line 302: latest allocations
SELECT a.allocation_id, a.request_id, z.zone_name, i.item_name, w.warehouse_name,
       a.quantity, a.status FROM allocation a
  JOIN relief_request r ON r.request_id = a.request_id JOIN zone z ON z.zone_id = r.zone_id
  JOIN item i ON i.item_id = a.item_id JOIN warehouse w ON w.warehouse_id = a.warehouse_id
 ORDER BY a.allocation_id DESC LIMIT 12;

-- line 307
SELECT * FROM v_unmet_demand WHERE unmet > 0;


-- ----------------------------------------------------------------------
-- Run allocation (POST /allocation/run)   [app.py, run_allocation()]
-- ----------------------------------------------------------------------
-- line 313: highest allocation id before the run, to count the new ones afterwards
SELECT COALESCE(MAX(allocation_id),0) AS m FROM allocation;

-- line 315: the allocation run itself, inside one transaction
CALL sp_allocate_pending();

-- line 317: %s = the highest id read before the run
SELECT COUNT(*) AS n FROM allocation WHERE allocation_id > %s;


-- ----------------------------------------------------------------------
-- Dispatch & Delivery page (/dispatch)   [app.py, dispatch()]
-- ----------------------------------------------------------------------
-- line 343: run once per ticked row; %s = new status, allocation id, required current status
-- (warehouse manager: DISPATCHED / ALLOCATED, field officer: DELIVERED / DISPATCHED)
UPDATE allocation SET status=%s WHERE allocation_id=%s AND status=%s;

-- line 347: stock on the move
SELECT a.allocation_id, a.request_id, z.zone_name, i.item_name, i.unit, w.warehouse_name,
       a.quantity, a.status, a.allocated_on FROM allocation a
  JOIN relief_request r ON r.request_id = a.request_id JOIN zone z ON z.zone_id = r.zone_id
  JOIN item i ON i.item_id = a.item_id JOIN warehouse w ON w.warehouse_id = a.warehouse_id
 WHERE a.status IN ('ALLOCATED','DISPATCHED')
 ORDER BY FIELD(a.status,'ALLOCATED','DISPATCHED'), a.allocation_id;

-- line 353: number of allocations at each stage
SELECT status, COUNT(*) AS n FROM allocation GROUP BY status;


-- ----------------------------------------------------------------------
-- Inventory page (/inventory)   [app.py, inventory()]
-- ----------------------------------------------------------------------
-- line 365: valid warehouse-item pairs, used to validate the form
SELECT warehouse_id, item_id FROM inventory;

-- line 370: %s = new reorder level, warehouse id, item id
UPDATE inventory SET reorder_level=%s WHERE warehouse_id=%s AND item_id=%s;

-- line 375: stock by warehouse with the reorder flag
SELECT inv.warehouse_id, inv.item_id, w.warehouse_name, w.district, i.item_name, i.unit, inv.quantity,
       inv.reorder_level, IF(inv.quantity < inv.reorder_level,'REORDER','OK') AS stock_status
  FROM inventory inv JOIN warehouse w USING (warehouse_id) JOIN item i USING (item_id)
 ORDER BY w.warehouse_name, i.item_name;


-- ==========================================================================
--  PART 4. QUERY BANK Q1-Q17 (midterm report, section 8.4)
--  Read-only queries on the demo data. Row counts are for a freshly loaded database.
-- ==========================================================================


-- Q1. Active disasters with their zones and affected population
--     SQL feature: Inner join, GROUP BY and aggregate functions. Returns 2 rows.
SELECT d.disaster_name, d.disaster_type,
       COUNT(z.zone_id)           AS zones,
       SUM(z.affected_population) AS affected
  FROM disaster d
  JOIN zone z ON z.disaster_id = d.disaster_id
 WHERE d.status = 'ACTIVE'
 GROUP BY d.disaster_id, d.disaster_name, d.disaster_type;

-- Q2. Zones of the Kodagu floods, worst damage first
--     SQL feature: Join with WHERE and a two-key ORDER BY. Returns 4 rows.
SELECT z.zone_name, z.damage_level, z.affected_population
  FROM zone z
  JOIN disaster d ON d.disaster_id = z.disaster_id
 WHERE d.disaster_name = 'Kodagu Flash Floods'
 ORDER BY z.damage_level DESC, z.affected_population DESC;

-- Q3. Live stock of the Madikeri depot
--     SQL feature: Querying a view that flags items below their reorder level. Returns 9 rows.
SELECT item_name, quantity, reorder_level, stock_status
  FROM v_stock_status
 WHERE warehouse_name = 'Madikeri Relief Depot';

-- Q4. Reorder report (items below their reorder level)
--     SQL feature: View built on another view. Returns 12 rows.
SELECT * FROM v_low_stock
 ORDER BY warehouse_name, item_name;

-- Q5. Open requests ranked by priority score
--     SQL feature: Window function RANK() over a stored-function value. Returns 4 rows.
SELECT RANK() OVER (ORDER BY priority_score DESC) AS rank_no,
       request_id, zone_name, urgency, priority_score
  FROM v_request_summary
 WHERE status IN ('PENDING', 'PARTIAL');

-- Q6. Units received from each donor
--     SQL feature: Join, GROUP BY, COUNT and SUM, ORDER BY an aggregate. Returns 6 rows.
SELECT dn.donor_name, dn.donor_type,
       COUNT(d.donation_id) AS donations,
       SUM(d.quantity)      AS units
  FROM donor dn
  JOIN donation d ON d.donor_id = dn.donor_id
 GROUP BY dn.donor_id, dn.donor_name, dn.donor_type
 ORDER BY units DESC;

-- Q7. Donors who supplied more than one warehouse
--     SQL feature: GROUP BY with HAVING on COUNT(DISTINCT). Returns 3 rows.
SELECT dn.donor_name, COUNT(DISTINCT d.warehouse_id) AS warehouses
  FROM donor dn
  JOIN donation d ON d.donor_id = dn.donor_id
 GROUP BY dn.donor_id, dn.donor_name
HAVING COUNT(DISTINCT d.warehouse_id) > 1;

-- Q8. Warehouses that currently hold every medical item
--     SQL feature: Relational division with two nested NOT EXISTS. Returns 2 rows.
SELECT w.warehouse_name
  FROM warehouse w
 WHERE NOT EXISTS (
         SELECT * FROM item i
          WHERE i.category = 'MEDICAL'
            AND NOT EXISTS (SELECT * FROM inventory inv
                             WHERE inv.warehouse_id = w.warehouse_id
                               AND inv.item_id = i.item_id
                               AND inv.quantity > 0));

-- Q9. Affected zones that have not received anything yet
--     SQL feature: Correlated NOT EXISTS subquery. Returns 6 rows.
SELECT z.zone_name, d.disaster_name, z.damage_level
  FROM zone z
  JOIN disaster d ON d.disaster_id = z.disaster_id AND d.status = 'ACTIVE'
 WHERE NOT EXISTS (SELECT 1
                     FROM relief_request r
                     JOIN allocation a ON a.request_id = r.request_id
                    WHERE r.zone_id = z.zone_id AND a.status = 'DELIVERED')
 ORDER BY z.damage_level DESC;

-- Q10. Requests that have not been allocated anything
--     SQL feature: LEFT OUTER JOIN with an IS NULL test. Returns 4 rows.
SELECT r.request_id, z.zone_name, r.urgency, r.request_date
  FROM relief_request r
  JOIN zone z ON z.zone_id = r.zone_id
  LEFT JOIN allocation a ON a.request_id = r.request_id
 WHERE a.allocation_id IS NULL;

-- Q11. Requests larger than the average request
--     SQL feature: Aggregate compared with a nested aggregate (derived table). Returns 4 rows.
SELECT r.request_id, z.zone_name, SUM(ri.qty_requested) AS total_units
  FROM relief_request r
  JOIN zone z          ON z.zone_id = r.zone_id
  JOIN request_item ri ON ri.request_id = r.request_id
 GROUP BY r.request_id, z.zone_name
HAVING SUM(ri.qty_requested) >
       (SELECT AVG(t.total)
          FROM (SELECT SUM(qty_requested) AS total
                  FROM request_item GROUP BY request_id) AS t);

-- Q12. Stock by category and warehouse with subtotals
--     SQL feature: GROUP BY ... WITH ROLLUP and the GROUPING() function. Returns 9 rows.
SELECT IF(GROUPING(i.category), 'ALL CATEGORIES', i.category)     AS category,
       IF(GROUPING(w.warehouse_name), '-- subtotal --', w.warehouse_name) AS warehouse,
       SUM(inv.quantity) AS units
  FROM inventory inv
  JOIN item i      ON i.item_id = inv.item_id
  JOIN warehouse w ON w.warehouse_id = inv.warehouse_id
 WHERE i.category IN ('MEDICAL', 'SHELTER')
 GROUP BY i.category, w.warehouse_name WITH ROLLUP;

-- Q13. Requests raised by each field officer
--     SQL feature: LEFT JOIN with conditional counting. Returns 2 rows.
SELECT u.full_name,
       COUNT(r.request_id)                               AS requests,
       COALESCE(SUM(r.status = 'PENDING'), 0)            AS pending,
       COALESCE(SUM(r.status = 'DELIVERED'), 0)          AS delivered
  FROM app_user u
  LEFT JOIN relief_request r ON r.raised_by = u.user_id
 WHERE u.role = 'FIELD_OFFICER'
 GROUP BY u.user_id, u.full_name;

-- Q14. Allocation history of request 3
--     SQL feature: Four-table join with DATE_FORMAT. Returns 3 rows.
SELECT a.allocation_id AS id, i.item_name, w.warehouse_name, a.quantity,
       DATE_FORMAT(a.allocated_on, '%d-%b %H:%i') AS allocated_on, a.status
  FROM allocation a
  JOIN item i      ON i.item_id = a.item_id
  JOIN warehouse w ON w.warehouse_id = a.warehouse_id
 WHERE a.request_id = 3;

-- Q15. Units received per warehouse per day, with a running total
--     SQL feature: Window SUM() over a GROUP BY result (PARTITION BY ... ORDER BY ...). Returns 9 rows.
SELECT w.warehouse_name, d.donation_date,
       SUM(d.quantity) AS units_received,
       SUM(SUM(d.quantity)) OVER (PARTITION BY w.warehouse_name
                                  ORDER BY d.donation_date) AS running_total
  FROM donation d
  JOIN warehouse w ON w.warehouse_id = d.warehouse_id
 GROUP BY w.warehouse_name, d.donation_date
 ORDER BY w.warehouse_name, d.donation_date;

-- Q16. One alert feed for the dashboard
--     SQL feature: UNION ALL of two views with CONCAT. Returns 9 rows.
SELECT 'LOW STOCK' AS alert, CONCAT(warehouse_name, ': ', item_name) AS detail
  FROM v_low_stock
 WHERE quantity = 0
UNION ALL
SELECT 'CRITICAL REQUEST',
       CONCAT('Request ', request_id, ' from ', zone_name, ', score ', priority_score)
  FROM v_request_summary
 WHERE status = 'PENDING' AND urgency >= 4;

-- Q17. Can the current stock meet the open demand?
--     SQL feature: Two common table expressions (WITH) joined together. Returns 8 rows.
WITH demand AS (
       SELECT item_name, unmet FROM v_unmet_demand WHERE unmet > 0),
     supply AS (
       SELECT i.item_name, SUM(inv.quantity) AS in_stock
         FROM inventory inv JOIN item i ON i.item_id = inv.item_id
        GROUP BY i.item_name)
SELECT d.item_name, d.unmet, s.in_stock,
       IF(s.in_stock >= d.unmet, 'Can be met', 'SHORTAGE') AS verdict
  FROM demand d
  JOIN supply s ON s.item_name = d.item_name
 ORDER BY d.unmet DESC;


-- ==========================================================================
--  PART 5. CONSTRAINT AND TRIGGER TESTS N1-N14 (each statement must be REJECTED)
--  Run on a freshly loaded database, before PART 6. The comment under each test is the
--  exact error MySQL returned.
-- ==========================================================================


-- N1. Damage level outside 1-5
--     Checked by: CHECK constraint chk_zone_damage.
INSERT INTO zone (disaster_id, zone_name, district, affected_population, damage_level)
VALUES (3, 'Raibag', 'Belagavi', 3000, 7);
--  -> ERROR 3819: Check constraint 'chk_zone_damage' is violated.

-- N2. Urgency outside 1-5
--     Checked by: CHECK constraint chk_req_urgency.
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (6, 8, 9);
--  -> ERROR 3819: Check constraint 'chk_req_urgency' is violated.

-- N3. Request for a zone that does not exist
--     Checked by: Foreign key fk_req_zone.
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (99, 8, 3);
--  -> ERROR 1452: Cannot add or update a child row: a foreign key constraint fails (`draims`.`relief_request`, CONSTRAINT `fk_req_zone` FOREIGN KEY (`zone_id`) REFERENCES `zone` (`zone_id`))

-- N4. Request for a closed disaster
--     Checked by: Trigger trg_request_bi (Malpe Coast belongs to the closed cyclone).
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (1, 2, 3);
--  -> ERROR 1644: Requests can be raised only for active disasters

-- N5. Warehouse manager tries to raise a request
--     Checked by: Role check inside trigger trg_request_bi.
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (2, 4, 3);
--  -> ERROR 1644: Only field officers or coordinators can raise requests

-- N6. Allocating more than the request asked for
--     Checked by: Trigger trg_allocation_bi (request 7 needs 600 hygiene kits).
INSERT INTO allocation (request_id, item_id, warehouse_id, quantity)
VALUES (7, 9, 2, 700);
--  -> ERROR 1644: Allocation exceeds the unmet quantity of the request

-- N7. Allocating more than the warehouse holds
--     Checked by: Trigger trg_allocation_bi (Belagavi holds 600 hygiene kits).
INSERT INTO allocation (request_id, item_id, warehouse_id, quantity)
VALUES (5, 9, 3, 1000);
--  -> ERROR 1644: Not enough stock in the warehouse

-- N8. Allocating an item that is not on the request
--     Checked by: trigger trg_allocation_bi, which runs first; the composite foreign key
--     fk_alloc_line -> request_item would also refuse it.
INSERT INTO allocation (request_id, item_id, warehouse_id, quantity)
VALUES (8, 3, 1, 10);
--  -> ERROR 1644: This item is not part of the request

-- N9. Editing the quantity of an allocation
--     Checked by: Trigger trg_allocation_bu.
UPDATE allocation SET quantity = 50 WHERE allocation_id = 9;
--  -> ERROR 1644: An allocation cannot be edited; cancel it and allocate again

-- N10. Moving a delivered allocation back to ALLOCATED
--     Checked by: Trigger trg_allocation_bu allows only forward status changes.
UPDATE allocation SET status = 'ALLOCATED' WHERE allocation_id = 3;
--  -> ERROR 1644: Invalid allocation status change

-- N11. Negative donation quantity
--     Checked by: CHECK constraint chk_don_qty.
INSERT INTO donation (donor_id, warehouse_id, item_id, quantity, donation_date)
VALUES (2, 1, 3, -50, CURDATE());
--  -> ERROR 3819: Check constraint 'chk_don_qty' is violated.

-- N12. Duplicate username
--     Checked by: UNIQUE constraint on app_user.username.
INSERT INTO app_user (full_name, username, password_hash, role)
VALUES ('Another Admin', 'admin', 'x', 'ADMIN');
--  -> ERROR 1062: Duplicate entry 'admin' for key 'app_user.username'

-- N13. Invalid warehouse phone number
--     Checked by: CHECK constraint chk_wh_phone (10 digits starting with 6-9).
INSERT INTO warehouse (warehouse_name, district, phone)
VALUES ('Hassan Buffer Store', 'Hassan', '12345');
--  -> ERROR 3819: Check constraint 'chk_wh_phone' is violated.

-- N14. Cancelling a request whose stock is on the road
--     Checked by: sp_cancel_request refuses when an allocation is dispatched.
CALL sp_cancel_request(3);
--  -> ERROR 1644: Stock for this request is already dispatched


-- ==========================================================================
--  PART 6. STORED PROGRAMS IN ACTION P1-P7 (run in this order, after PART 5)
-- ==========================================================================


-- P1. Priority-based allocation run
--     sp_allocate_pending serves open requests by priority score; each item comes from a
--     warehouse in the same district first, then from the warehouse with the most stock.
CALL sp_allocate_pending();

SELECT a.allocation_id AS id, a.request_id AS req, z.zone_name, i.item_name,
       w.warehouse_name, a.quantity
  FROM allocation a
  JOIN item i           ON i.item_id = a.item_id
  JOIN warehouse w      ON w.warehouse_id = a.warehouse_id
  JOIN relief_request r ON r.request_id = a.request_id
  JOIN zone z           ON z.zone_id = r.zone_id
 WHERE a.request_id >= 5
 ORDER BY a.allocation_id;

-- P2. Request status after the run
--     Trigger trg_allocation_ai keeps relief_request.status up to date.
SELECT request_id AS req, zone_name, priority_score, status,
       requested, allocated, fulfilment_pct AS pct
  FROM v_request_summary
 WHERE request_id >= 5
 ORDER BY priority_score DESC;

-- P3. Unmet demand after the run
--     Hygiene kits ran short, so the lowest-priority request (Gokak) is partial.
SELECT * FROM v_unmet_demand WHERE unmet > 0;

-- P4. A new donation clears the shortage
--     Trigger trg_donation_ai adds stock at once; allocating request 7 again completes it.
SELECT 'before' AS stage, quantity FROM inventory WHERE warehouse_id = 3 AND item_id = 9;
INSERT INTO donation (donor_id, warehouse_id, item_id, quantity, donation_date)
VALUES (2, 3, 9, 500, CURDATE());
SELECT 'after' AS stage, quantity FROM inventory WHERE warehouse_id = 3 AND item_id = 9;

CALL sp_allocate_request(7);
SELECT request_id, status, requested, allocated FROM v_request_summary WHERE request_id = 7;

-- P5. Dispatch and deliver the Athani stock
--     Status changes pass through trigger trg_allocation_bu; the request becomes DELIVERED
--     only when every unit has arrived.
UPDATE allocation SET status = 'DISPATCHED' WHERE request_id = 5;
SELECT request_id, status FROM relief_request WHERE request_id = 5;

UPDATE allocation SET status = 'DELIVERED' WHERE request_id = 5;
SELECT allocation_id, item_id, warehouse_id, quantity, status
  FROM allocation WHERE request_id = 5;
SELECT request_id, status FROM relief_request WHERE request_id = 5;

-- CONCURRENCY TEST: two coordinators try to take the last 10 first-aid kits at once.
-- Set-up: two new requests (9 and 10) that each need 10 first-aid kits from the
-- Madikeri depot, which holds exactly 10.
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (3, 7, 4);
INSERT INTO request_item VALUES (LAST_INSERT_ID(), 6, 10);
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (5, 7, 4);
INSERT INTO request_item VALUES (LAST_INSERT_ID(), 6, 10);
SELECT quantity FROM inventory WHERE warehouse_id = 1 AND item_id = 6;   -- 10

-- Session A (first MySQL window). The trigger trg_allocation_bi reads the stock row with
-- SELECT ... FOR UPDATE, so the row stays locked until COMMIT.
START TRANSACTION;
SELECT 'A' AS session, TIME(NOW(3)) AS at_time, 'take 10 first-aid kits for request 9' AS action;
INSERT INTO allocation (request_id, item_id, warehouse_id, quantity) VALUES (9, 6, 1, 10);
DO SLEEP(3);                                   -- keep the transaction open
COMMIT;
SELECT 'A' AS session, TIME(NOW(3)) AS at_time, 'committed' AS action;

-- Session B (second MySQL window), started about one second after A:
SELECT 'B' AS session, TIME(NOW(3)) AS at_time, 'take 10 first-aid kits for request 10' AS action;
INSERT INTO allocation (request_id, item_id, warehouse_id, quantity) VALUES (10, 6, 1, 10);
--  -> B waits about 2 s for A's lock, then sees the stock is gone:
--     ERROR 1644: Not enough stock in the warehouse
SELECT warehouse_id, item_id, quantity FROM inventory WHERE warehouse_id = 1 AND item_id = 6;   -- 0, never negative
SELECT request_id, status FROM relief_request WHERE request_id IN (9, 10);   -- 9 ALLOCATED, 10 PENDING

-- P6. Cancel a request and return its stock
--     sp_cancel_request; trigger trg_allocation_au puts the 10 kits back.
CALL sp_cancel_request(9);
SELECT request_id, status FROM relief_request WHERE request_id = 9;
SELECT quantity AS madikeri_first_aid_kits FROM inventory WHERE warehouse_id = 1 AND item_id = 6;

-- P7. The returned stock goes to the waiting request
--     Request 10 lost the race in the concurrency test; now it is served.
CALL sp_allocate_request(10);
SELECT request_id, zone_name, status, allocated FROM v_request_summary
 WHERE request_id = 10;


-- ==========================================================================
--  PART 7. BACKUP AND RESTORE CHECK
--  1. In a terminal, back up the database and restore it into a second database:
--     mysqldump -u root -p --single-transaction --set-gtid-purged=OFF \
--               --routines --triggers --events draims > draims_backup.sql
--     mysql -u root -p -e "CREATE DATABASE draims_restore"
--     mysql -u root -p draims_restore < draims_backup.sql
--  2. Then compare the two databases with the queries below; every pair must match.
-- ==========================================================================

SELECT 'app_user' AS table_name, (SELECT COUNT(*) FROM draims.app_user) AS original,
       (SELECT COUNT(*) FROM draims_restore.app_user) AS restored
UNION ALL SELECT 'disaster', (SELECT COUNT(*) FROM draims.disaster), (SELECT COUNT(*) FROM draims_restore.disaster)
UNION ALL SELECT 'zone', (SELECT COUNT(*) FROM draims.zone), (SELECT COUNT(*) FROM draims_restore.zone)
UNION ALL SELECT 'warehouse', (SELECT COUNT(*) FROM draims.warehouse), (SELECT COUNT(*) FROM draims_restore.warehouse)
UNION ALL SELECT 'item', (SELECT COUNT(*) FROM draims.item), (SELECT COUNT(*) FROM draims_restore.item)
UNION ALL SELECT 'inventory', (SELECT COUNT(*) FROM draims.inventory), (SELECT COUNT(*) FROM draims_restore.inventory)
UNION ALL SELECT 'donor', (SELECT COUNT(*) FROM draims.donor), (SELECT COUNT(*) FROM draims_restore.donor)
UNION ALL SELECT 'donation', (SELECT COUNT(*) FROM draims.donation), (SELECT COUNT(*) FROM draims_restore.donation)
UNION ALL SELECT 'relief_request', (SELECT COUNT(*) FROM draims.relief_request), (SELECT COUNT(*) FROM draims_restore.relief_request)
UNION ALL SELECT 'request_item', (SELECT COUNT(*) FROM draims.request_item), (SELECT COUNT(*) FROM draims_restore.request_item)
UNION ALL SELECT 'allocation', (SELECT COUNT(*) FROM draims.allocation), (SELECT COUNT(*) FROM draims_restore.allocation);

-- Stored programs and views must come back too: 6 triggers, 5 routines, 4 views.
SELECT 'triggers' AS object, COUNT(*) AS restored FROM information_schema.triggers WHERE trigger_schema = 'draims_restore'
UNION ALL SELECT 'routines', COUNT(*) FROM information_schema.routines WHERE routine_schema = 'draims_restore'
UNION ALL SELECT 'views', COUNT(*) FROM information_schema.views WHERE table_schema = 'draims_restore';

DROP DATABASE draims_restore;


-- ==========================================================================
--  PART 8. CHECKS USED BY THE AUTOMATED WEB TESTS (draims_app/tests/test_forms_security.py)
--  The tests drive the real web pages, then read the database to confirm what happened.
-- ==========================================================================

-- S11: a new user's password is stored only as a PBKDF2 hash
SELECT password_hash FROM app_user WHERE username='fo.udupi';

-- V02: a rejected zone form adds no row
SELECT COUNT(*) n FROM zone;

-- V06: a donation raises stock at once (checked before and after)
SELECT quantity FROM inventory WHERE warehouse_id=1 AND item_id=3;

-- V11: a valid request is saved as PENDING with both of its items
SELECT MAX(request_id) id FROM relief_request;
SELECT status FROM relief_request WHERE request_id=%s;
SELECT COUNT(*) n FROM request_item WHERE request_id=%s;

-- V13: the new reorder level is saved
SELECT reorder_level FROM inventory WHERE warehouse_id=1 AND item_id=3;

-- W01: after the allocation run no request is left PENDING
SELECT COUNT(*) n FROM relief_request WHERE status='PENDING';

-- W02: an allocation is dispatched by the warehouse manager, then delivered
SELECT MIN(allocation_id) id FROM allocation WHERE status='ALLOCATED' AND warehouse_id=1;
SELECT status FROM allocation WHERE allocation_id=%s;

-- W03: cancelling a request puts its reserved stock back
SELECT MAX(request_id) id FROM relief_request;
SELECT SUM(quantity) q FROM inventory;
SELECT COALESCE(SUM(quantity),0) q FROM allocation WHERE request_id=%s AND status='ALLOCATED';

-- End of file
