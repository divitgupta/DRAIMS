-- ==========================================================================
-- DRAIMS: which SQL query runs behind which part of the website
-- ==========================================================================
-- Every query below is copied from draims_app/app.py. The app sends %s
-- placeholders and PyMySQL fills in the values safely; here the demo values
-- are written in, so each statement can be run as it is.
--
-- Each entry says:
--   WHERE  - the page, and the card, table, form or button on it
--   CODE   - the function in app.py and its line number
--   WHO    - which roles can use it
--
-- How to use it in the demo:
--   1. Load fresh data:   mysql -u root -p < DRAIMS_database.sql
--   2. Open this file in MySQL Workbench, connected to the draims database.
--   3. Put the cursor on one statement and press Ctrl+Enter (Cmd+Enter on a
--      Mac) to run just that one, then show the same numbers on the website.
--
-- Is it safe to run?
--   * Sections 1 to 10 change nothing. Every INSERT or UPDATE there is inside
--     START TRANSACTION ... ROLLBACK, so you can show the trigger working
--     and then undo it.
--   * Section 11 (the two buttons that call stored procedures) DOES change
--     data, because the procedures COMMIT by themselves. Run those one at a
--     time and reload DRAIMS_database.sql afterwards.
--   * ROLLBACK removes the rows but NOT the AUTO_INCREMENT counter. After
--     running sections 3-10, the website's next request number and donation
--     receipt are one higher than the Demo Guide says (10 instead of 9,
--     DON-00024 instead of DON-00023). So reload DRAIMS_database.sql before
--     the website demo, or use this file after it.
--
-- Contents
--    1. Login page                     /login
--    2. Dashboard                      /
--    3. Disasters & Zones              /disasters
--    4. New Request                    /requests/new
--    5. Requests                       /requests
--    6. Allocation                     /allocation
--    7. Dispatch & Delivery            /dispatch
--    8. Donations                      /donations
--    9. Inventory                      /inventory
--   10. Users                          /users
--   11. Buttons that call stored procedures (these change data)
--   12. Where each view, trigger, procedure and function shows up
-- ==========================================================================

USE draims;


-- ==========================================================================
-- 1. LOGIN PAGE   /login
-- ==========================================================================

-- WHERE: "Sign in" button on the login form
-- CODE : login(), app.py line 69
-- WHO  : anyone
-- The app looks the user up by username only. The password is never put in
-- SQL: Python compares it with password_hash (PBKDF2-SHA256, 600,000 rounds).
-- If no row comes back, or the hash does not match, the page says
-- "Invalid username or password." either way.
SELECT user_id, username, full_name, role, password_hash
  FROM app_user
 WHERE username = 'coord.kodagu';

-- "Sign out" (POST /logout) runs no SQL: it only clears the session.


-- ==========================================================================
-- 2. DASHBOARD   /
-- ==========================================================================
-- WHO: every signed-in user

-- WHERE: the four figure cards at the top
--        "Active disasters" = disasters, "Open requests" = open_requests,
--        "Low stock" = low_stock, "In transit" = in_transit
-- CODE : dashboard(), app.py line 93
-- Fresh data: 2, 4, 12, 2
SELECT
    (SELECT COUNT(*) FROM disaster WHERE status = 'ACTIVE')                     AS disasters,
    (SELECT COUNT(*) FROM relief_request WHERE status IN ('PENDING','PARTIAL')) AS open_requests,
    (SELECT COUNT(*) FROM v_low_stock)                                          AS low_stock,
    (SELECT COUNT(*) FROM allocation WHERE status = 'DISPATCHED')               AS in_transit;

-- WHERE: the "Request queue" table, highest priority first
-- CODE : dashboard(), app.py line 98
-- Uses the view v_request_summary, which calls fn_priority_score().
-- Fresh data: Athani 81.12, Chikkodi 65.50, Kushalnagar 38.94, Gokak 36.56
SELECT request_id, zone_name, disaster_name, urgency, status, priority_score
  FROM v_request_summary
 WHERE status IN ('PENDING','PARTIAL')
 ORDER BY priority_score DESC
 LIMIT 6;

-- WHERE: the "Low stock" list (emptiest first)
-- CODE : dashboard(), app.py line 101
SELECT *
  FROM v_low_stock
 ORDER BY quantity / reorder_level, reorder_level DESC
 LIMIT 8;

-- WHERE: the "Unmet demand" bars, one per item
-- CODE : dashboard(), app.py line 102
SELECT *
  FROM v_unmet_demand
 WHERE unmet > 0
 ORDER BY unmet DESC;

-- WHERE: the "Demand covered" card: "4,920 of 22,750 units allocated" (22%)
-- CODE : dashboard(), app.py line 103
SELECT COALESCE(SUM(requested), 0) AS requested,
       COALESCE(SUM(allocated), 0) AS allocated
  FROM v_unmet_demand;

-- WHERE: the "Active disasters" panel: zones, people affected, open requests
--        (the "people affected" total on the first card is also added up
--        from these rows: 26,700 + 28,500 = 55,200)
-- CODE : dashboard(), app.py line 105
SELECT d.disaster_id, d.disaster_name, d.disaster_type, d.start_date,
       COUNT(z.zone_id) AS zones,
       COALESCE(SUM(z.affected_population), 0) AS people,
       (SELECT COUNT(*)
          FROM relief_request r JOIN zone rz ON rz.zone_id = r.zone_id
         WHERE rz.disaster_id = d.disaster_id
           AND r.status IN ('PENDING','PARTIAL')) AS open_requests
  FROM disaster d
  LEFT JOIN zone z ON z.disaster_id = d.disaster_id
 WHERE d.status = 'ACTIVE'
 GROUP BY d.disaster_id
 ORDER BY people DESC;


-- ==========================================================================
-- 3. DISASTERS & ZONES   /disasters
-- ==========================================================================
-- WHO: Administrator, Coordinator

-- WHERE: the "All disasters" table (zones and people for each disaster)
-- CODE : disasters(), app.py line 179
SELECT d.*, COUNT(z.zone_id) AS zones,
       COALESCE(SUM(z.affected_population), 0) AS people
  FROM disaster d
  LEFT JOIN zone z ON z.disaster_id = d.disaster_id
 GROUP BY d.disaster_id
 ORDER BY d.status, d.start_date DESC;

-- WHERE: the "Disaster" drop-down of the "Add an affected zone" form.
--        Python also checks the submitted value is one of these, so a
--        closed disaster cannot be chosen even by editing the page.
-- CODE : disasters(), app.py line 164
SELECT disaster_id FROM disaster WHERE status = 'ACTIVE';

-- WHERE: "Register disaster" button
-- CODE : disasters(), app.py line 157
START TRANSACTION;
INSERT INTO disaster (disaster_name, disaster_type, start_date)
VALUES ('Shivamogga Landslides', 'LANDSLIDE', CURDATE());
SELECT disaster_id, disaster_name, status FROM disaster ORDER BY disaster_id DESC LIMIT 1;  -- new row, ACTIVE by default
ROLLBACK;

-- WHERE: "Add zone" button
-- CODE : disasters(), app.py line 173
-- The CHECK constraints stop damage_level outside 1-5 and a negative population;
-- the unique key uq_zone stops a second "Madikeri Town" in the same disaster.
START TRANSACTION;
INSERT INTO zone (disaster_id, zone_name, district, affected_population, damage_level)
VALUES (2, 'Bhagamandala', 'Kodagu', 2500, 3);
SELECT zone_id, zone_name, district FROM zone ORDER BY zone_id DESC LIMIT 1;
ROLLBACK;

-- The same button with a zone that already exists. This one is REFUSED:
-- ERROR 1062 Duplicate entry '2-Madikeri Town' for key 'zone.uq_zone'
-- (the website shows "This value already exists. Please use a different one.")
-- INSERT INTO zone (disaster_id, zone_name, district, affected_population, damage_level)
-- VALUES (2, 'Madikeri Town', 'Kodagu', 100, 2);

-- WHERE: the "Close" button on an active disaster
-- CODE : close_disaster(), app.py line 187
-- After this, trigger trg_request_bi refuses new requests for that disaster.
START TRANSACTION;
UPDATE disaster SET status = 'CLOSED' WHERE disaster_id = 2;
SELECT disaster_id, disaster_name, status FROM disaster;
ROLLBACK;


-- ==========================================================================
-- 4. NEW REQUEST   /requests/new
-- ==========================================================================
-- WHO: Coordinator, Field Officer

-- WHERE: the "Zone" drop-down (only zones of active disasters)
-- CODE : new_request(), app.py line 242
SELECT z.zone_id, z.zone_name, z.district, d.disaster_name
  FROM zone z
  JOIN disaster d ON d.disaster_id = z.disaster_id
 WHERE d.status = 'ACTIVE'
 ORDER BY d.disaster_name, z.zone_name;

-- WHERE: the "Item" drop-down on each item row
--        (the same query fills the Item list on the Donations page)
-- CODE : new_request(), app.py line 245
SELECT item_id, item_name, unit FROM item ORDER BY item_name;

-- WHERE: "Submit request" button
-- CODE : new_request(), app.py lines 256-260
-- One request row plus one request_item row per item, all in ONE transaction:
-- if any line fails, none of it is saved. raised_by is the signed-in user
-- (here fo.kodagu, user 7). Trigger trg_request_bi checks the disaster is
-- ACTIVE and the user is a field officer or coordinator, and sets PENDING.
-- Demo act 6: Virajpet, urgency 4, water 1,500 and blankets 200.
START TRANSACTION;
INSERT INTO relief_request (zone_id, raised_by, urgency) VALUES (3, 7, 4);
SET @rid = LAST_INSERT_ID();                         -- the app reads this as the request number
INSERT INTO request_item (request_id, item_id, qty_requested) VALUES (@rid, 3, 1500);   -- Drinking Water 1 L
INSERT INTO request_item (request_id, item_id, qty_requested) VALUES (@rid, 8, 200);    -- Blanket
SELECT request_id, zone_name, status, priority_score, requested
  FROM v_request_summary WHERE request_id = @rid;    -- "Request number: 9", PENDING, score 58.00 (0 hours waited)
ROLLBACK;


-- ==========================================================================
-- 5. REQUESTS   /requests
-- ==========================================================================
-- WHO: every signed-in user (only a Coordinator sees the Cancel button)

-- WHERE: the requests table. The app builds it from three pieces:
--          always:                   SELECT * FROM v_request_summary WHERE 1=1
--          if a status tab is open:  AND status = %s
--          if the search box is used:AND (zone_name LIKE %s OR disaster_name LIKE %s)
--        The search text is always a %s value, never pasted into the SQL,
--        so typing  ' OR 1=1 --  just finds nothing (security test S09).
-- CODE : requests_list(), app.py lines 275-283

-- (a) no tab, no search: every request
SELECT * FROM v_request_summary WHERE 1=1
 ORDER BY FIELD(status,'PENDING','PARTIAL','ALLOCATED','DELIVERED','CANCELLED'), priority_score DESC;

-- (b) "Pending" tab and the search box set to "Krishna"
SELECT * FROM v_request_summary WHERE 1=1
   AND status = 'PENDING'
   AND (zone_name LIKE '%Krishna%' OR disaster_name LIKE '%Krishna%')
 ORDER BY FIELD(status,'PENDING','PARTIAL','ALLOCATED','DELIVERED','CANCELLED'), priority_score DESC;

-- WHERE: the number on each status tab ("Pending 4", "Allocated 2", ...)
-- CODE : requests_list(), app.py line 284
SELECT status, COUNT(*) AS n FROM relief_request GROUP BY status;

-- WHERE: the "Cancel" button on a request -> CALL sp_cancel_request(id)
--        This commits, so it is in section 11.


-- ==========================================================================
-- 6. ALLOCATION   /allocation
-- ==========================================================================
-- WHO: Coordinator

-- WHERE: the "Waiting requests" table (rank, priority, "Covered so far")
-- CODE : allocation(), app.py line 299
SELECT request_id, zone_name, disaster_name, urgency, status, priority_score,
       requested, allocated
  FROM v_request_summary
 WHERE status IN ('PENDING','PARTIAL')
 ORDER BY priority_score DESC;

-- WHERE: the "Latest allocations" table
-- CODE : allocation(), app.py line 302
SELECT a.allocation_id, a.request_id, z.zone_name, i.item_name, w.warehouse_name,
       a.quantity, a.status
  FROM allocation a
  JOIN relief_request r ON r.request_id = a.request_id
  JOIN zone z           ON z.zone_id = r.zone_id
  JOIN item i           ON i.item_id = a.item_id
  JOIN warehouse w      ON w.warehouse_id = a.warehouse_id
 ORDER BY a.allocation_id DESC
 LIMIT 12;

-- WHERE: the "Unmet demand" panel
-- CODE : allocation(), app.py line 307
SELECT * FROM v_unmet_demand WHERE unmet > 0;

-- WHERE: the "Run allocation" button -> CALL sp_allocate_pending()
--        This commits, so it is in section 11.


-- ==========================================================================
-- 7. DISPATCH & DELIVERY   /dispatch
-- ==========================================================================
-- WHO: Coordinator (view only), Warehouse Manager (marks DISPATCHED),
--      Field Officer (confirms DELIVERED)

-- WHERE: the "Stock on the move" table (everything reserved or on the road)
-- CODE : dispatch(), app.py line 355
SELECT a.allocation_id, a.request_id, z.zone_name, i.item_name, i.unit, w.warehouse_name,
       a.quantity, a.status, a.allocated_on
  FROM allocation a
  JOIN relief_request r ON r.request_id = a.request_id
  JOIN zone z           ON z.zone_id = r.zone_id
  JOIN item i           ON i.item_id = a.item_id
  JOIN warehouse w      ON w.warehouse_id = a.warehouse_id
 WHERE a.status IN ('ALLOCATED','DISPATCHED')
 ORDER BY FIELD(a.status,'ALLOCATED','DISPATCHED'), a.allocation_id;

-- WHERE: the three stage boxes at the top: Allocated / Dispatched / Delivered
-- CODE : dispatch(), app.py line 361
SELECT status, COUNT(*) AS n FROM allocation GROUP BY status;

-- WHERE: "Mark dispatched" (Warehouse Manager) and then
--        "Confirm delivery" (Field Officer), for the ticked rows
-- CODE : dispatch(), app.py line 343, once per ticked row
-- "AND status = ..." means a row only changes if it is still in the
-- expected status, so a page left open in two tabs cannot move it twice;
-- ROW_COUNT() is how the app counts "2 allocation(s) marked DISPATCHED".
-- Triggers: trg_allocation_bu allows only forward moves, and
-- trg_allocation_au refreshes the request's status.
-- Demo act 10: request 4 (Virajpet), allocations 9 and 10.
START TRANSACTION;
UPDATE allocation SET status = 'DISPATCHED' WHERE allocation_id = 9  AND status = 'ALLOCATED';
UPDATE allocation SET status = 'DISPATCHED' WHERE allocation_id = 10 AND status = 'ALLOCATED';
SELECT request_id, status FROM relief_request WHERE request_id = 4;   -- still ALLOCATED (on the road)
UPDATE allocation SET status = 'DELIVERED'  WHERE allocation_id = 9  AND status = 'DISPATCHED';
UPDATE allocation SET status = 'DELIVERED'  WHERE allocation_id = 10 AND status = 'DISPATCHED';
SELECT request_id, status FROM relief_request WHERE request_id = 4;   -- DELIVERED, set by the trigger
ROLLBACK;


-- ==========================================================================
-- 8. DONATIONS   /donations
-- ==========================================================================
-- WHO: Administrator, Warehouse Manager

-- WHERE: the "Donor" drop-down of "Record a donation"
-- CODE : donations(), app.py line 196
SELECT donor_id, donor_name FROM donor ORDER BY donor_name;

-- WHERE: the "Warehouse" drop-down of "Record a donation"
-- CODE : donations(), app.py line 197
SELECT warehouse_id, warehouse_name FROM warehouse ORDER BY warehouse_name;

-- WHERE: the "Item" drop-down of "Record a donation"
-- CODE : donations(), app.py line 198
SELECT item_id, item_name, unit FROM item ORDER BY item_name;

-- WHERE: the "Recent donations" table (Receipt, Date, Donor, Warehouse, Item, Quantity)
--        The "Receipt" column is donation_id shown as DON-00022.
-- CODE : donations(), app.py line 231
SELECT d.donation_id, d.donation_date, dn.donor_name, w.warehouse_name, i.item_name,
       d.quantity, i.unit
  FROM donation d
  JOIN donor dn    USING (donor_id)
  JOIN warehouse w USING (warehouse_id)
  JOIN item i      USING (item_id)
 ORDER BY d.donation_id DESC
 LIMIT 8;

-- WHERE: "Add donor" button
-- CODE : donations(), app.py line 206
-- CHECK chk_donor_phone: empty, or 10 digits starting with 6-9.
START TRANSACTION;
INSERT INTO donor (donor_name, donor_type, phone)
VALUES ('Rotary Club Mysuru', 'NGO', '9845012345');
SELECT donor_id, donor_name, phone FROM donor ORDER BY donor_id DESC LIMIT 1;
ROLLBACK;

-- WHERE: "Record donation" button
-- CODE : donations(), app.py line 224
-- The app does NOT update inventory itself. Trigger trg_donation_ai adds the
-- quantity to the warehouse's stock in the same transaction.
-- Demo act 8: Sahaya Relief Foundation (2) gives 500 Family Hygiene Kits (9)
-- to Belagavi District Warehouse (3). Stock goes up by 500: 600 -> 1,100 on
-- fresh data, or 0 -> 500 in the demo (Run allocation has used the 600 by then).
START TRANSACTION;
SELECT quantity FROM inventory WHERE warehouse_id = 3 AND item_id = 9;   -- before: 600
INSERT INTO donation (donor_id, warehouse_id, item_id, quantity, donation_date)
VALUES (2, 3, 9, 500, CURDATE());
SELECT CONCAT('DON-', LPAD(LAST_INSERT_ID(), 5, '0')) AS receipt;          -- DON-00023, as flashed
SELECT quantity FROM inventory WHERE warehouse_id = 3 AND item_id = 9;   -- after: 1,100
ROLLBACK;


-- ==========================================================================
-- 9. INVENTORY   /inventory
-- ==========================================================================
-- WHO: every signed-in user can look; Administrator and Warehouse Manager
--      can change a reorder level

-- WHERE: the "Stock by warehouse" tables (In stock, Reorder at, Status)
-- CODE : inventory(), app.py line 383
SELECT inv.warehouse_id, inv.item_id, w.warehouse_name, w.district, i.item_name, i.unit,
       inv.quantity, inv.reorder_level,
       IF(inv.quantity < inv.reorder_level, 'REORDER', 'OK') AS stock_status
  FROM inventory inv
  JOIN warehouse w USING (warehouse_id)
  JOIN item i      USING (item_id)
 ORDER BY w.warehouse_name, i.item_name;

-- WHERE: the "Stock item" drop-down of "Change a reorder level"
--        (Python checks the chosen pair is one of these)
-- CODE : inventory(), app.py line 373
SELECT warehouse_id, item_id FROM inventory;

-- WHERE: "Save" button of "Change a reorder level"
-- CODE : inventory(), app.py line 379
-- Only the reorder level can be changed here; quantity is never typed in,
-- it only moves through donations and allocations (the triggers).
-- CHECK chk_inv_reorder stops a negative level.
START TRANSACTION;
UPDATE inventory SET reorder_level = 2000 WHERE warehouse_id = 1 AND item_id = 3;   -- Madikeri, Drinking Water
SELECT quantity, reorder_level, IF(quantity < reorder_level, 'REORDER', 'OK') AS stock_status
  FROM inventory WHERE warehouse_id = 1 AND item_id = 3;          -- 0 in stock, reorder at 2,000 (was 1,500): REORDER
ROLLBACK;


-- ==========================================================================
-- 10. USERS   /users
-- ==========================================================================
-- WHO: Administrator

-- WHERE: the "All users" table
-- CODE : users(), app.py line 141
SELECT user_id, full_name, username, role FROM app_user ORDER BY user_id;

-- WHERE: "Create user" button
-- CODE : users(), app.py line 135
-- Python checks the password policy (8-64 characters, upper, lower, digit,
-- special) and then stores only its hash, made by generate_password_hash().
-- Here an existing hash stands in for it. UNIQUE username stops duplicates.
-- Demo act 3: user fo.udupi.
START TRANSACTION;
SET @hash = (SELECT password_hash FROM app_user WHERE username = 'fo.kodagu');
INSERT INTO app_user (full_name, username, password_hash, role)
VALUES ('Udupi Field Officer', 'fo.udupi', @hash, 'FIELD_OFFICER');
SELECT user_id, full_name, username, role FROM app_user ORDER BY user_id DESC LIMIT 1;
ROLLBACK;


-- ==========================================================================
-- 11. BUTTONS THAT CALL STORED PROCEDURES  (THESE CHANGE DATA)
-- ==========================================================================
-- The procedures start and COMMIT their own transaction, so ROLLBACK cannot
-- undo them. Run them one at a time, and reload DRAIMS_database.sql when done.

-- WHERE: Allocation page, "Run allocation" button
-- CODE : run_allocation(), app.py lines 313-317
-- WHO  : Coordinator
-- The app notes the highest allocation_id, calls the procedure, then counts
-- the rows above it for "Allocation finished: 11 new allocation(s) made in
-- priority order." (14 in the demo, after act 6 adds request 9).
SELECT COALESCE(MAX(allocation_id), 0) INTO @before FROM allocation;
CALL sp_allocate_pending();
SELECT COUNT(*) AS new_allocations FROM allocation WHERE allocation_id > @before;
SELECT request_id, zone_name, status, requested, allocated, fulfilment_pct
  FROM v_request_summary WHERE request_id IN (5, 6, 7, 8);   -- Gokak PARTIAL 1,800 of 2,100

-- WHERE: Requests page, "Cancel" button
-- CODE : cancel_request(), app.py line 291
-- WHO  : Coordinator
-- Request 3 has stock on the road, so this is REFUSED with the procedure's own
-- message, which the website shows in the red box:
-- ERROR 1644 (45000): Stock for this request is already dispatched
-- CALL sp_cancel_request(3);
-- Request 4 has nothing dispatched yet, so it is cancelled and trigger
-- trg_allocation_au puts its water and ORS back into Madikeri's stock.
SELECT item_id, quantity FROM inventory WHERE warehouse_id = 1 AND item_id IN (3, 5);   -- before
CALL sp_cancel_request(4);
SELECT request_id, status FROM relief_request WHERE request_id = 4;                    -- CANCELLED
SELECT item_id, quantity FROM inventory WHERE warehouse_id = 1 AND item_id IN (3, 5);   -- after: +2,500 water, +1,200 ORS


-- ==========================================================================
-- 12. WHERE EACH DATABASE OBJECT SHOWS UP ON THE WEBSITE
-- ==========================================================================
-- Views
--   v_request_summary  Dashboard "Request queue"; Requests table; Allocation
--                      "Waiting requests"            (sections 2, 5, 6)
--   v_low_stock        Dashboard "Low stock" card and list   (section 2)
--   v_stock_status     the view v_low_stock is built on; Inventory shows the
--                      same REORDER/OK rule              (section 9)
--   v_unmet_demand     Dashboard "Unmet demand" and "Demand covered";
--                      Allocation "Unmet demand"         (sections 2, 6)
--
-- Function
--   fn_priority_score  the Priority column everywhere (inside
--                      v_request_summary) and the order "Run allocation"
--                      follows (inside sp_allocate_pending)
--
-- Procedures
--   sp_allocate_pending        "Run allocation" button        (section 11)
--   sp_allocate_request        called by sp_allocate_pending for each request
--   sp_cancel_request          "Cancel" button on Requests    (section 11)
--   sp_refresh_request_status  called by the triggers; sets the Status column
--
-- Triggers (the app never calls these; MySQL runs them by itself)
--   trg_donation_ai     "Record donation" adds to stock          (section 8)
--   trg_request_bi      "Submit request": only active disasters, only field
--                       officers and coordinators, status PENDING (section 4)
--   trg_allocation_bi   "Run allocation": never more than needed or in stock
--   trg_allocation_ai   "Run allocation": takes the units out of stock
--   trg_allocation_bu   "Mark dispatched" / "Confirm delivery": forward only (section 7)
--   trg_allocation_au   dispatch, delivery and cancel: refresh the request,
--                       return stock on cancel                    (sections 7, 11)
--
-- Constraints the forms run into
--   CHECK chk_zone_damage, chk_zone_pop    "Add zone"
--   UNIQUE uq_zone                         "Add zone" with a name already used
--   CHECK chk_donor_phone                  "Add donor"
--   CHECK chk_don_qty, 3 foreign keys      "Record donation"
--   CHECK chk_req_urgency, chk_ri_qty,
--   PRIMARY KEY (request_id, item_id)      "Submit request"
--   CHECK chk_inv_reorder                  "Save" reorder level
--   UNIQUE username                        "Create user"
--
-- Errors and the message the website shows (db.friendly_error, db.py)
--   1644  our own SIGNAL in a trigger or procedure -> that exact message
--   1062  duplicate entry      -> "This value already exists. Please use a different one."
--   1451  row still in use     -> "This record is still in use and cannot be changed."
--   1452  missing parent row   -> "The form refers to a record that does not exist."
--   3819  CHECK failed         -> "A value is outside the allowed range."
--   any other error            -> "The database rejected this change. Please check
--                                  the values and try again."
--   1045 1049 2002 2003 2006 2013 (cannot reach MySQL)
--                              -> the 503 "Database not reachable" page
-- ==========================================================================
