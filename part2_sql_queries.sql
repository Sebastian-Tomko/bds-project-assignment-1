-- =====================================================================
--  BDS Project Assignment 1 - Part 2, Subpart A: SQL   (requirements 1-23)
--  Database : fitness_centre (PostgreSQL), objects still in schema "public"
--  Run      : psql -U postgres -d fitness_centre -f part2_sql_queries.sql
--             or statement by statement in the pgAdmin Query Tool
--             (select a statement and press F5 / "Execute script")
--  Prerequisite: ddl_postgresql.sql + dml_postgresql.sql
-- =====================================================================

SET client_encoding = 'UTF8';

-- =====================================================================
-- REQ 1  Select only chosen columns of a table
-- =====================================================================
SELECT first_name, last_name, email
FROM person
ORDER BY last_name, first_name;

-- =====================================================================
-- REQ 2  Find a user/person by e-mail (sign-in lookup)
-- =====================================================================
SELECT p.person_id, p.first_name, p.last_name, p.email,
       ua.username, ua.is_active, ua.last_login_at
FROM person p
LEFT JOIN user_account ua ON ua.person_id = p.person_id
WHERE p.email = 'tomas.seda45@post.cz';

-- =====================================================================
-- REQ 3  INSERT, UPDATE, DELETE and ALTER TABLE
-- =====================================================================
-- 3a INSERT: a new customer registers at the Brno Centrum reception
INSERT INTO person (first_name, last_name, email, phone, date_of_birth)
VALUES ('Radka', 'Pešková', 'radka.peskova@seznam.cz', '+420 777 123 456', DATE '1996-04-18')
RETURNING person_id, first_name, last_name, created_at;

INSERT INTO member (person_id, home_branch_id, member_number, joined_on, marketing_consent)
SELECT person_id, 1, 'FH' || (100000 + (SELECT MAX(member_id) + 1 FROM member)), CURRENT_DATE, TRUE
FROM person
WHERE email = 'radka.peskova@seznam.cz'
RETURNING member_id, member_number, joined_on;

-- 3b UPDATE: price increase of the Monthly Premium plan by 5 %, rounded to whole CZK
UPDATE membership_plan
SET price = ROUND(price * 1.05, 0)
WHERE name = 'Monthly Premium'
RETURNING plan_id, name, price;

-- 3c DELETE: remove cancelled bookings of sessions that already took place (housekeeping)
DELETE FROM booking b
USING class_session s
WHERE s.session_id = b.session_id
  AND b.status = 'cancelled'
  AND s.starts_at < CURRENT_DATE - INTERVAL '21 days'
RETURNING b.booking_id, b.member_id, b.session_id;

-- 3d ALTER TABLE: new column with an estimate of burned calories (used in REQ 4d)
ALTER TABLE class_type
    ADD COLUMN estimated_calories SMALLINT;

UPDATE class_type
SET estimated_calories = CASE name
        WHEN 'Yoga Flow'               THEN 220
        WHEN 'Power Yoga'              THEN 330
        WHEN 'Pilates'                 THEN 260
        WHEN 'Indoor Cycling'          THEN 520
        WHEN 'HIIT'                    THEN 420
        WHEN 'CrossFit WOD'            THEN 650
        WHEN 'Zumba'                   THEN 450
        WHEN 'Body Pump'               THEN 480
        WHEN 'Stretching and Mobility' THEN 150
        WHEN 'Boxing Fitness'          THEN 600
    END;

-- =====================================================================
-- REQ 4a  WHERE / WHERE + AND / WHERE + OR / WHERE + BETWEEN
-- =====================================================================
-- WHERE: plans that can currently be purchased
SELECT name, duration_days, price
FROM membership_plan
WHERE is_available = TRUE;

-- WHERE + AND: active employees with a salary above 40 000 CZK
SELECT p.first_name, p.last_name, e.salary
FROM employee e
JOIN person p ON p.person_id = e.person_id
WHERE e.is_active = TRUE
  AND e.salary > 40000
ORDER BY e.salary DESC;

-- WHERE + OR: demanding classes - advanced level or at least 60 minutes long
SELECT name, difficulty_level, default_duration_minutes
FROM class_type
WHERE difficulty_level = 'advanced'
   OR default_duration_minutes >= 60;

-- WHERE + BETWEEN: payments between 1 000 and 4 000 CZK
SELECT payment_id, amount, paid_at
FROM payment
WHERE amount BETWEEN 1000 AND 4000
ORDER BY paid_at DESC;

-- =====================================================================
-- REQ 4b  LIKE / NOT LIKE
-- =====================================================================
-- persons using a Gmail address
SELECT first_name, last_name, email
FROM person
WHERE email LIKE '%@gmail.com';

-- customers only = everyone without a company e-mail
SELECT first_name, last_name, email
FROM person
WHERE email NOT LIKE '%@fithub.cz'
ORDER BY last_name;

-- =====================================================================
-- REQ 4c  SUBSTRING / TRIM / CONCAT / COALESCE
-- =====================================================================
-- SUBSTRING: numeric part of the member number and the person's initials
SELECT m.member_number,
       SUBSTRING(m.member_number FROM 3)::INT                          AS member_sequence,
       SUBSTRING(p.first_name FROM 1 FOR 1) || SUBSTRING(p.last_name FROM 1 FOR 1) AS initials
FROM member m
JOIN person p ON p.person_id = m.person_id
ORDER BY m.member_id
LIMIT 10;

-- TRIM: sanitising user input on the sign-in form (spaces + upper-case letters)
SELECT person_id, first_name, last_name, email
FROM person
WHERE email = LOWER(TRIM('   Jan.Novak@Post.cz  '));

-- CONCAT: full name and a printable branch address
SELECT CONCAT(b.name, ', ', a.street, ' ', a.house_number, ', ', a.postal_code, ' ', a.city) AS branch_address
FROM branch b
JOIN address a ON a.address_id = b.address_id;

-- COALESCE: contact list with defaults for missing values
SELECT CONCAT(p.first_name, ' ', p.last_name)               AS member_name,
       COALESCE(p.phone, 'no phone')                         AS phone,
       COALESCE(m.emergency_contact_name, 'not provided')    AS emergency_contact
FROM member m
JOIN person p ON p.person_id = m.person_id
ORDER BY p.last_name;

-- =====================================================================
-- REQ 4d  SUM / MIN / MAX / AVG
-- =====================================================================
-- SUM: total revenue from memberships in the last 12 months
SELECT SUM(amount) AS revenue_last_12_months_czk
FROM payment
WHERE paid_at >= CURRENT_DATE - INTERVAL '12 months';

-- MIN / MAX: cheapest and most expensive available plan
SELECT MIN(price) AS cheapest_plan_czk, MAX(price) AS most_expensive_plan_czk
FROM membership_plan
WHERE is_available;

-- AVG: average salary of active employees and average class calorie estimate
SELECT ROUND(AVG(salary), 2) AS avg_salary_czk
FROM employee
WHERE is_active;

SELECT ROUND(AVG(estimated_calories)) AS avg_calories_per_class
FROM class_type;

-- =====================================================================
-- REQ 4e  GROUP BY / GROUP BY + HAVING / GROUP BY + HAVING + WHERE
-- =====================================================================
-- GROUP BY: number of members per home branch
SELECT b.name AS branch, COUNT(*) AS members
FROM member m
JOIN branch b ON b.branch_id = m.home_branch_id
GROUP BY b.name
ORDER BY members DESC;

-- GROUP BY + HAVING: class types with more than 8 scheduled sessions
SELECT ct.name, COUNT(*) AS sessions
FROM class_session s
JOIN class_type ct ON ct.class_type_id = s.class_type_id
GROUP BY ct.name
HAVING COUNT(*) > 8
ORDER BY sessions DESC;

-- GROUP BY + HAVING + WHERE: payment methods that brought > 10 000 CZK in the last 90 days
SELECT pm.name AS payment_method, COUNT(*) AS payments, SUM(p.amount) AS total_czk
FROM payment p
JOIN payment_method pm ON pm.payment_method_id = p.payment_method_id
WHERE p.paid_at >= CURRENT_DATE - INTERVAL '90 days'
GROUP BY pm.name
HAVING SUM(p.amount) > 10000
ORDER BY total_czk DESC;

-- =====================================================================
-- REQ 4f  UNION ALL / UNION / DISTINCT / COUNT / EXCEPT / INTERSECT
-- =====================================================================
-- UNION ALL: one phone book of branches and employees (duplicates kept)
SELECT name AS contact, phone, 'branch' AS kind
FROM branch
UNION ALL
SELECT CONCAT(p.first_name, ' ', p.last_name), p.phone, 'employee'
FROM employee e
JOIN person p ON p.person_id = e.person_id
WHERE e.is_active AND p.phone IS NOT NULL
ORDER BY kind, contact;

-- UNION: every city where FitHub has a branch or a customer (duplicates removed)
SELECT a.city FROM branch b JOIN address a ON a.address_id = b.address_id
UNION
SELECT a.city FROM person p JOIN address a ON a.address_id = p.address_id
ORDER BY city;

-- DISTINCT: difficulty levels that are really offered
SELECT DISTINCT difficulty_level
FROM class_type
ORDER BY difficulty_level;

-- COUNT: number of attended class bookings
SELECT COUNT(*) AS attended_bookings
FROM booking
WHERE status = 'attended';

-- EXCEPT: members who are not (and never were) employees
SELECT person_id FROM member
EXCEPT
SELECT person_id FROM employee
ORDER BY person_id;

-- INTERSECT: persons who are both members and employees (staff training at the gym)
SELECT p.person_id, p.first_name, p.last_name
FROM person p
WHERE p.person_id IN (SELECT person_id FROM member
                      INTERSECT
                      SELECT person_id FROM employee);

-- =====================================================================
-- REQ 4g  LEFT JOIN / RIGHT JOIN / FULL OUTER JOIN / NATURAL JOIN
-- =====================================================================
-- LEFT JOIN: every specialization and how many trainers hold it (incl. zero)
SELECT s.name AS specialization, COUNT(es.employee_id) AS certified_trainers
FROM specialization s
LEFT JOIN employee_specialization es ON es.specialization_id = s.specialization_id
GROUP BY s.name
ORDER BY certified_trainers, s.name;

-- RIGHT JOIN: every job position and its employees (vacant positions show NULL)
SELECT jp.title, CONCAT(p.first_name, ' ', p.last_name) AS employee
FROM employee e
JOIN person p ON p.person_id = e.person_id
RIGHT JOIN job_position jp ON jp.position_id = e.position_id
ORDER BY jp.title;

-- FULL OUTER JOIN: members without an online account and accounts that are not members
SELECT m.member_number, ua.username,
       CASE WHEN m.member_id IS NULL  THEN 'account without membership'
            WHEN ua.user_account_id IS NULL THEN 'member without account'
            ELSE 'member with account' END AS situation
FROM member m
FULL OUTER JOIN user_account ua ON ua.person_id = m.person_id
WHERE m.member_id IS NULL OR ua.user_account_id IS NULL
ORDER BY situation, m.member_number, ua.username;

-- NATURAL JOIN: equipment with its type (the only common column is equipment_type_id)
SELECT serial_number, name AS equipment_type, category, purchase_price
FROM equipment
NATURAL JOIN equipment_type
ORDER BY category, name;

-- =====================================================================
-- REQ 5 and REQ 6 are theoretical - see the PDF documentation.
--  Small demonstration for REQ 5 (UNION vs UNION ALL):
-- =====================================================================
SELECT 'UNION ALL' AS operator, COUNT(*) AS rows_returned
FROM (SELECT branch_id FROM check_in UNION ALL SELECT home_branch_id FROM member) x
UNION ALL
SELECT 'UNION', COUNT(*)
FROM (SELECT branch_id FROM check_in UNION SELECT home_branch_id FROM member) y;

-- =====================================================================
-- REQ 7  LEFT JOIN + GROUP BY + HAVING + ORDER BY + AVG + DISTINCT in one query
--        Branch statistics for the last 30 days: unique visitors and the
--        average length of a visit (only branches with >= 3 unique visitors)
-- =====================================================================
SELECT b.name                                                        AS branch,
       COUNT(DISTINCT c.member_id)                                   AS unique_visitors,
       COUNT(c.check_in_id)                                          AS visits,
       ROUND(AVG(EXTRACT(EPOCH FROM (c.checked_out_at - c.checked_in_at)) / 60), 1) AS avg_visit_minutes
FROM branch b
LEFT JOIN check_in c
       ON c.branch_id = b.branch_id
      AND c.checked_in_at >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY b.branch_id, b.name
HAVING COUNT(DISTINCT c.member_id) >= 3
ORDER BY avg_visit_minutes DESC;

-- =====================================================================
-- REQ 8  Aggregate function with GROUP BY and HAVING
--        Members who paid more than 5 000 CZK in total
-- =====================================================================
SELECT ms.member_id, SUM(p.amount) AS total_paid_czk, COUNT(*) AS payments
FROM payment p
JOIN membership ms ON ms.membership_id = p.membership_id
GROUP BY ms.member_id
HAVING SUM(p.amount) > 5000
ORDER BY total_paid_czk DESC;

-- =====================================================================
-- REQ 9  Join of at least three tables with GROUP BY, COUNT and HAVING
--        Trainers with more than 15 attended participants
-- =====================================================================
SELECT CONCAT(p.first_name, ' ', p.last_name) AS trainer,
       COUNT(DISTINCT s.session_id)           AS sessions_led,
       COUNT(bk.booking_id)                   AS attended_participants
FROM employee e
JOIN person p         ON p.person_id = e.person_id
JOIN class_session s  ON s.trainer_id = e.employee_id
JOIN booking bk       ON bk.session_id = s.session_id AND bk.status = 'attended'
GROUP BY e.employee_id, p.first_name, p.last_name
HAVING COUNT(bk.booking_id) > 15
ORDER BY attended_participants DESC;

-- =====================================================================
-- REQ 10  Data from the past 36 hours (1 day + 12 hours), no hard-coded dates
-- =====================================================================
-- interval arithmetic
SELECT c.check_in_id, p.first_name, p.last_name, b.name AS branch, c.checked_in_at, c.checked_out_at
FROM check_in c
JOIN member m  ON m.member_id = c.member_id
JOIN person p  ON p.person_id = m.person_id
JOIN branch b  ON b.branch_id = c.branch_id
WHERE c.checked_in_at >= LOCALTIMESTAMP - INTERVAL '1 day 12 hours'
ORDER BY c.checked_in_at DESC;

-- 10a programmatically with date/time functions (make_interval + now())
SELECT COUNT(*) AS check_ins_last_36_hours,
       now()::timestamp - make_interval(days => 1, hours => 12) AS window_start,
       now()::timestamp                                         AS window_end
FROM check_in
WHERE checked_in_at >= now()::timestamp - make_interval(days => 1, hours => 12);

-- =====================================================================
-- REQ 11  Data from the previous calendar month (from its first day)
-- =====================================================================
SELECT p.payment_id, p.amount, p.paid_at
FROM payment p
WHERE p.paid_at >= date_trunc('month', CURRENT_DATE) - INTERVAL '1 month'   -- 1st day of previous month
  AND p.paid_at <  date_trunc('month', CURRENT_DATE)                        -- 1st day of current month
ORDER BY p.paid_at;

-- =====================================================================
-- REQ 12  Removing diacritics - search must match "Šeda" and "Seda"
--         Sample data already contains Czech names (Šeda, Dvořáková, Růžička, ...)
-- =====================================================================
CREATE EXTENSION IF NOT EXISTS unaccent;

SELECT last_name, unaccent(last_name) AS without_diacritics
FROM person
WHERE last_name IN ('Šeda', 'Dvořáková', 'Růžička', 'Šťastná', 'Řezníčková');

-- search for "seda" finds both Tomáš Šeda and Lukas Seda
SELECT person_id, first_name, last_name, email
FROM person
WHERE lower(unaccent(last_name)) = lower(unaccent('Seda'));

-- unaccent() is only STABLE, so it cannot be used in an index. An IMMUTABLE
-- wrapper with a fixed dictionary allows an expression index (REQ 18).
CREATE OR REPLACE FUNCTION f_unaccent(p_text TEXT)
RETURNS TEXT
LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT
AS $$ SELECT public.unaccent('public.unaccent'::regdictionary, p_text) $$;

-- prefix search independent of accents and case ("sed" -> Šeda, Seda, Sedláček)
SELECT person_id, first_name, last_name
FROM person
WHERE lower(f_unaccent(last_name)) LIKE lower(f_unaccent('sed')) || '%';

-- =====================================================================
-- REQ 13  Pagination with LIMIT and OFFSET (page 3, 10 rows per page)
-- =====================================================================
SELECT person_id, first_name, last_name, email
FROM person
ORDER BY last_name, first_name, person_id       -- stable, deterministic ordering
LIMIT 10 OFFSET 20;                             -- OFFSET = (page - 1) * page_size

-- =====================================================================
-- REQ 14  Subquery in the FROM clause
--         Average number of visits per member in each branch (last 30 days)
-- =====================================================================
SELECT b.name AS branch,
       ROUND(AVG(v.visits), 2) AS avg_visits_per_member,
       MAX(v.visits)           AS most_visits
FROM (
        SELECT member_id, branch_id, COUNT(*) AS visits
        FROM check_in
        WHERE checked_in_at >= CURRENT_DATE - INTERVAL '30 days'
        GROUP BY member_id, branch_id
     ) AS v
JOIN branch b ON b.branch_id = v.branch_id
GROUP BY b.name
ORDER BY avg_visits_per_member DESC;

-- =====================================================================
-- REQ 15  Subquery in the WHERE clause
--         Members who have an active membership but never booked a class
-- =====================================================================
SELECT m.member_number, p.first_name, p.last_name
FROM member m
JOIN person p ON p.person_id = m.person_id
WHERE m.member_id NOT IN (SELECT b.member_id FROM booking b)
  AND m.member_id IN (SELECT ms.member_id
                      FROM membership ms
                      WHERE CURRENT_DATE BETWEEN ms.start_date AND ms.end_date);

-- =====================================================================
-- REQ 16  Join of at least five tables
--         Upcoming bookings with member, class, room, branch and trainer (8 tables)
-- =====================================================================
SELECT s.starts_at,
       ct.name                                   AS class,
       br.name                                   AS branch,
       r.name                                    AS room,
       CONCAT(tp.first_name, ' ', tp.last_name)  AS trainer,
       CONCAT(mp.first_name, ' ', mp.last_name)  AS member,
       bk.status
FROM booking bk
JOIN member m          ON m.member_id = bk.member_id
JOIN person mp         ON mp.person_id = m.person_id
JOIN class_session s   ON s.session_id = bk.session_id
JOIN class_type ct     ON ct.class_type_id = s.class_type_id
JOIN room r            ON r.room_id = s.room_id
JOIN branch br         ON br.branch_id = r.branch_id
JOIN employee e        ON e.employee_id = s.trainer_id
JOIN person tp         ON tp.person_id = e.person_id
WHERE s.starts_at > LOCALTIMESTAMP
  AND bk.status = 'booked'
ORDER BY s.starts_at, member
LIMIT 25;

-- =====================================================================
-- REQ 17  Stronger integrity constraints
-- =====================================================================
-- shorter, realistic VARCHAR lengths and format checks
ALTER TABLE person
    ALTER COLUMN email TYPE VARCHAR(120),
    ADD CONSTRAINT ck_person_email_format CHECK (email ~* '^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$'),
    ADD CONSTRAINT ck_person_phone_format CHECK (phone ~ '^\+?[0-9 ]{9,17}$'),
    ADD CONSTRAINT ck_person_birth_date   CHECK (date_of_birth BETWEEN DATE '1900-01-01' AND CURRENT_DATE);

-- e-mail must be unique case-insensitively (Jan.Novak@x.cz = jan.novak@x.cz)
CREATE UNIQUE INDEX uq_person_email_lower ON person (lower(email));

ALTER TABLE user_account
    ADD CONSTRAINT ck_user_account_username CHECK (username ~ '^[a-z0-9._]{3,40}$');

ALTER TABLE branch
    ADD CONSTRAINT ck_branch_opening_hours CHECK (closing_time > opening_time);

ALTER TABLE room
    ADD CONSTRAINT ck_room_capacity CHECK (capacity > 0);

ALTER TABLE employee
    ADD CONSTRAINT ck_employee_salary      CHECK (salary >= 0),
    ADD CONSTRAINT ck_employee_termination CHECK (termination_date IS NULL OR termination_date >= hire_date),
    ADD CONSTRAINT ck_employee_active      CHECK (NOT (is_active AND termination_date IS NOT NULL AND termination_date < CURRENT_DATE));

ALTER TABLE membership_plan
    ADD CONSTRAINT ck_plan_price    CHECK (price >= 0),
    ADD CONSTRAINT ck_plan_duration CHECK (duration_days > 0),
    ADD CONSTRAINT ck_plan_visits   CHECK (max_visits_per_week IS NULL OR max_visits_per_week BETWEEN 1 AND 7);

ALTER TABLE membership
    ADD CONSTRAINT ck_membership_dates CHECK (end_date >= start_date);

ALTER TABLE payment
    ADD CONSTRAINT ck_payment_amount   CHECK (amount > 0),
    ADD CONSTRAINT ck_payment_currency CHECK (currency ~ '^[A-Z]{3}$');

ALTER TABLE class_session
    ADD CONSTRAINT ck_session_time     CHECK (ends_at > starts_at),
    ADD CONSTRAINT ck_session_capacity CHECK (max_participants > 0);

ALTER TABLE check_in
    ADD CONSTRAINT ck_check_in_times CHECK (checked_out_at IS NULL OR checked_out_at > checked_in_at);

ALTER TABLE equipment
    ADD CONSTRAINT uq_equipment_serial_number UNIQUE (serial_number),
    ADD CONSTRAINT ck_equipment_price         CHECK (purchase_price >= 0);

ALTER TABLE maintenance_record
    ADD CONSTRAINT ck_maintenance_cost CHECK (cost >= 0);

-- 17a Foreign-key cascading rules (default was NO ACTION everywhere)
-- intersection rows have no meaning without their parents -> CASCADE
ALTER TABLE user_account_role
    DROP CONSTRAINT user_account_role_user_account_id_fkey,
    ADD  CONSTRAINT user_account_role_user_account_id_fkey
         FOREIGN KEY (user_account_id) REFERENCES user_account (user_account_id) ON DELETE CASCADE,
    DROP CONSTRAINT user_account_role_role_id_fkey,
    ADD  CONSTRAINT user_account_role_role_id_fkey
         FOREIGN KEY (role_id) REFERENCES app_role (role_id) ON DELETE CASCADE;

ALTER TABLE employee_specialization
    DROP CONSTRAINT employee_specialization_employee_id_fkey,
    ADD  CONSTRAINT employee_specialization_employee_id_fkey
         FOREIGN KEY (employee_id) REFERENCES employee (employee_id) ON DELETE CASCADE;

-- deleting a person (GDPR "right to be forgotten") removes the sign-in account
ALTER TABLE user_account
    DROP CONSTRAINT user_account_person_id_fkey,
    ADD  CONSTRAINT user_account_person_id_fkey
         FOREIGN KEY (person_id) REFERENCES person (person_id) ON DELETE CASCADE;

-- a removed (wrongly created) class session takes its bookings with it
ALTER TABLE booking
    DROP CONSTRAINT booking_session_id_fkey,
    ADD  CONSTRAINT booking_session_id_fkey
         FOREIGN KEY (session_id) REFERENCES class_session (session_id) ON DELETE CASCADE;

-- the address is optional for a person: deleting it only clears the reference
ALTER TABLE person
    DROP CONSTRAINT person_address_id_fkey,
    ADD  CONSTRAINT person_address_id_fkey
         FOREIGN KEY (address_id) REFERENCES address (address_id) ON DELETE SET NULL;

-- maintenance history must survive when the technician's record is deleted -> SET NULL
-- (NO ACTION would block the delete, CASCADE would destroy the equipment history)
ALTER TABLE maintenance_record
    DROP CONSTRAINT maintenance_record_employee_id_fkey,
    ADD  CONSTRAINT maintenance_record_employee_id_fkey
         FOREIGN KEY (employee_id) REFERENCES employee (employee_id) ON DELETE SET NULL;

-- financial records must never disappear: RESTRICT (checked immediately, not deferrable)
ALTER TABLE payment
    DROP CONSTRAINT payment_membership_id_fkey,
    ADD  CONSTRAINT payment_membership_id_fkey
         FOREIGN KEY (membership_id) REFERENCES membership (membership_id) ON DELETE RESTRICT;

-- a renamed key (e.g. member number) is propagated automatically - no other
-- table references a natural key, so ON UPDATE CASCADE is not needed.

-- list of FK rules after the change
SELECT conrelid::regclass AS table_name, conname AS constraint_name,
       CASE confdeltype WHEN 'a' THEN 'NO ACTION' WHEN 'r' THEN 'RESTRICT'
                        WHEN 'c' THEN 'CASCADE'   WHEN 'n' THEN 'SET NULL' WHEN 'd' THEN 'SET DEFAULT' END AS on_delete
FROM pg_constraint
WHERE contype = 'f' AND connamespace = 'public'::regnamespace
ORDER BY on_delete, table_name;

-- =====================================================================
-- REQ 18  Indexes and EXPLAIN
-- =====================================================================
-- 18a The demo runs in a transaction with 300 000 historical check-ins, so
--     the planner has a realistic table size; ROLLBACK removes the demo data.
BEGIN;

INSERT INTO check_in (member_id, branch_id, checked_in_at, checked_out_at)
SELECT 1 + (g % 38),
       1 + (g % 4),
       ts,
       ts + INTERVAL '75 minutes'
FROM (SELECT g, LOCALTIMESTAMP(0) - INTERVAL '40 days' - (g * INTERVAL '3 minutes') AS ts
      FROM generate_series(1, 300000) AS g) x;

ANALYZE check_in;

-- (1) WITHOUT index: Parallel Seq Scan over the whole table
EXPLAIN (ANALYZE, BUFFERS)
SELECT check_in_id, member_id, checked_in_at
FROM check_in
WHERE checked_in_at BETWEEN LOCALTIMESTAMP - INTERVAL '400 days' AND LOCALTIMESTAMP - INTERVAL '399 days';

CREATE INDEX idx_check_in_checked_in_at ON check_in (checked_in_at);
ANALYZE check_in;

-- (2) WITH index: Index Scan / Bitmap Index Scan reads only matching rows
EXPLAIN (ANALYZE, BUFFERS)
SELECT check_in_id, member_id, checked_in_at
FROM check_in
WHERE checked_in_at BETWEEN LOCALTIMESTAMP - INTERVAL '400 days' AND LOCALTIMESTAMP - INTERVAL '399 days';

ROLLBACK;   -- demo data and demo index are discarded

-- 18b Permanent indexes for the application workload
-- time-window queries (REQ 10, dashboard "who is in the gym")
CREATE INDEX idx_check_in_checked_in_at   ON check_in (checked_in_at);
-- visit history of one member (member profile page)
CREATE INDEX idx_check_in_member_time     ON check_in (member_id, checked_in_at DESC);
-- PostgreSQL does not index foreign keys automatically: free-spot counting
-- (fn_session_free_spots) and ON DELETE CASCADE from class_session need it
CREATE INDEX idx_booking_session          ON booking (session_id, status);
-- timetable: upcoming sessions
CREATE INDEX idx_class_session_starts_at  ON class_session (starts_at);
-- membership validity check during every booking / check-in
CREATE INDEX idx_membership_member_dates  ON membership (member_id, start_date, end_date);
-- monthly financial reports (REQ 11)
CREATE INDEX idx_payment_paid_at          ON payment (paid_at);
CREATE INDEX idx_payment_membership       ON payment (membership_id);
-- accent-insensitive search of people by surname (REQ 12)
CREATE INDEX idx_person_last_name_unaccent ON person (lower(f_unaccent(last_name)) text_pattern_ops);

-- the expression index is used for the "Seda/Šeda" search
SET enable_seqscan = off;          -- the table is small; force the planner to show the index
EXPLAIN
SELECT person_id, first_name, last_name
FROM person
WHERE lower(f_unaccent(last_name)) LIKE 'sed%';
RESET enable_seqscan;

-- =====================================================================
-- REQ 20  User-defined function (created before REQ 19 because the
--         trigger and the procedure use it)
--         fn_session_free_spots: number of free places in a class session
-- =====================================================================
CREATE OR REPLACE FUNCTION fn_session_free_spots(p_session_id BIGINT)
RETURNS INTEGER
LANGUAGE sql
STABLE
SECURITY DEFINER                -- counts all bookings even when RLS (REQ 27) hides other members' rows
SET search_path = public
AS $$
    SELECT s.max_participants
           - COUNT(b.booking_id) FILTER (WHERE b.status IN ('booked', 'attended'))
    FROM class_session s
    LEFT JOIN booking b ON b.session_id = s.session_id
    WHERE s.session_id = p_session_id
    GROUP BY s.max_participants;
$$;

-- timetable for the next 7 days with free places
SELECT s.session_id, ct.name, s.starts_at, s.max_participants,
       fn_session_free_spots(s.session_id) AS free_spots
FROM class_session s
JOIN class_type ct ON ct.class_type_id = s.class_type_id
WHERE s.starts_at BETWEEN LOCALTIMESTAMP AND LOCALTIMESTAMP + INTERVAL '7 days'
  AND NOT s.is_cancelled
ORDER BY s.starts_at;

-- =====================================================================
-- REQ 21  Custom trigger
--         trg_booking_capacity: a booking can not be created (or re-activated)
--         when the session is cancelled or already full - protects the rule
--         even for inserts that do not go through the stored procedure.
-- =====================================================================
CREATE OR REPLACE FUNCTION trg_fn_booking_capacity()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_cancelled BOOLEAN;
BEGIN
    IF NEW.status IN ('booked', 'attended')
       AND (TG_OP = 'INSERT' OR OLD.status NOT IN ('booked', 'attended')) THEN

        SELECT is_cancelled INTO v_cancelled
        FROM class_session
        WHERE session_id = NEW.session_id;

        IF v_cancelled THEN
            RAISE EXCEPTION 'Class session % is cancelled', NEW.session_id
                USING ERRCODE = 'check_violation';
        END IF;

        IF fn_session_free_spots(NEW.session_id) <= 0 THEN
            RAISE EXCEPTION 'Class session % is fully booked', NEW.session_id
                USING ERRCODE = 'check_violation',
                      HINT = 'Choose another session or join the waiting list.';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_booking_capacity
    BEFORE INSERT OR UPDATE OF status ON booking
    FOR EACH ROW
    EXECUTE FUNCTION trg_fn_booking_capacity();

-- test: the trigger rejects a booking for a cancelled session
DO $$
BEGIN
    INSERT INTO booking (member_id, session_id, status)
    SELECT 2, session_id, 'booked' FROM class_session WHERE is_cancelled ORDER BY session_id DESC LIMIT 1;
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'Trigger worked: %', SQLERRM;
END $$;

-- =====================================================================
-- REQ 19  Stored procedure
--         sp_book_class(member, session): the booking use case of the member
--         portal. Validates the session (exists, not cancelled, in the future),
--         the member's membership (active, includes group classes on that day)
--         and re-activates a previously cancelled booking. Capacity is
--         enforced by the trigger; the session row is locked (FOR UPDATE) so
--         two concurrent calls can not both take the last free place.
-- =====================================================================
CREATE OR REPLACE PROCEDURE sp_book_class(p_member_id BIGINT, p_session_id BIGINT)
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
    v_session class_session%ROWTYPE;
    v_rows    INTEGER;
BEGIN
    SELECT * INTO v_session
    FROM class_session
    WHERE session_id = p_session_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Class session % does not exist', p_session_id;
    ELSIF v_session.is_cancelled THEN
        RAISE EXCEPTION 'Class session % is cancelled', p_session_id;
    ELSIF v_session.starts_at <= LOCALTIMESTAMP THEN
        RAISE EXCEPTION 'Class session % has already started', p_session_id;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM membership ms
        JOIN membership_plan mp ON mp.plan_id = ms.plan_id
        WHERE ms.member_id = p_member_id
          AND ms.status = 'active'
          AND mp.includes_group_classes
          AND v_session.starts_at::date BETWEEN ms.start_date AND ms.end_date
    ) THEN
        RAISE EXCEPTION 'Member % has no active membership with group classes on %',
            p_member_id, v_session.starts_at::date;
    END IF;

    INSERT INTO booking (member_id, session_id, status, booked_at)
    VALUES (p_member_id, p_session_id, 'booked', LOCALTIMESTAMP)
    ON CONFLICT (member_id, session_id) DO UPDATE
        SET status = 'booked', booked_at = LOCALTIMESTAMP
        WHERE booking.status = 'cancelled';

    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows = 0 THEN
        RAISE EXCEPTION 'Member % is already booked for session %', p_member_id, p_session_id;
    END IF;

    RAISE NOTICE 'Booking confirmed: member %, session % (% free places left)',
        p_member_id, p_session_id, fn_session_free_spots(p_session_id);
END;
$$;

-- member 3 (Tomáš Šeda, Annual Premium) books session 61 = tomorrow 17:30,
-- Pilates in Brno Centrum (sample data are relative to the current date)
CALL sp_book_class(3, 61);

-- calling it a second time fails: "Member 3 is already booked for session 61"
-- CALL sp_book_class(3, 61);

-- member 9 has no valid membership -> the procedure refuses the booking
DO $$
BEGIN
    CALL sp_book_class(9, 61);
EXCEPTION WHEN raise_exception THEN
    RAISE NOTICE 'Procedure refused booking: %', SQLERRM;
END $$;

SELECT b.booking_id, b.member_id, b.session_id, b.status, b.booked_at
FROM booking b
WHERE b.member_id = 3
ORDER BY b.booked_at DESC
LIMIT 3;

-- =====================================================================
-- REQ 22  Complex view
--         v_member_overview: one row per member for the reception dashboard -
--         person data, home branch, current plan and its validity, visits in
--         the last 30 days, upcoming bookings and lifetime spend.
-- =====================================================================
CREATE OR REPLACE VIEW v_member_overview AS
SELECT m.member_id,
       m.member_number,
       p.first_name,
       p.last_name,
       p.email,
       b.name                                         AS home_branch,
       cur.plan_name                                  AS current_plan,
       cur.status                                     AS membership_status,
       cur.end_date                                   AS valid_until,
       CASE WHEN cur.membership_id IS NULL                THEN 'no valid membership'
            WHEN cur.end_date - CURRENT_DATE <= 7         THEN 'expiring soon'
            ELSE 'valid' END                          AS membership_state,
       (SELECT COUNT(*)
        FROM check_in c
        WHERE c.member_id = m.member_id
          AND c.checked_in_at >= CURRENT_DATE - INTERVAL '30 days')  AS visits_last_30_days,
       (SELECT COUNT(*)
        FROM booking bk
        JOIN class_session s ON s.session_id = bk.session_id
        WHERE bk.member_id = m.member_id
          AND bk.status = 'booked'
          AND s.starts_at > LOCALTIMESTAMP)                          AS upcoming_bookings,
       COALESCE(pay.total_paid, 0)                    AS total_paid_czk
FROM member m
JOIN person p ON p.person_id = m.person_id
JOIN branch b ON b.branch_id = m.home_branch_id
LEFT JOIN LATERAL (
        SELECT ms.membership_id, mp.name AS plan_name, ms.status, ms.end_date
        FROM membership ms
        JOIN membership_plan mp ON mp.plan_id = ms.plan_id
        WHERE ms.member_id = m.member_id
          AND ms.status IN ('active', 'frozen')
          AND CURRENT_DATE BETWEEN ms.start_date AND ms.end_date
        ORDER BY ms.end_date DESC
        LIMIT 1
     ) cur ON TRUE
LEFT JOIN (
        SELECT ms.member_id, SUM(py.amount) AS total_paid
        FROM payment py
        JOIN membership ms ON ms.membership_id = py.membership_id
        GROUP BY ms.member_id
     ) pay ON pay.member_id = m.member_id;

SELECT *
FROM v_member_overview
WHERE membership_state <> 'valid'
ORDER BY valid_until NULLS FIRST;

-- =====================================================================
-- REQ 23  Materialized view
--         mv_class_attendance_stats: attendance statistics of each class type
--         in each branch for the last 90 days. The query touches five tables
--         and hundreds of bookings; management opens the report daily, so the
--         result is pre-computed once a night (REFRESH) instead of being
--         recalculated on every page load.
-- =====================================================================
CREATE MATERIALIZED VIEW mv_class_attendance_stats AS
SELECT br.branch_id,
       br.name                                                    AS branch,
       ct.class_type_id,
       ct.name                                                    AS class_type,
       ct.difficulty_level,
       COUNT(DISTINCT s.session_id)                               AS sessions_held,
       COUNT(DISTINCT s.trainer_id)                               AS trainers,
       COUNT(bk.booking_id)                                       AS confirmed_bookings,
       COUNT(bk.booking_id) FILTER (WHERE bk.status = 'attended') AS attended,
       ROUND(100.0 * COUNT(bk.booking_id) FILTER (WHERE bk.status = 'attended')
             / NULLIF(COUNT(bk.booking_id), 0), 1)                AS attendance_rate_pct,
       ROUND(COUNT(bk.booking_id) FILTER (WHERE bk.status = 'attended')::NUMERIC
             / COUNT(DISTINCT s.session_id), 2)                   AS avg_attendees_per_session,
       SUM(ct.estimated_calories) FILTER (WHERE bk.status = 'attended') AS calories_burned_total,
       MAX(s.starts_at)                                           AS last_session_at,
       LOCALTIMESTAMP(0)                                          AS refreshed_at
FROM class_session s
JOIN class_type ct   ON ct.class_type_id = s.class_type_id
JOIN room r          ON r.room_id = s.room_id
JOIN branch br       ON br.branch_id = r.branch_id
JOIN employee e      ON e.employee_id = s.trainer_id
LEFT JOIN booking bk ON bk.session_id = s.session_id
                    AND bk.status IN ('attended', 'no_show')
WHERE s.is_cancelled = FALSE
  AND s.starts_at >= CURRENT_DATE - INTERVAL '90 days'
  AND s.starts_at <  CURRENT_DATE
  AND e.is_active
  AND (ct.difficulty_level <> 'beginner' OR s.max_participants >= 12)
GROUP BY br.branch_id, br.name, ct.class_type_id, ct.name, ct.difficulty_level
HAVING COUNT(DISTINCT s.session_id) >= 2
WITH DATA;

-- unique index = required for REFRESH ... CONCURRENTLY (readers are not blocked)
CREATE UNIQUE INDEX uq_mv_class_attendance_stats ON mv_class_attendance_stats (branch_id, class_type_id);

SELECT branch, class_type, sessions_held, confirmed_bookings, attended,
       attendance_rate_pct, avg_attendees_per_session
FROM mv_class_attendance_stats
ORDER BY branch, attendance_rate_pct DESC;

-- nightly refresh (e.g. from cron / pg_cron)
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_class_attendance_stats;
