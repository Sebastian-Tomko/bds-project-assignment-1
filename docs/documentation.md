---
title: "Project Assignment 1: Database Design, SQL and Security"
subtitle: "FitHub - fitness centre chain management database"
author:
  - "Course: BPC-BDS Databazove systemy"
  - "Student: Sebastian Dusan Tomko"
date: "Brno, November 2026"
---


# Section 1: Database Design (Part 1)

## 1.1 Application description

**FitHub** is an information system for a chain of fitness centres. The chain currently runs four branches (two in Brno, one in Prague and one in Ostrava) and the database is the single source of truth for customers, staff, products, group classes, visits and equipment of all branches.

**Customers.** A visitor can browse the public timetable and register an online account. After buying a membership plan at the reception or online (monthly, quarterly, annual, student or off-peak plan) the person becomes a *member* with a member number, a home branch and an emergency contact. Each purchase creates a *membership* with a validity period and a status (active, expired, frozen, cancelled) and one or more *payments* - an annual plan can be paid in two instalments, every payment stores the method (cash, card, online gateway, benefit voucher), the amount actually paid and a gateway reference. Members sign in to the member portal, where they book and cancel group classes, see their visit history and payments and update their profile.

**Group classes.** The chain offers class types such as Yoga Flow, Indoor Cycling, CrossFit WOD or Zumba. A *class session* is a concrete occurrence of a class type in a given room at a given time, led by a trainer, with a booking limit. Members book sessions; a booking records when it was made and whether the member attended, did not show up or cancelled. The system must never allow more bookings than places and only members whose plan includes group classes may book.

**Visits.** Every entrance and exit at the reception (or turnstile) is stored as a *check-in*. Reception staff see who is in the gym right now, managers see the occupancy of each branch and the average length of a visit. A member may visit any branch, therefore the visited branch is stored with each check-in.

**Staff.** Employees (managers, personal trainers, group instructors, receptionists, a maintenance technician) are persons with an employment record - branch, job position, hire and termination date, salary and bank account. Trainers hold certified *specialisations* (Yoga, Pilates, CrossFit, ...). Salaries and bank accounts are sensitive data that only HR may read.

**Equipment.** Each machine (treadmill, leg press, power rack, ...) is placed in a room, has a type with a prescribed service interval, a serial number and a purchase price. Every service intervention - by the internal technician or by an external company - is recorded with its cost.

**Sign-in and authorisation.** Every person who uses an application (member portal or staff application) has exactly one *user account* with a username and a bcrypt password hash. Accounts receive one or more *application roles* (admin, manager, trainer, receptionist, member, technician), which drive what the user may see and do. Additionally, the database itself is protected by dedicated database roles, row-level security and auditing (Section 2).

**Target use.** The database serves an OLTP web application with roughly 150 concurrent connections: many short transactions (bookings, check-ins, payments) during opening hours and analytical reports (attendance statistics, revenue per month) that are pre-computed at night. Typical questions the database answers: *Is the member allowed to enter today? How many places are left in tonight's spinning class? Who has not paid? Which classes have the lowest attendance? Which machines are due for service?*

## 1.2 Requirements gathering - simulated interview

**Project:** FitHub - fitness centre chain management database

**Participants:**

* **Interviewer:** Database Designer
* **Client:** Operations Manager of the FitHub fitness centre chain

**1. General Business Overview**

**Q1:** What type of business do you operate?\
**A:** We run a chain of fitness centres. Customers buy memberships, use the gym floor and attend group classes such as yoga, spinning or CrossFit led by our trainers.

**Q2:** How many fitness centres do you have?\
**A:** Four - two in Brno, one in Prague and one in Ostrava. We plan to open two more next year.

*Design implication:* The database must support any number of locations through a dedicated `branch` table; nothing may be bound to a single location.

**2. Branches and Rooms**

**Q3:** What information do you store about each branch?\
**A:** Name, address, phone, e-mail, opening and closing time and the date it was opened.

**Q4:** Does each branch have its own address, or can branches share one?\
**A:** Every branch has exactly one address and no two branches are in the same building.

**Q5:** How is a branch divided?\
**A:** Into rooms - the main gym floor, studios, a spinning room. Every room has a capacity given by safety rules.

*Design implication:* Addresses are stored in a separate `address` table (they are also used for customers). One-to-one relationship between `branch` and `address` (mandatory for the branch, enforced by a UNIQUE foreign key). One-to-many relationship between `branch` and `room`.

**3. Customers and Members**

**Q6:** What do you need to know about a customer?\
**A:** Name, e-mail, phone, date of birth and, for invoices, an address. Phone and address are optional. Members also have a member card number, a home branch, an emergency contact and a marketing consent.

**Q7:** Can one of your employees also be a customer?\
**A:** Yes, for example our receptionist trains here as a regular member.

**Q8:** Can a member visit other branches than the home branch?\
**A:** Yes, a membership is valid in all branches.

*Design implication:* Common personal data are stored once in a `person` table. Being a member and being an employee are two independent roles, each a one-to-one relationship with `person` (`member`, `employee`). `person.address_id` is optional (0..1). One-to-many relationship between `branch` and `member` (home branch).

**4. Membership Plans, Memberships and Payments**

**Q9:** What products do you sell?\
**A:** Monthly, quarterly and annual premium plans, a basic plan without classes, a student plan and an off-peak plan. Some plans limit the number of visits per week. Prices change and old plans are discontinued.

**Q10:** What happens when a customer renews a membership?\
**A:** A new period of the same or of another plan starts. We need the whole history - start, end and status of each period.

**Q11:** Can a membership be paused?\
**A:** Yes, for illness it is frozen and its end date is extended. It can also be cancelled.

**Q12:** How do customers pay?\
**A:** Cash, card at the reception, online card, bank transfer, Apple/Google Pay or employee benefit vouchers. The annual plan can be paid in two instalments and we often give discounts.

*Design implication:* `membership_plan` with price, duration, `includes_group_classes`, `max_visits_per_week` and `is_available`. Each purchased period is a `membership` row with `start_date`, `end_date` and `status` (one-to-many from `member` and from `membership_plan`). The end date is stored, not computed, because freezing changes it. One-to-many relationship between `membership` and `payment` (instalments); the payment stores the amount actually paid, independent of the current plan price. Payment methods are a catalogue table.

**5. Group Classes and Bookings**

**Q13:** How do group classes work?\
**A:** We have class types (Yoga Flow, Indoor Cycling, CrossFit WOD, Zumba, ...) with a difficulty level and a typical length. Every week there is a timetable: a class takes place in a room, at a given time, with a trainer and a booking limit. Sometimes a class is cancelled.

**Q14:** How do members sign up for a class?\
**A:** They book a place in the member portal and can cancel it. At the class the trainer records who attended and who did not show up.

**Q15:** Who is allowed to book?\
**A:** Only members whose current plan includes group classes, and never more people than the booking limit.

*Design implication:* `class_type` (catalogue) and `class_session` (a concrete occurrence; one-to-many from `class_type`, `room` and the trainer in `employee`). Many-to-many relationship between `member` and `class_session` resolved by the intersection table `booking` with the attributes `booked_at` and `status` (booked, attended, no_show, cancelled). The booking rules are enforced in the database by a stored procedure and a trigger.

**6. Visits**

**Q16:** Do you record visits to the gym?\
**A:** Yes, every entrance and exit at the reception. We want to know who is in the gym right now and how long people stay.

*Design implication:* `check_in` table with `member_id`, the visited `branch_id`, `checked_in_at` and an optional `checked_out_at` (NULL = still inside). One-to-many relationships from `member` and from `branch`.

**7. Employees and Trainer Specialisations**

**Q17:** Which types of employees do you have?\
**A:** Branch managers, personal trainers, group fitness instructors, receptionists and a maintenance technician.

**Q18:** What do you store about employees?\
**A:** Branch, job position, hire date, termination date, monthly salary and bank account for the salary.

**Q19:** Do trainers have certifications?\
**A:** Yes, a trainer can hold several (Yoga, Pilates, CrossFit, nutrition coaching, ...) and the same certification is held by several trainers. We record when it was obtained and the certificate number.

**Q20:** Who may see salaries and bank accounts?\
**A:** Only HR and the owner.

*Design implication:* `employee` is a one-to-one role of `person`, with one-to-many relationships from `branch` and `job_position`. Many-to-many relationship between `employee` and `specialization` through the intersection table `employee_specialization` (attributes `certified_on`, `certificate_number`). Salary and bank account require column-level privileges and encryption (Part 2).

**8. Equipment and Maintenance**

**Q21:** Do you track the machines?\
**A:** Yes - type, room, serial number, purchase date and price, and whether it is out of order. Each type has a prescribed service interval.

**Q22:** Who services the machines?\
**A:** Our technician, or an external service company for bigger repairs. We need the history of every intervention with its cost.

*Design implication:* `equipment_type` (catalogue with `maintenance_interval_days`), `equipment` (one-to-many from `equipment_type` and `room`) and `maintenance_record` (one-to-many from `equipment`); the reference to the technician in `employee` is optional because external companies are not employees.

**9. User Accounts (System Access)**

**Q23:** Who will log into the system?\
**A:** Members into the member portal and staff into the staff application. Every person uses one login.

**Q24:** Do all users have the same permissions?\
**A:** No. A user can even have several roles - our receptionist is also a member, a manager is also a trainer.

*Design implication:* `user_account` with a unique username and a bcrypt password hash, in a one-to-one relationship with `person`. Many-to-many relationship between `user_account` and `app_role` through the intersection table `user_account_role`.

**10. Reporting and Non-Functional Requirements**

**Q25:** Which reports do you need?\
**A:** Attendance of classes per branch, revenue per month, who is in the gym right now and memberships that expire soon.

**Q26:** Are there any legal or security requirements?\
**A:** GDPR - marketing e-mails only with consent and the right to be forgotten. Changes of payments and salaries must be audited.

**Q27:** How many users work with the system at the same time?\
**A:** Around 150 connections in the busiest hours - receptions of all branches plus the member portal.

**Q28:** Anything specific about the data?\
**A:** Most names are Czech, and a customer typing "Seda" must also find "Šeda".

*Design implication:* Views and a materialized view for reports, indexes on time and foreign-key columns, roles with least privilege, row-level security, encryption, audit trigger and pgAudit, a UTF-8 database with accent-insensitive search (`unaccent`), and `marketing_consent` plus cascading deletes of personal data.

**Summary of Identified Relationships**

* **One-to-One:**
    * `person` - `member`
    * `person` - `employee`
    * `person` - `user_account`
    * `branch` - `address`
* **One-to-Many:**
    * `address` → `person` (optional)
    * `branch` → `room`, `branch` → `member` (home branch), `branch` → `employee`, `branch` → `check_in`
    * `member` → `membership`, `membership_plan` → `membership`, `membership` → `payment`, `payment_method` → `payment`
    * `class_type` → `class_session`, `room` → `class_session`, `employee` (trainer) → `class_session`
    * `member` → `check_in`
    * `job_position` → `employee`
    * `equipment_type` → `equipment`, `room` → `equipment`, `equipment` → `maintenance_record`, `employee` → `maintenance_record` (optional)
* **Many-to-Many:**
    * `member` ↔ `class_session` (intersection table `booking`)
    * `employee` ↔ `specialization` (intersection table `employee_specialization`)
    * `user_account` ↔ `app_role` (intersection table `user_account_role`)

## 1.3 Functional and non-functional requirements

**Functional requirements**

| ID | Requirement |
|---|---|
| FR1 | A visitor can register an account; a member signs in with a username/e-mail and password. |
| FR2 | A receptionist can register a member, sell a membership and record a payment (cash or card). |
| FR3 | A member can book a group class only if the session is not cancelled, lies in the future, still has free places and the member has an active plan that includes group classes; a member can cancel a booking. |
| FR4 | The reception records check-in and check-out of a member and immediately sees whether the member's membership is valid. |
| FR5 | A trainer sees the participant list of his/her sessions and records attendance. |
| FR6 | A branch manager sees attendance statistics, revenue per month and expiring memberships. |
| FR7 | The technician records maintenance of equipment and sees machines that are out of order. |
| FR8 | An administrator manages user accounts and their roles and reviews the audit log. |

**Non-functional requirements**

| ID | Requirement |
|---|---|
| NFR1 | **Security** - passwords are stored only as bcrypt hashes; bank accounts are encrypted (AES-256, pgcrypto); salaries are not readable by the application role; every change of payments, memberships, salaries and accounts is audited. |
| NFR2 | **Performance** - booking and check-in operations respond in under 200 ms with 150 concurrent connections; reports are pre-computed (materialized view). |
| NFR3 | **Availability** - the service is available 05:00-23:30 every day (99.5 % per month); maintenance windows only at night. |
| NFR4 | **Data integrity** - the database itself enforces keys, cardinalities, CHECK constraints and the booking capacity, independently of the application code. |
| NFR5 | **Privacy (GDPR)** - members can be deleted including their account; marketing e-mails only with explicit consent. |
| NFR6 | **Localisation** - full UTF-8 support of Czech diacritics; search works with and without accents. |
| NFR7 | **Portability** - the schema runs on PostgreSQL 16/17 and on MySQL 8 / MariaDB (alternative scripts). |

## 1.4 Use-case diagram

![Use-case diagram of the FitHub system](../diagrams/use_case_diagram.png)

The actors are the *Visitor* (not signed in), the *Member*, the staff roles *Receptionist*, *Trainer*, *Branch Manager*, *Maintenance Technician* and *Administrator*, and the external *Payment gateway*. "Book group class" and "Check member in / out" always include the check of membership validity; buying a membership always includes processing a payment; cancelling a booking extends the booking use case.

## 1.5 System context diagram

![System context diagram](../diagrams/system_context_diagram.png)

The system context diagram shows FitHub as a single process and all external entities that exchange data with it - the five user groups and two external systems (the payment gateway and the e-mail/SMS notification service). Green arrows are data entering the system, orange arrows are data the system provides.

## 1.6 Entity relationship diagram

![ERD in Crow's Foot notation (23 tables)](../diagrams/erd.png)

The ERD uses Crow's Foot notation: `||` means exactly one (mandatory), `o|` zero or one (optional), `o<` zero or many. Mandatory columns are bold (NOT NULL).

**Relationship types required by the assignment**

| Type | Examples in the model |
|---|---|
| One-to-one (1:1) | `person` - `user_account`, `person` - `member`, `person` - `employee` (FK with UNIQUE, optional on the person side); `branch` - `address` (mandatory for a branch). |
| One-to-many (1:N) | `branch` - `room`, `member` - `membership`, `membership` - `payment`, `room` - `class_session`, `equipment` - `maintenance_record`, ... |
| Many-to-many (M:N) | `user_account` - `app_role` via `user_account_role`; `employee` - `specialization` via `employee_specialization`; `member` - `class_session` via `booking`. |

**Mandatory / optional relationships.** A relationship is mandatory on the child side when its foreign key is `NOT NULL` (e.g. every room belongs to a branch, every payment belongs to a membership) and optional when the FK is nullable (`person.address_id`, `maintenance_record.employee_id` - external service). On the parent side all relationships are optional (a new branch may still have no rooms, a new member no membership yet), except that each branch must have its address.

**Requirement checklist**

| Requirement | Fulfilment |
|---|---|
| at least 15 tables | 23 tables (3 intersection tables) |
| 1:1, 1:N, M:N | see table above |
| 3rd normal form | see 1.8 |
| sign-in entities | `user_account`, `app_role`, `user_account_role` |
| ≥ 5 rows per table, ≥ 2 tables with > 50 rows | every table ≥ 5 rows; `check_in` 512, `booking` 354, `payment` 130, `membership` 129, `class_session` 82, `person` 55 |
| ≥ 3 tables with > 5 columns | `person`, `employee`, `member`, `membership_plan`, `membership`, `payment`, `class_session`, `equipment`, `maintenance_record`, ... |
| date, timestamp, decimal, boolean, varchar | `date_of_birth`, `created_at`, `salary`, `is_active`, `email` (and also time, smallint, char) |
| naming convention | lower-case English names, words separated with `_`, singular table names, `<table>_id` primary keys |

## 1.7 Description of tables

General choice of data types:

* **BIGINT GENERATED BY DEFAULT AS IDENTITY** for all surrogate keys - SQL-standard identity columns, no risk of overflow, explicit values can still be inserted by the data script.
* **VARCHAR(n)** for texts - the limit documents the expected size and protects against garbage input; all texts are UTF-8.
* **DECIMAL(p,2)** (PostgreSQL `NUMERIC`) for money - exact decimal arithmetic; `REAL`/`DOUBLE` would produce rounding errors.
* **DATE** for calendar days (birth, hire, validity), **TIMESTAMP** for moments (payments, visits, sessions), **TIME** for opening hours.
* **BOOLEAN** for yes/no flags, **SMALLINT** for small counts (capacity, minutes), **CHAR(3)** for fixed-length ISO currency codes.
* Small enumerations (status, difficulty level) are `VARCHAR` + `CHECK` constraint; they are stable and do not carry further attributes, so a lookup table is not necessary.

### 1.7.1 `address`

Postal addresses of branches and (optionally) of persons. Stored separately so that the same structure is reused and a person without an address does not create NULL columns in person.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `address_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity - stable, compact, auto-generated key. |
| `street` | varchar(100) NOT NULL |  | Street name. | VARCHAR(100) - variable-length text, Czech street names are rarely longer. |
| `house_number` | varchar(10) NOT NULL |  | House/orientation number, e.g. "1520/45". | VARCHAR(10) - contains a slash, therefore text, not a number. |
| `city` | varchar(60) NOT NULL |  | City or city district (e.g. "Praha 2"). | VARCHAR(60) - text of variable length. |
| `postal_code` | varchar(10) NOT NULL |  | Czech postal code "602 00". | VARCHAR(10) - leading zeros and spaces must be preserved; never used in arithmetic. |
| `country` | varchar(60) NOT NULL |  | Country, default Czech Republic. | VARCHAR(60) with DEFAULT - usually the same value. |

### 1.7.2 `person`

Every natural person known to the system - members, employees and registered prospects. Common personal data are stored once; roles (member, employee) are separate 1:1 tables.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `person_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `first_name` | varchar(50) NOT NULL |  | Given name, may contain diacritics. | VARCHAR(50) - UTF-8 text. |
| `last_name` | varchar(50) NOT NULL |  | Surname, may contain diacritics (Šeda, Řezníčková). | VARCHAR(50) - UTF-8 text. |
| `email` | varchar(254) NOT NULL | UQ | Unique e-mail address, used for sign-in and notifications. | VARCHAR(254) - maximum length of an e-mail address (RFC 5321); UNIQUE. |
| `phone` | varchar(20) |  | Phone number in international format; optional. | VARCHAR(20) - contains "+" and spaces, leading zeros matter. |
| `date_of_birth` | date NOT NULL |  | Date of birth - age-dependent plans (Student). | DATE - a calendar day without time. |
| `address_id` | bigint | FK | Optional reference to the home address. | BIGINT FK, NULL allowed (0..1). |
| `created_at` | timestamp NOT NULL |  | When the person was registered. | TIMESTAMP - exact moment of an event. |

### 1.7.3 `user_account`

Sign-in entity. Stores credentials of a person who uses the portal or the staff application. One person has at most one account (1:1).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `user_account_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `person_id` | bigint NOT NULL | FK, UQ | Owner of the account. | BIGINT FK, NOT NULL + UNIQUE = one-to-one relationship. |
| `username` | varchar(40) NOT NULL | UQ | Unique login name. | VARCHAR(40), UNIQUE. |
| `password_hash` | varchar(100) NOT NULL |  | bcrypt hash of the password (never the password itself). | VARCHAR(100) - bcrypt output is a 60-character string; reserve for other algorithms. |
| `is_active` | boolean NOT NULL |  | Blocked accounts cannot sign in. | BOOLEAN - yes/no flag. |
| `last_login_at` | timestamp |  | Moment of the last successful sign-in; NULL = never. | TIMESTAMP, nullable. |
| `created_at` | timestamp NOT NULL |  | When the account was created. | TIMESTAMP. |

### 1.7.4 `app_role`

Application roles used for authorisation (admin, manager, trainer, receptionist, member, technician).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `role_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `role_name` | varchar(30) NOT NULL | UQ | Unique technical name of the role. | VARCHAR(30), UNIQUE. |
| `description` | varchar(255) |  | Human-readable description. | VARCHAR(255), optional. |

### 1.7.5 `user_account_role`

Intersection table of the many-to-many relationship user_account - app_role (one account can have several roles, one role belongs to many accounts).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `user_account_id` | bigint NOT NULL | PK, FK | Account part of the composite key. | BIGINT FK, part of PK. |
| `role_id` | bigint NOT NULL | PK, FK | Role part of the composite key. | BIGINT FK, part of PK. |
| `assigned_at` | timestamp NOT NULL |  | When the role was granted. | TIMESTAMP - audit of permissions. |

### 1.7.6 `branch`

Fitness centres (branches) of the FitHub chain.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `branch_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `name` | varchar(80) NOT NULL | UQ | Unique branch name. | VARCHAR(80), UNIQUE. |
| `address_id` | bigint NOT NULL | FK, UQ | Address of the branch. | BIGINT FK, NOT NULL + UNIQUE = one-to-one relationship with address. |
| `phone` | varchar(20) NOT NULL |  | Reception phone number. | VARCHAR(20). |
| `email` | varchar(254) NOT NULL |  | Branch e-mail. | VARCHAR(254). |
| `opening_time` | time NOT NULL |  | Daily opening time. | TIME - time of day without a date. |
| `closing_time` | time NOT NULL |  | Daily closing time. | TIME. |
| `opened_on` | date NOT NULL |  | Date the branch was opened. | DATE. |

### 1.7.7 `room`

Rooms of a branch (gym floor, studios, spinning room). Classes and equipment are placed in rooms.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `room_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `branch_id` | bigint NOT NULL | FK | Branch the room belongs to (mandatory). | BIGINT FK NOT NULL. |
| `name` | varchar(60) NOT NULL |  | Room name, unique within the branch. | VARCHAR(60); UNIQUE(branch_id, name). |
| `capacity` | smallint NOT NULL |  | Maximum number of people allowed by safety rules. | SMALLINT - small whole number. |
| `floor_number` | smallint NOT NULL |  | Floor where the room is located. | SMALLINT. |

### 1.7.8 `job_position`

Catalogue of job positions.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `position_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `title` | varchar(60) NOT NULL | UQ | Unique position title. | VARCHAR(60), UNIQUE. |
| `description` | varchar(255) |  | Responsibilities of the position. | VARCHAR(255). |

### 1.7.9 `employee`

Employment of a person at FitHub (1:1 with person). Contains sensitive HR data.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `employee_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `person_id` | bigint NOT NULL | FK, UQ | The employed person. | BIGINT FK, NOT NULL + UNIQUE (1:1). |
| `branch_id` | bigint NOT NULL | FK | Branch where the employee works. | BIGINT FK NOT NULL. |
| `position_id` | bigint NOT NULL | FK | Job position. | BIGINT FK NOT NULL. |
| `hire_date` | date NOT NULL |  | First day of employment. | DATE. |
| `termination_date` | date |  | Last day of employment; NULL = still employed. | DATE, nullable. |
| `salary` | decimal(10,2) NOT NULL |  | Monthly gross salary in CZK. | DECIMAL(10,2) - exact decimal arithmetic for money (no floating-point rounding errors). |
| `bank_account_number` | varchar(34) |  | IBAN for salary payments (encrypted in Part 2). | VARCHAR(34) - maximum IBAN length; contains letters. |
| `is_active` | boolean NOT NULL |  | Whether the employee currently works. | BOOLEAN. |

### 1.7.10 `specialization`

Catalogue of trainer specialisations / certifications (Yoga, CrossFit, ...).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `specialization_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `name` | varchar(60) NOT NULL | UQ | Unique name. | VARCHAR(60), UNIQUE. |
| `description` | varchar(255) |  | Description of the specialisation. | VARCHAR(255). |

### 1.7.11 `employee_specialization`

Intersection table of the many-to-many relationship employee - specialization with relationship attributes (certificate).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `employee_id` | bigint NOT NULL | PK, FK | Certified employee. | BIGINT FK, part of PK. |
| `specialization_id` | bigint NOT NULL | PK, FK | Obtained specialisation. | BIGINT FK, part of PK. |
| `certified_on` | date NOT NULL |  | Date of certification. | DATE. |
| `certificate_number` | varchar(40) |  | Number of the certificate, if any. | VARCHAR(40), nullable. |

### 1.7.12 `member`

Club membership of a person (1:1 with person): home branch, member card number, emergency contact.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `member_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `person_id` | bigint NOT NULL | FK, UQ | The person who is a member. | BIGINT FK, NOT NULL + UNIQUE (1:1). |
| `home_branch_id` | bigint NOT NULL | FK | Branch where the member registered. | BIGINT FK NOT NULL. |
| `member_number` | varchar(20) NOT NULL | UQ | Number printed on the member card, e.g. FH100003. | VARCHAR(20), UNIQUE - alphanumeric code. |
| `joined_on` | date NOT NULL |  | Date of joining the club. | DATE. |
| `emergency_contact_name` | varchar(100) |  | Person to contact in case of injury. | VARCHAR(100), optional. |
| `emergency_contact_phone` | varchar(20) |  | Phone of the emergency contact. | VARCHAR(20), optional. |
| `marketing_consent` | boolean NOT NULL |  | GDPR consent with marketing e-mails. | BOOLEAN, default FALSE (opt-in). |

### 1.7.13 `membership_plan`

Products that can be bought (monthly, quarterly, annual, student, off-peak ...).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `plan_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `name` | varchar(60) NOT NULL | UQ | Unique product name. | VARCHAR(60), UNIQUE. |
| `duration_days` | smallint NOT NULL |  | Validity of one purchase in days. | SMALLINT. |
| `price` | decimal(8,2) NOT NULL |  | Current list price in CZK. | DECIMAL(8,2) - money. |
| `includes_group_classes` | boolean NOT NULL |  | Whether group classes can be booked. | BOOLEAN. |
| `max_visits_per_week` | smallint |  | Visit limit; NULL = unlimited. | SMALLINT, nullable. |
| `is_available` | boolean NOT NULL |  | Whether the plan is still sold. | BOOLEAN - discontinued plans stay for history. |
| `description` | varchar(255) |  | Marketing description. | VARCHAR(255). |

### 1.7.14 `membership`

One purchased period of a plan by a member (member 1:N membership, plan 1:N membership).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `membership_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `member_id` | bigint NOT NULL | FK | Owner of the membership. | BIGINT FK NOT NULL. |
| `plan_id` | bigint NOT NULL | FK | Bought plan. | BIGINT FK NOT NULL. |
| `start_date` | date NOT NULL |  | First valid day. | DATE. |
| `end_date` | date NOT NULL |  | Last valid day (can be extended when frozen, so it is stored, not computed). | DATE. |
| `status` | varchar(20) NOT NULL |  | active / expired / frozen / cancelled. | VARCHAR(20) with CHECK - small fixed set of values. |
| `auto_renew` | boolean NOT NULL |  | Renew automatically with the stored card. | BOOLEAN. |
| `created_at` | timestamp NOT NULL |  | When the membership was sold. | TIMESTAMP. |

### 1.7.15 `payment_method`

Catalogue of payment methods.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `payment_method_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `name` | varchar(40) NOT NULL | UQ | Unique name (Cash, Online Card Payment, ...). | VARCHAR(40), UNIQUE. |
| `is_online` | boolean NOT NULL |  | Paid online through the payment gateway. | BOOLEAN. |

### 1.7.16 `payment`

Payments for memberships. An annual plan can be paid in two instalments, therefore membership 1:N payment.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `payment_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `membership_id` | bigint NOT NULL | FK | Paid membership. | BIGINT FK NOT NULL. |
| `payment_method_id` | bigint NOT NULL | FK | How it was paid. | BIGINT FK NOT NULL. |
| `amount` | decimal(8,2) NOT NULL |  | Amount actually paid (after discount). | DECIMAL(8,2) - exact money; historical value independent of today's plan price. |
| `currency` | char(3) NOT NULL |  | ISO 4217 code. | CHAR(3) - always exactly three letters. |
| `paid_at` | timestamp NOT NULL |  | Moment of payment. | TIMESTAMP. |
| `transaction_reference` | varchar(50) |  | ID from the payment gateway / voucher; NULL for cash. | VARCHAR(50), nullable. |

### 1.7.17 `class_type`

Catalogue of group-class types.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `class_type_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `name` | varchar(60) NOT NULL | UQ | Unique class name. | VARCHAR(60), UNIQUE. |
| `description` | varchar(255) |  | What the class is about. | VARCHAR(255). |
| `difficulty_level` | varchar(12) NOT NULL |  | beginner / intermediate / advanced. | VARCHAR(12) with CHECK. |
| `default_duration_minutes` | smallint NOT NULL |  | Typical length; a concrete session can differ. | SMALLINT. |

### 1.7.18 `class_session`

A concrete scheduled occurrence of a class in a room, led by a trainer.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `session_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `class_type_id` | bigint NOT NULL | FK | Type of the class. | BIGINT FK NOT NULL. |
| `room_id` | bigint NOT NULL | FK | Where it takes place (determines the branch). | BIGINT FK NOT NULL. |
| `trainer_id` | bigint NOT NULL | FK | Employee who leads the session. | BIGINT FK to employee, NOT NULL. |
| `starts_at` | timestamp NOT NULL |  | Start of the session. | TIMESTAMP. |
| `ends_at` | timestamp NOT NULL |  | End of the session. | TIMESTAMP. |
| `max_participants` | smallint NOT NULL |  | Booking limit (may be lower than room capacity). | SMALLINT. |
| `is_cancelled` | boolean NOT NULL |  | Session was cancelled. | BOOLEAN. |

### 1.7.19 `booking`

Intersection table of the many-to-many relationship member - class_session with attributes (time and status of the booking).

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `booking_id` | bigint NOT NULL | PK | Surrogate primary key (referenced easily by the application). | BIGINT identity; UNIQUE(member_id, session_id) prevents duplicates. |
| `member_id` | bigint NOT NULL | FK | Member who booked. | BIGINT FK NOT NULL. |
| `session_id` | bigint NOT NULL | FK | Booked session. | BIGINT FK NOT NULL. |
| `booked_at` | timestamp NOT NULL |  | When the booking was made. | TIMESTAMP. |
| `status` | varchar(12) NOT NULL |  | booked / attended / no_show / cancelled. | VARCHAR(12) with CHECK. |

### 1.7.20 `check_in`

Visits of members - entrance and exit through the reception / turnstile.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `check_in_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `member_id` | bigint NOT NULL | FK | Visiting member. | BIGINT FK NOT NULL. |
| `branch_id` | bigint NOT NULL | FK | Visited branch (members may visit any branch). | BIGINT FK NOT NULL. |
| `checked_in_at` | timestamp NOT NULL |  | Entrance time. | TIMESTAMP. |
| `checked_out_at` | timestamp |  | Exit time; NULL = still in the gym. | TIMESTAMP, nullable. |

### 1.7.21 `equipment_type`

Catalogue of machine types with the required service interval.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `equipment_type_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `name` | varchar(60) NOT NULL | UQ | Unique type name (Treadmill, Leg Press ...). | VARCHAR(60), UNIQUE. |
| `category` | varchar(30) NOT NULL |  | Cardio / Strength / Free Weights / Accessories. | VARCHAR(30). |
| `maintenance_interval_days` | smallint NOT NULL |  | How often the type must be serviced. | SMALLINT. |

### 1.7.22 `equipment`

Individual machines placed in rooms.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `equipment_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `equipment_type_id` | bigint NOT NULL | FK | Type of the machine. | BIGINT FK NOT NULL. |
| `room_id` | bigint NOT NULL | FK | Room where the machine is located. | BIGINT FK NOT NULL. |
| `serial_number` | varchar(40) NOT NULL |  | Manufacturer serial number. | VARCHAR(40) - alphanumeric (UNIQUE added in Part 2). |
| `purchase_date` | date NOT NULL |  | Date of purchase (warranty). | DATE. |
| `purchase_price` | decimal(10,2) NOT NULL |  | Price in CZK (asset register). | DECIMAL(10,2). |
| `is_operational` | boolean NOT NULL |  | Out-of-order machines are FALSE. | BOOLEAN. |

### 1.7.23 `maintenance_record`

History of service and repairs of equipment.

| Column | Type | Key | Description | Why this data type |
|---|---|---|---|---|
| `maintenance_id` | bigint NOT NULL | PK | Surrogate primary key. | BIGINT identity. |
| `equipment_id` | bigint NOT NULL | FK | Serviced machine. | BIGINT FK NOT NULL. |
| `employee_id` | bigint | FK | Technician who did the work; NULL = external company. | BIGINT FK, nullable (0..1). |
| `performed_at` | timestamp NOT NULL |  | When the work was done. | TIMESTAMP. |
| `description` | varchar(255) NOT NULL |  | What was done. | VARCHAR(255). |
| `cost` | decimal(8,2) NOT NULL |  | Cost of parts / external service in CZK. | DECIMAL(8,2). |
| `is_external` | boolean NOT NULL |  | Done by an external service company. | BOOLEAN. |


## 1.8 Third normal form (3NF)

* **1NF** - every column holds one atomic value (no lists such as "roles = admin,trainer" - roles are rows in `user_account_role`; the address is split into street, number, postal code, city); every table has a primary key; there are no repeating groups.
* **2NF** - all tables with a single-column surrogate key are trivially in 2NF. The intersection tables with composite keys contain only attributes that depend on the *whole* key: `user_account_role.assigned_at` depends on (account, role), `employee_specialization.certified_on` and `certificate_number` depend on (employee, specialization).
* **3NF** - no non-key attribute depends on another non-key attribute:
    * personal data (name, e-mail, birth date) are stored only in `person`, not repeated in `member`, `employee` or `user_account`;
    * the branch of a class session is not stored in `class_session` - it is derived through `room.branch_id`;
    * the plan name and price are not copied into `membership`; `payment.amount` is not a transitive dependency on the plan price, because it is the historical amount actually paid (discounts, price changes);
    * `membership.end_date` is not derived from `start_date + duration_days`, because it changes when the membership is frozen or extended;
    * position titles, payment methods, class types, equipment types and specialisations are separate catalogue tables, so their names exist exactly once.
* Every determinant in the schema is a candidate key (the unique columns such as `email`, `username`, `member_number`, `branch.name` are candidate keys), therefore the schema also satisfies **BCNF**.

## 1.9 DDL script for PostgreSQL

File `ddl_postgresql.sql` (data in `dml_postgresql.sql`). Execution:

```bash
docker compose up -d --build   # PostgreSQL 17 + pgAudit + pgAdmin 4 (http://localhost:5050)
docker exec -it bds-postgres psql -U postgres -c "CREATE DATABASE fitness_centre WITH ENCODING 'UTF8' TEMPLATE template0;"
docker exec -it bds-postgres psql -U postgres -d fitness_centre -f /project/ddl_postgresql.sql
docker exec -it bds-postgres psql -U postgres -d fitness_centre -f /project/dml_postgresql.sql
```

```sql
-- =====================================================================
--  BDS Project Assignment 1 - Part 1: Database Design
--  Application : FitHub - fitness centre chain management system
--  DBMS        : PostgreSQL 16/17
--  File        : ddl_postgresql.sql  (Data Definition Language)
--
--  Step 0 - create the database once (connected to database "postgres"):
--      CREATE DATABASE fitness_centre WITH ENCODING = 'UTF8' TEMPLATE = template0;
--
--  Step 1 - run this script connected to database "fitness_centre":
--      psql -U postgres -d fitness_centre -f ddl_postgresql.sql
--      (or open the Query Tool on fitness_centre in pgAdmin and press F5)
--
--  All tables are created in the default "public" schema. Part 2
--  (requirement 24) later moves every object into a dedicated "bds" schema.
--  The script is re-runnable: existing tables are dropped first.
-- =====================================================================

SET client_encoding = 'UTF8';

DROP TABLE IF EXISTS
    maintenance_record, equipment, equipment_type, check_in, booking,
    class_session, class_type, payment, payment_method, membership,
    membership_plan, member, employee_specialization, specialization,
    employee, job_position, room, branch, user_account_role, app_role,
    user_account, person, address
CASCADE;

-- ---------------------------------------------------------------------
--  1. Locations, people and sign-in
-- ---------------------------------------------------------------------

CREATE TABLE address (
    address_id      BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    street          VARCHAR(100) NOT NULL,
    house_number    VARCHAR(10)  NOT NULL,
    city            VARCHAR(60)  NOT NULL,
    postal_code     VARCHAR(10)  NOT NULL,
    country         VARCHAR(60)  NOT NULL DEFAULT 'Czech Republic'
);

CREATE TABLE person (
    person_id       BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    first_name      VARCHAR(50)  NOT NULL,
    last_name       VARCHAR(50)  NOT NULL,
    email           VARCHAR(254) NOT NULL UNIQUE,
    phone           VARCHAR(20),
    date_of_birth   DATE         NOT NULL,
    address_id      BIGINT       REFERENCES address (address_id),   -- optional (0..1)
    created_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Sign-in entity: one person has at most one account (1:1, optional on person side)
CREATE TABLE user_account (
    user_account_id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    person_id       BIGINT       NOT NULL UNIQUE REFERENCES person (person_id),
    username        VARCHAR(40)  NOT NULL UNIQUE,
    password_hash   VARCHAR(100) NOT NULL,                 -- bcrypt hash, never plain text
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    last_login_at   TIMESTAMP,
    created_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE app_role (
    role_id         BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    role_name       VARCHAR(30)  NOT NULL UNIQUE,
    description     VARCHAR(255)
);

-- M:N  user_account <-> app_role
CREATE TABLE user_account_role (
    user_account_id BIGINT       NOT NULL REFERENCES user_account (user_account_id),
    role_id         BIGINT       NOT NULL REFERENCES app_role (role_id),
    assigned_at     TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_account_id, role_id)
);

-- ---------------------------------------------------------------------
--  2. Branches, rooms and staff
-- ---------------------------------------------------------------------

-- Each branch has exactly one address and an address belongs to at most one branch (1:1)
CREATE TABLE branch (
    branch_id       BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    name            VARCHAR(80)  NOT NULL UNIQUE,
    address_id      BIGINT       NOT NULL UNIQUE REFERENCES address (address_id),
    phone           VARCHAR(20)  NOT NULL,
    email           VARCHAR(254) NOT NULL,
    opening_time    TIME         NOT NULL,
    closing_time    TIME         NOT NULL,
    opened_on       DATE         NOT NULL
);

CREATE TABLE room (
    room_id         BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    branch_id       BIGINT       NOT NULL REFERENCES branch (branch_id),
    name            VARCHAR(60)  NOT NULL,
    capacity        SMALLINT     NOT NULL,
    floor_number    SMALLINT     NOT NULL DEFAULT 0,
    UNIQUE (branch_id, name)
);

CREATE TABLE job_position (
    position_id     BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    title           VARCHAR(60)  NOT NULL UNIQUE,
    description     VARCHAR(255)
);

-- Employee is a role of a person (1:1 with person)
CREATE TABLE employee (
    employee_id         BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    person_id           BIGINT        NOT NULL UNIQUE REFERENCES person (person_id),
    branch_id           BIGINT        NOT NULL REFERENCES branch (branch_id),
    position_id         BIGINT        NOT NULL REFERENCES job_position (position_id),
    hire_date           DATE          NOT NULL,
    termination_date    DATE,
    salary              NUMERIC(10,2) NOT NULL,             -- monthly gross salary in CZK
    bank_account_number VARCHAR(34),                        -- IBAN, encrypted in Part 2
    is_active           BOOLEAN       NOT NULL DEFAULT TRUE
);

CREATE TABLE specialization (
    specialization_id   BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    name                VARCHAR(60)  NOT NULL UNIQUE,
    description         VARCHAR(255)
);

-- M:N  employee <-> specialization (trainer certifications)
CREATE TABLE employee_specialization (
    employee_id         BIGINT       NOT NULL REFERENCES employee (employee_id),
    specialization_id   BIGINT       NOT NULL REFERENCES specialization (specialization_id),
    certified_on        DATE         NOT NULL,
    certificate_number  VARCHAR(40),
    PRIMARY KEY (employee_id, specialization_id)
);

-- ---------------------------------------------------------------------
--  3. Members, plans, memberships and payments
-- ---------------------------------------------------------------------

-- Member is a role of a person (1:1 with person)
CREATE TABLE member (
    member_id               BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    person_id               BIGINT       NOT NULL UNIQUE REFERENCES person (person_id),
    home_branch_id          BIGINT       NOT NULL REFERENCES branch (branch_id),
    member_number           VARCHAR(20)  NOT NULL UNIQUE,
    joined_on               DATE         NOT NULL,
    emergency_contact_name  VARCHAR(100),
    emergency_contact_phone VARCHAR(20),
    marketing_consent       BOOLEAN      NOT NULL DEFAULT FALSE
);

CREATE TABLE membership_plan (
    plan_id                 BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    name                    VARCHAR(60)  NOT NULL UNIQUE,
    duration_days           SMALLINT     NOT NULL,
    price                   NUMERIC(8,2) NOT NULL,          -- current list price in CZK
    includes_group_classes  BOOLEAN      NOT NULL DEFAULT TRUE,
    max_visits_per_week     SMALLINT,                       -- NULL = unlimited
    is_available            BOOLEAN      NOT NULL DEFAULT TRUE,
    description             VARCHAR(255)
);

CREATE TABLE membership (
    membership_id   BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    member_id       BIGINT       NOT NULL REFERENCES member (member_id),
    plan_id         BIGINT       NOT NULL REFERENCES membership_plan (plan_id),
    start_date      DATE         NOT NULL,
    end_date        DATE         NOT NULL,
    status          VARCHAR(20)  NOT NULL DEFAULT 'active'
                    CHECK (status IN ('active', 'expired', 'frozen', 'cancelled')),
    auto_renew      BOOLEAN      NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE payment_method (
    payment_method_id BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    name              VARCHAR(40)  NOT NULL UNIQUE,
    is_online         BOOLEAN      NOT NULL
);

CREATE TABLE payment (
    payment_id            BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    membership_id         BIGINT       NOT NULL REFERENCES membership (membership_id),
    payment_method_id     BIGINT       NOT NULL REFERENCES payment_method (payment_method_id),
    amount                NUMERIC(8,2) NOT NULL,            -- amount actually paid (may include discount)
    currency              CHAR(3)      NOT NULL DEFAULT 'CZK',
    paid_at               TIMESTAMP    NOT NULL,
    transaction_reference VARCHAR(50)                       -- NULL for cash payments
);

-- ---------------------------------------------------------------------
--  4. Group classes, bookings and visits
-- ---------------------------------------------------------------------

CREATE TABLE class_type (
    class_type_id            BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    name                     VARCHAR(60)  NOT NULL UNIQUE,
    description              VARCHAR(255),
    difficulty_level         VARCHAR(12)  NOT NULL
                             CHECK (difficulty_level IN ('beginner', 'intermediate', 'advanced')),
    default_duration_minutes SMALLINT     NOT NULL
);

CREATE TABLE class_session (
    session_id       BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    class_type_id    BIGINT       NOT NULL REFERENCES class_type (class_type_id),
    room_id          BIGINT       NOT NULL REFERENCES room (room_id),
    trainer_id       BIGINT       NOT NULL REFERENCES employee (employee_id),
    starts_at        TIMESTAMP    NOT NULL,
    ends_at          TIMESTAMP    NOT NULL,
    max_participants SMALLINT     NOT NULL,
    is_cancelled     BOOLEAN      NOT NULL DEFAULT FALSE
);

-- M:N  member <-> class_session (with attributes)
CREATE TABLE booking (
    booking_id      BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    member_id       BIGINT       NOT NULL REFERENCES member (member_id),
    session_id      BIGINT       NOT NULL REFERENCES class_session (session_id),
    booked_at       TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status          VARCHAR(12)  NOT NULL DEFAULT 'booked'
                    CHECK (status IN ('booked', 'attended', 'no_show', 'cancelled')),
    UNIQUE (member_id, session_id)
);

CREATE TABLE check_in (
    check_in_id     BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    member_id       BIGINT       NOT NULL REFERENCES member (member_id),
    branch_id       BIGINT       NOT NULL REFERENCES branch (branch_id),
    checked_in_at   TIMESTAMP    NOT NULL,
    checked_out_at  TIMESTAMP                               -- NULL = still inside
);

-- ---------------------------------------------------------------------
--  5. Equipment and maintenance
-- ---------------------------------------------------------------------

CREATE TABLE equipment_type (
    equipment_type_id          BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    name                       VARCHAR(60)  NOT NULL UNIQUE,
    category                   VARCHAR(30)  NOT NULL,
    maintenance_interval_days  SMALLINT     NOT NULL
);

CREATE TABLE equipment (
    equipment_id       BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    equipment_type_id  BIGINT        NOT NULL REFERENCES equipment_type (equipment_type_id),
    room_id            BIGINT        NOT NULL REFERENCES room (room_id),
    serial_number      VARCHAR(40)   NOT NULL,
    purchase_date      DATE          NOT NULL,
    purchase_price     NUMERIC(10,2) NOT NULL,
    is_operational     BOOLEAN       NOT NULL DEFAULT TRUE
);

CREATE TABLE maintenance_record (
    maintenance_id  BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
    equipment_id    BIGINT        NOT NULL REFERENCES equipment (equipment_id),
    employee_id     BIGINT        REFERENCES employee (employee_id),  -- NULL = external service company
    performed_at    TIMESTAMP     NOT NULL,
    description     VARCHAR(255)  NOT NULL,
    cost            NUMERIC(8,2)  NOT NULL DEFAULT 0,
    is_external     BOOLEAN       NOT NULL DEFAULT FALSE
);
```

**Sample data.** `dml_postgresql.sql` inserts 1 609 rows. Time-dependent values (memberships, payments, sessions, bookings, check-ins) are written as expressions relative to `CURRENT_DATE` / `LOCALTIMESTAMP` (e.g. `(CURRENT_DATE - 3) + TIME '18:00'`), so the time-based queries of Part 2 (last 36 hours, previous month) return rows whenever the script is executed. All demo accounts share the password `FitHub2026!`, stored as bcrypt hashes.

## 1.10 DDL script for the secondary DBMS (MySQL 8 / MariaDB)

Files `ddl_alternative.sql` and `dml_alternative.sql`. Main differences:

| PostgreSQL | MySQL / MariaDB | Reason |
|---|---|---|
| `BIGINT GENERATED BY DEFAULT AS IDENTITY` | `BIGINT AUTO_INCREMENT` | MySQL has no identity columns |
| `TIMESTAMP` | `DATETIME` | MySQL `TIMESTAMP` ends in 2038 and is converted to UTC |
| `NUMERIC(10,2)` | `DECIMAL(10,2)` | same meaning |
| `BOOLEAN` | `BOOLEAN` (= `TINYINT(1)`) | alias in MySQL |
| inline `REFERENCES` | `CONSTRAINT ... FOREIGN KEY` | MySQL ignores column-level REFERENCES |
| `member` | `` `member` `` | MEMBER is a keyword in MySQL 8 |
| `CURRENT_DATE - 3`, `+ TIME '18:00'` | `CURDATE() - INTERVAL 3 DAY`, `TIMESTAMP(d, '18:00:00')` | date arithmetic syntax |
| `ENCODING 'UTF8'` | `CHARACTER SET utf8mb4`, `ENGINE = InnoDB` | full Unicode, transactions + FKs |

```bash
mysql -u root -p < ddl_alternative.sql
mysql -u root -p fitness_centre < dml_alternative.sql
```

Both scripts were executed in a MySQL 8.4 container (`docker run mysql:8.4`) without errors; the list of the 23 created tables with their (estimated) row counts:

![](screenshots/cmdMysqlTest.png)

*Screenshot 1-5 - ddl_alternative.sql and dml_alternative.sql executed in MySQL 8.4.*

## 1.11 Evidence of database creation

![](screenshots/screen1.png)

![](screenshots/screen2.png)

*Screenshot 1-1 - pgAdmin - CREATE DATABASE and execution of ddl_postgresql.sql.*

![](screenshots/1-2.png)

*Screenshot 1-2 - pgAdmin - Object Explorer: *fitness_centre → Schemas → public → Tables* expanded (23 tables).*

![](screenshots/screen3.png)

![](screenshots/1-3.png)

*Screenshot 1-3 - pgAdmin - execution of dml_postgresql.sql and the number of rows per table.*

![](screenshots/1-4.png)

*Screenshot 1-4 - pgAdmin - ERD Tool (*right click on the database → ERD For Database*) as a cross-check of the diagram.*

```sql
SELECT relname AS table_name, n_live_tup AS rows
FROM pg_stat_user_tables
ORDER BY n_live_tup DESC;
```


# Section 2: SQL and Security Basics (Part 2)

All queries are in `part2_sql_queries.sql` (requirements 1-23), `part2_security.sql` (requirements 24 - 29a step 1) and `part2_security_after_restart.sql` (requirements 29a step 2 - 31, executed after a server restart that loads pgAudit); configuration files are in `config/`. The scripts are executed in this order after Part 1 and every statement can also be run individually in the pgAdmin Query Tool. Results depend on the current date, because the sample data are relative to it.

## Subpart A: SQL

### Requirement 1 - Selected columns of a table

Only three columns of `person` are projected; selecting just the needed columns lowers I/O and network traffic and does not expose other personal data.

```sql
SELECT first_name, last_name, email
FROM person
ORDER BY last_name, first_name;
```

![](screenshots/2-1.png)

*Screenshot 2-1 - result of the query.*

### Requirement 2 - Find a person by e-mail

This is the lookup made by the sign-in form: the person and the linked account are found by the unique e-mail. `LEFT JOIN` keeps persons who have no account yet. After requirement 17 the search is case-insensitive through the unique index on `lower(email)`.

```sql
SELECT p.person_id, p.first_name, p.last_name, p.email,
       ua.username, ua.is_active, ua.last_login_at
FROM person p
LEFT JOIN user_account ua ON ua.person_id = p.person_id
WHERE p.email = 'tomas.seda45@post.cz';
```

![](screenshots/2-2.png)

*Screenshot 2-2.*

### Requirement 3 - INSERT, UPDATE, DELETE, ALTER TABLE

* **INSERT** registers a new customer (person + member); the member number is generated from the highest existing number; `RETURNING` shows the generated keys.
* **UPDATE** raises the price of the Monthly Premium plan by 5 % (already sold memberships keep their paid amount).
* **DELETE ... USING** removes cancelled bookings of sessions older than three weeks - a join inside DELETE.
* **ALTER TABLE** adds the column `estimated_calories` to `class_type` and fills it; it is used by later aggregate queries.

```sql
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
```

![](screenshots/2-3a_1.png)

![](screenshots/2-3a_2.png)

![](screenshots/2-3b.png)

![](screenshots/2-3c.png)

![](screenshots/2-3d.png)

*Screenshot 2-3 - results of the four statements.*

### Requirement 4a - WHERE, AND, OR, BETWEEN

```sql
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
```

![](screenshots/2-4a_1.png)

![](screenshots/2-4a_2.png)

![](screenshots/2-4a_3.png)

![](screenshots/2-4a_4.png)

*Screenshot 2-4a.*

### Requirement 4b - LIKE and NOT LIKE

`%` matches any sequence of characters, `_` exactly one character. The second query lists customers only (everybody without a company e-mail).

```sql
-- persons using a Gmail address
SELECT first_name, last_name, email
FROM person
WHERE email LIKE '%@gmail.com';

-- customers only = everyone without a company e-mail
SELECT first_name, last_name, email
FROM person
WHERE email NOT LIKE '%@fithub.cz'
ORDER BY last_name;
```

![](screenshots/2-4b_1.png)

![](screenshots/2-4b_2.png)

*Screenshot 2-4b.*

### Requirement 4c - SUBSTRING, TRIM, CONCAT, COALESCE

`SUBSTRING` extracts the numeric part of the member number and the initials, `TRIM` + `LOWER` normalise user input before the sign-in comparison, `CONCAT` builds a printable address (and, unlike `||`, ignores NULLs), `COALESCE` replaces missing values with a default text.

```sql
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
```

![](screenshots/2-4c_1.png)

![](screenshots/2-4c_2.png)

![](screenshots/2-4c_3.png)

![](screenshots/2-4c_4.png)

*Screenshot 2-4c.*

### Requirement 4d - SUM, MIN, MAX, AVG

Aggregates are computed over meaningful values - payment amounts, plan prices, salaries and calorie estimates.

```sql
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
```

![](screenshots/2-4d_1.png)

![](screenshots/2-4d_2.png)

![](screenshots/2-4d_3.png)

![](screenshots/2-4d_4.png)

*Screenshot 2-4d.*

### Requirement 4e - GROUP BY, HAVING, WHERE

`WHERE` filters rows *before* grouping, `HAVING` filters groups *after* the aggregation - in the last query only payments from the last 90 days enter the groups, and only payment methods with a total above 10 000 CZK are returned.

```sql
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
```

![](screenshots/2-4e_1.png)

![](screenshots/2-4e_2.png)

![](screenshots/2-4e_3.png)

*Screenshot 2-4e.*

### Requirement 4f - UNION ALL, UNION, DISTINCT, COUNT, EXCEPT, INTERSECT

```sql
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
```

![](screenshots/2-4f_1.png)

![](screenshots/2-4f_2.png)

![](screenshots/2-4f_3.png)

![](screenshots/2-4f_4.png)

![](screenshots/2-4f_5.png)

![](screenshots/2-4f_6.png)

*Screenshot 2-4f.*

### Requirement 4g - LEFT, RIGHT, FULL OUTER and NATURAL JOIN

* **LEFT JOIN** shows also the specialisation "Physiotherapy and Rehabilitation" with zero certified trainers.
* **RIGHT JOIN** shows the vacant position "System Administrator" (employee columns are NULL).
* **FULL OUTER JOIN** returns members without an online account and accounts of people who are not members (employees, prospects).
* **NATURAL JOIN** joins `equipment` and `equipment_type` on all equally named columns - here only `equipment_type_id`. (Joining `room` and `branch` naturally would be wrong: both have a column `name`, so the join would compare room names with branch names and return no rows - this is why NATURAL JOIN is risky.)

```sql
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
```

![](screenshots/2-4g_1.png)

![](screenshots/2-4g_2.png)

![](screenshots/2-4g_3.png)

![](screenshots/2-4g_4.png)

*Screenshot 2-4g.*

### Requirement 5 - UNION vs UNION ALL

Both operators append the result of the second query to the first one; the queries must return the same number of columns with compatible types.

* **UNION** removes duplicate rows from the combined result (like `DISTINCT`). To do that the database has to sort or hash all rows, which costs time and memory.
* **UNION ALL** returns all rows including duplicates and is therefore faster.

Use `UNION ALL` whenever duplicates are impossible or wanted (e.g. a phone book of branches and employees, requirement 4f), and `UNION` only when duplicates must be removed (list of cities, requirement 4f). The demonstration counts the rows of both variants:

```sql
SELECT 'UNION ALL' AS operator, COUNT(*) AS rows_returned
FROM (SELECT branch_id FROM check_in UNION ALL SELECT home_branch_id FROM member) x
UNION ALL
SELECT 'UNION', COUNT(*)
FROM (SELECT branch_id FROM check_in UNION SELECT home_branch_id FROM member) y;
```

![](screenshots/2-5.png)

*Screenshot 2-5.*

### Requirement 6 - JOIN types

| Join | Returns |
|---|---|
| `JOIN` (`INNER JOIN`) | only pairs of rows that satisfy the join condition in both tables. |
| `LEFT [OUTER] JOIN` | all rows of the left table; columns of the right table are NULL when there is no match. |
| `RIGHT [OUTER] JOIN` | all rows of the right table; left columns NULL when there is no match (= LEFT JOIN with swapped tables). |
| `FULL [OUTER] JOIN` | all rows of both tables; matched rows are joined, unmatched rows are padded with NULLs on the other side. |
| `NATURAL JOIN` | an inner join on *all* columns that have the same name in both tables; the common columns appear only once. It is implicit and fragile - adding a column with an equal name (e.g. `name`, `created_at`) silently changes the join condition. |

Examples are in requirement 4g; requirements 7, 9 and 16 combine several join types.

### Requirement 7 - LEFT JOIN, GROUP BY, HAVING, ORDER BY, AVG and DISTINCT in one query

Branch statistics for the last 30 days. The date condition is placed in the `ON` clause of the `LEFT JOIN`, so a branch without visits would still be kept (with zero visitors); `COUNT(DISTINCT member_id)` counts unique visitors, `AVG` of the visit duration in minutes, `HAVING` keeps only branches with at least three unique visitors.

```sql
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
```

![](screenshots/2-7.png)

*Screenshot 2-7.*

### Requirement 8 - Aggregate function with GROUP BY and HAVING

Members whose total payments exceed 5 000 CZK (loyal customers for a marketing campaign).

```sql
SELECT ms.member_id, SUM(p.amount) AS total_paid_czk, COUNT(*) AS payments
FROM payment p
JOIN membership ms ON ms.membership_id = p.membership_id
GROUP BY ms.member_id
HAVING SUM(p.amount) > 5000
ORDER BY total_paid_czk DESC;
```

![](screenshots/2-8.png)

*Screenshot 2-8.*

### Requirement 9 - Join of three or more tables with GROUP BY, COUNT and HAVING

Four tables (`employee`, `person`, `class_session`, `booking`): the number of sessions led and participants who really attended per trainer, only trainers with more than 15 attended participants.

```sql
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
```

![](screenshots/2-9.png)

*Screenshot 2-9.*

### Requirement 10 - Data from the past 36 hours

No timestamp is hard-coded: `LOCALTIMESTAMP - INTERVAL '1 day 12 hours'` is evaluated at execution time. Variant 10a computes the same window programmatically with the date/time functions `now()` and `make_interval(days => 1, hours => 12)` and also shows the window boundaries. (MySQL equivalent: `WHERE checked_in_at >= NOW() - INTERVAL 36 HOUR`.)

```sql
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
```

![](screenshots/2-10.png)

![](screenshots/2-10a.png)

*Screenshot 2-10.*

### Requirement 11 - Data from the previous month

`date_trunc('month', CURRENT_DATE)` returns the first day of the current month; subtracting one month gives the first day of the previous month. The half-open interval `>= start AND < end` includes the whole last day of the month including its time part (a `BETWEEN ... AND last_day` condition would miss payments after midnight of the last day).

```sql
SELECT p.payment_id, p.amount, p.paid_at
FROM payment p
WHERE p.paid_at >= date_trunc('month', CURRENT_DATE) - INTERVAL '1 month'   -- 1st day of previous month
  AND p.paid_at <  date_trunc('month', CURRENT_DATE)                        -- 1st day of current month
ORDER BY p.paid_at;
```

![](screenshots/2-11.png)

*Screenshot 2-11.*

### Requirement 12 - Removing diacritics

The sample data contain Czech surnames (Šeda, Dvořáková, Růžička, Šťastná, Řezníčková) and the surname "Seda" written without diacritics. The `unaccent` extension removes accents, so the search for "Seda" finds both Tomáš **Šeda** and Lukas **Seda**. Because `unaccent()` is declared only STABLE it cannot be used in an index; the IMMUTABLE wrapper `f_unaccent()` with an explicit dictionary allows the expression index created in requirement 18.

```sql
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
```

![](screenshots/2-12_1.png)

![](screenshots/2-12_2.png)

![](screenshots/2-12_3.png)

*Screenshot 2-12.*

### Requirement 13 - Pagination

Page *n* with page size *s* is `LIMIT s OFFSET (n - 1) * s`. The `ORDER BY` must be deterministic (here the primary key is the last tie-breaker), otherwise rows could appear on two pages or on none. For very deep pages keyset pagination (`WHERE (last_name, person_id) > (:last_name, :last_id)`) is faster, because OFFSET still reads all skipped rows.

```sql
SELECT person_id, first_name, last_name, email
FROM person
ORDER BY last_name, first_name, person_id       -- stable, deterministic ordering
LIMIT 10 OFFSET 20;                             -- OFFSET = (page - 1) * page_size
```

![](screenshots/2-13.png)

*Screenshot 2-13.*

### Requirement 14 - Subquery in FROM

The derived table `v` first counts visits per member and branch; the outer query averages these counts per branch.

```sql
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
```

![](screenshots/2-14.png)

*Screenshot 2-14.*

### Requirement 15 - Subquery in WHERE

Members with a currently valid membership who have never booked a class - a target group for a promotion of group classes. (Note: `NOT IN` must not be used with a subquery that can return NULL; `booking.member_id` is NOT NULL.)

```sql
SELECT m.member_number, p.first_name, p.last_name
FROM member m
JOIN person p ON p.person_id = m.person_id
WHERE m.member_id NOT IN (SELECT b.member_id FROM booking b)
  AND m.member_id IN (SELECT ms.member_id
                      FROM membership ms
                      WHERE CURRENT_DATE BETWEEN ms.start_date AND ms.end_date);
```

![](screenshots/2-15.png)

*Screenshot 2-15.*

### Requirement 16 - Join of at least five tables

Upcoming bookings with all details - eight tables (`person` is joined twice, once for the member and once for the trainer).

```sql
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
```

![](screenshots/2-16.png)

*Screenshot 2-16.*

### Requirement 17 - Integrity constraints and cascading rules

**Constraints added:** the e-mail column is shortened to a realistic `VARCHAR(120)` and checked by a regular expression; a unique expression index on `lower(email)` prevents two accounts differing only in letter case; CHECK constraints guarantee non-negative prices, salaries and costs, positive capacities, `ends_at > starts_at`, `end_date >= start_date`, a valid currency code, valid opening hours and a valid username; the serial number of equipment becomes UNIQUE.

**Foreign-key rules (17a)** - previously every FK used the default `NO ACTION`:

| Foreign key | Rule | Why |
|---|---|---|
| `user_account_role` → `user_account`, `app_role` | CASCADE | intersection rows have no meaning without their parents |
| `employee_specialization` → `employee` | CASCADE | certificates belong to the employee record |
| `user_account` → `person` | CASCADE | deleting a person (GDPR request) removes the sign-in account |
| `booking` → `class_session` | CASCADE | a wrongly created session is removed together with its bookings |
| `person` → `address` | SET NULL | the address is optional; deleting it only clears the reference |
| `maintenance_record` → `employee` | SET NULL | the service history must survive when the technician's record is deleted |
| `payment` → `membership` | RESTRICT | financial records must never disappear (accounting law) |
| other FKs (e.g. `membership` → `member`) | NO ACTION | deleting a member with history must be a conscious decision |

```sql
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
```

![](screenshots/2-17.png)

*Screenshot 2-17 - result of the FK overview query and a failing insert, e.g. `INSERT INTO payment ... amount = -5` (violates `ck_payment_amount`).*

### Requirement 18 - Indexes and EXPLAIN

**18a - comparison.** The sample table is small, so the demonstration inserts 300 000 historical check-ins inside a transaction and rolls them back at the end. Without an index the planner must read the whole table (*Parallel Seq Scan*, ~2 500 buffers, ~30 ms in the test run); with the B-tree index on `checked_in_at` it performs an *Index Scan* that reads ~9 buffers and finishes in ~0.1 ms.

```sql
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
```

![](screenshots/2-18a_1.png)

![](screenshots/2-18a_2.png)

*Screenshot 2-18a - both EXPLAIN outputs (Seq Scan vs. Index Scan).*

![](screenshots/2-18b.png)

*Screenshot 2-18b - EXPLAIN of the accent-insensitive search using `idx_person_last_name_unaccent`.*

**18b - why these columns.** `check_in.checked_in_at` and `payment.paid_at` are filtered by time windows in dashboards and monthly reports; `(member_id, checked_in_at)` serves the visit history of one member; PostgreSQL does not create indexes on foreign keys automatically, so `booking(session_id, status)` and `payment(membership_id)` speed up joins, the free-place counting and cascading deletes; `class_session.starts_at` serves the timetable; `membership(member_id, start_date, end_date)` the validity check performed on every booking and check-in; the expression index on `lower(f_unaccent(last_name))` with `text_pattern_ops` serves the prefix search with and without accents.

**18c - benefits and pitfalls.** An index turns a full scan (O(n)) into a tree search (O(log n)), supports ORDER BY, enforces uniqueness and speeds up joins on foreign keys. On the other hand every index occupies disk space and memory, slows down every INSERT/UPDATE/DELETE (the index must be maintained and written to the WAL), must be vacuumed and can become bloated; the planner does not use it for low-selectivity conditions (e.g. a boolean column) or for small tables, and it is useless when the query applies a function to the column that is not part of the index (`WHERE lower(email) = ...` needs an index on `lower(email)`). Indexes should therefore be created for real query patterns and unused ones removed (`pg_stat_user_indexes.idx_scan = 0`).

### Requirement 19 - Stored procedure

**Use case:** booking a group class from the member portal. `sp_book_class(member_id, session_id)` locks the session row (`FOR UPDATE`, so two concurrent calls cannot take the last place), validates that the session exists, is not cancelled and has not started, checks that the member has an active membership including group classes on the day of the session, and inserts the booking - or re-activates a previously cancelled one (`ON CONFLICT ... DO UPDATE`). The capacity is enforced by the trigger of requirement 21. The second call demonstrates a refused booking (member without a valid membership).

```sql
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
```

![](screenshots/2-19_1.png)

![](screenshots/2-19_2.png)

*Screenshot 2-19 - NOTICE "Booking confirmed ..." and the refused booking.*

### Requirement 20 - User-defined function

**Use case:** the timetable shows how many places are left. `fn_session_free_spots(session_id)` returns the booking limit minus the active bookings (`booked`, `attended`). It is `STABLE` (reads but does not modify data) and `SECURITY DEFINER` with a fixed `search_path`, so it counts all bookings even for the application role whose view is restricted by row-level security (requirement 27). It is reused by the trigger and the procedure.

```sql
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
```

![](screenshots/2-20.png)

*Screenshot 2-20.*

### Requirement 21 - Trigger

`trg_booking_capacity` (BEFORE INSERT OR UPDATE OF status ON booking) rejects a booking for a cancelled session or for a full session. Implementing the rule in a trigger guarantees it also for inserts that do not go through the procedure (admin tools, imports). The test block shows the trigger rejecting a booking of a cancelled session.

```sql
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
```

![](screenshots/2-21.png)

*Screenshot 2-21 - NOTICE "Trigger worked: Class session ... is cancelled".*

### Requirement 22 - Complex view

`v_member_overview` is the reception dashboard: one row per member with personal data, home branch, currently valid plan (found by a `LEFT JOIN LATERAL` subquery), its state ("valid", "expiring soon", "no valid membership"), number of visits in the last 30 days, upcoming bookings (correlated subqueries) and lifetime spend (aggregated derived table). The application reads one simple view instead of repeating a 6-table query.

```sql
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
```

![](screenshots/2-22_1.png)

![](screenshots/2-22_2.png)

*Screenshot 2-22.*

### Requirement 23 - Materialized view

`mv_class_attendance_stats` joins six tables (`class_session`, `class_type`, `room`, `branch`, `employee` and `booking`), aggregates bookings with `COUNT`, `COUNT ... FILTER`, `SUM`, `MAX` and percentages, groups by branch and class type, keeps only groups with at least two sessions (`HAVING`) and uses a compound `WHERE` (not cancelled, the last 90 days, active trainer, beginner classes only when they have at least 12 places).

**Why a materialized view:** the management report is opened many times a day but the underlying data change only slightly; recomputing the aggregation over thousands of bookings on every page load would load the OLTP database. The materialized view stores the result physically, it can be indexed, and it is refreshed once a night with `REFRESH MATERIALIZED VIEW CONCURRENTLY` (possible thanks to the unique index; readers are not blocked during the refresh). The price is that the data are only as fresh as the last refresh (column `refreshed_at`).

```sql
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
```

![](screenshots/2-23.png)

*Screenshot 2-23.*

## Subpart B: Security

The security scripts are executed as `postgres` after the SQL script. pgAudit can be loaded only at server start, so the security part is split in two files with a restart in between:

```bash
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/part2_security.sql
docker compose restart postgres
docker exec -it bds-postgres psql -U postgres -d fitness_centre -v ON_ERROR_STOP=1 -f /project/part2_security_after_restart.sql
```

### Requirement 24 - Schema bds instead of public

All tables (with their data, identity sequences, indexes, constraints and triggers), views, the materialized view, functions and the procedure are moved with `ALTER ... SET SCHEMA` - the data are not copied, only the catalogue entry changes, so the move is instant and keeps all OIDs and dependencies valid. Objects owned by extensions (`unaccent`) stay in `public`. Routines with a fixed `search_path` are updated and the database default `search_path` is set to `bds, public`. Finally `CREATE` on `public` and `CONNECT` on the database are revoked from `PUBLIC`.

**Security benefits of avoiding `public`:** in PostgreSQL ≤ 14 every role could create objects in `public`; an attacker could create a function or table with the same name as a system object and, because `public` is in everybody's `search_path`, have it executed by another user (search-path hijacking, CVE-2018-1058). A dedicated schema with explicit `USAGE` grants gives a clear boundary for privileges (`GRANT ... ON ALL TABLES IN SCHEMA bds`), separates application objects from extensions and from other applications in the same database, and makes default privileges and backups (`pg_dump -n bds`) easier to manage.

```sql
CREATE SCHEMA IF NOT EXISTS bds AUTHORIZATION postgres;

-- 24a Move all application objects (tables with their data, identity
--     sequences, indexes and constraints, views, materialized views,
--     functions, procedures) from public to bds. Objects that belong to an
--     extension (unaccent) stay where the extension lives.
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT c.relname,
               CASE c.relkind WHEN 'v' THEN 'VIEW'
                              WHEN 'm' THEN 'MATERIALIZED VIEW'
                              ELSE 'TABLE' END AS kind
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'public'
          AND c.relkind IN ('r', 'p', 'v', 'm')
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = c.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('ALTER %s public.%I SET SCHEMA bds', r.kind, r.relname);
        RAISE NOTICE 'moved % public.% -> bds', lower(r.kind), r.relname;
    END LOOP;

    FOR r IN
        SELECT p.proname, pg_get_function_identity_arguments(p.oid) AS args,
               CASE p.prokind WHEN 'p' THEN 'PROCEDURE' ELSE 'FUNCTION' END AS kind
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public'
          AND NOT EXISTS (SELECT 1 FROM pg_depend d WHERE d.objid = p.oid AND d.deptype = 'e')
    LOOP
        EXECUTE format('ALTER %s public.%I(%s) SET SCHEMA bds', r.kind, r.proname, r.args);
        RAISE NOTICE 'moved % public.%(%) -> bds', lower(r.kind), r.proname, r.args;
    END LOOP;
END $$;

-- routines with a fixed search_path must now look into bds (also protects
-- SECURITY DEFINER functions against search_path hijacking)
ALTER FUNCTION  bds.fn_session_free_spots(BIGINT)       SET search_path = bds, pg_catalog;
ALTER FUNCTION  bds.trg_fn_booking_capacity()           SET search_path = bds, pg_catalog;
ALTER PROCEDURE bds.sp_book_class(BIGINT, BIGINT)       SET search_path = bds, pg_catalog;

-- unqualified names resolve to bds for every new session of this database
ALTER DATABASE fitness_centre SET search_path = bds, public;
SET search_path = bds, public;

-- verification: nothing of the application is left in public
SELECT n.nspname AS schema_name,
       COUNT(*) FILTER (WHERE c.relkind = 'r') AS tables,
       COUNT(*) FILTER (WHERE c.relkind = 'v') AS views,
       COUNT(*) FILTER (WHERE c.relkind = 'm') AS materialized_views,
       COUNT(*) FILTER (WHERE c.relkind = 'S') AS sequences
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname IN ('public', 'bds')
GROUP BY n.nspname;

SELECT COUNT(*) AS members_in_bds FROM bds.member;

-- 24b Nobody except the owner may create objects in public
--     (default since PostgreSQL 15, stated explicitly for older clusters)
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
-- ... and nobody may connect to the database unless explicitly allowed (REQ 25c)
REVOKE ALL ON DATABASE fitness_centre FROM PUBLIC;
```

![](screenshots/2-24_1.png)

![](screenshots/2-24_2.png)

![](screenshots/2-24_3.png)

*Screenshot 2-24 - NOTICE list of moved objects and the verification query; Object Explorer showing schema `bds`.*

### Requirement 25 - Roles bds-app and bds-script

Both roles are plain login roles created with `NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT`; they own no table and are members of no other role (principle of least privilege).

**bds-app** - the login of the application server:

* **write privileges** - `INSERT`, `UPDATE`, `DELETE` on all tables of `bds`, `EXECUTE` on the functions and the procedure;
* **read privileges, table level** - `SELECT` is granted table by table on every table and view that has **no** sensitive column;
* **read privileges, column level** - `bds.employee` contains `salary` and the bank account. It gets **no** table-level `SELECT`; `SELECT` is granted only on the explicit list of permitted columns `employee_id, person_id, branch_id, position_id, hire_date, termination_date, is_active`;
* **no broader access** - the script revokes table-level `SELECT` on `employee`, revokes all table privileges in `bds` from `PUBLIC` (every role is implicitly a member of `PUBLIC`) and removes any role membership of `bds-app`; `NOINHERIT` prevents inheriting privileges of roles granted later. Default privileges grant only the write privileges for future tables, so a new table with sensitive columns never becomes readable by accident;
* **sequences** - all privileges on all sequences (identity columns call `nextval`);
* **connection** - `CONNECT` on the database (revoked from `PUBLIC` in requirement 24), `CONNECTION LIMIT 100`, own `search_path`, `statement_timeout` and `idle_in_transaction_session_timeout`; network restrictions follow in `pg_hba.conf` (requirement 28).

**bds-script** - a nightly reporting script: `CONNECT`, `USAGE`, `SELECT` only on the tables it needs, `default_transaction_read_only = on`, connection limit 2.

**Why a column-level REVOKE does not override a table-level SELECT.** PostgreSQL privileges are purely additive: a role may read a column if it holds `SELECT` on the whole table *or* on that column, directly, through `PUBLIC` or through a role it is a member of. There is no "deny" entry. A table-level `SELECT` therefore covers all columns, including those added later, and `REVOKE SELECT (salary) ON employee FROM "bds-app"` only removes a column-level grant on `salary` - which does not exist - while the table-level grant keeps allowing `SELECT salary`. The only correct way is to have no table-level `SELECT` at all (from the role itself, `PUBLIC` or any role it inherits from) and grant `SELECT` on the permitted columns. (Conversely, `REVOKE SELECT ON employee` at table level also removes the column-level grants, which is why the script grants the permitted columns again afterwards.)

**Verification.** The script shows that `bds-app` is not a superuser, owns no table and belongs to no role; lists the table privileges (no `SELECT` on `employee`); evaluates `has_column_privilege` for every column of `employee` (it takes table-level grants, `PUBLIC` and role membership into account - `salary` and `bank_account_number` are `false`); and finally switches to `bds-app` with `SET ROLE`, so all privilege checks are made for `bds-app` and not for the superuser session: the permitted columns are returned, while `SELECT salary`, `SELECT *` and a `WHERE salary > ...` condition all fail with *permission denied*. The same result is obtained after logging in directly as `bds-app`:

```text
docker exec -it bds-postgres psql -U bds-app -d fitness_centre
fitness_centre=> SELECT employee_id, hire_date FROM employee LIMIT 2;   -- works
fitness_centre=> SELECT salary FROM employee;
ERROR:  permission denied for table employee
```

```sql
-- Neither role is a superuser, owns any table, or is a member of another role
-- (NOINHERIT additionally prevents inheriting privileges of roles granted later).
CREATE ROLE "bds-app"    WITH LOGIN PASSWORD 'ChangeMe-App-2026!'    NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;
CREATE ROLE "bds-script" WITH LOGIN PASSWORD 'ChangeMe-Script-2026!' NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT;

GRANT USAGE ON SCHEMA bds    TO "bds-app", "bds-script";
GRANT USAGE ON SCHEMA public TO "bds-app", "bds-script";     -- extension functions (unaccent, pgcrypto)

-- 25a (1) write privileges on all tables of bds
GRANT INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA bds TO "bds-app";
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA bds TO "bds-app";
GRANT EXECUTE ON ALL PROCEDURES IN SCHEMA bds TO "bds-app";

-- the overview view is read-only for the application
REVOKE INSERT, UPDATE, DELETE ON bds.v_member_overview FROM "bds-app";

-- 25a (2) read privileges
--   * table-level SELECT on every table/view WITHOUT sensitive columns
--   * bds.employee contains salary and the bank account -> NO table-level
--     SELECT, only column-level SELECT on an explicit list of permitted columns
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT c.relname
        FROM pg_class c
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'bds'
          AND c.relkind IN ('r', 'p', 'v', 'm')
          AND c.relname NOT IN ('employee')          -- tables with restricted columns
    LOOP
        EXECUTE format('GRANT SELECT ON bds.%I TO "bds-app"', r.relname);
    END LOOP;
END $$;

GRANT SELECT (employee_id, person_id, branch_id, position_id,
              hire_date, termination_date, is_active)
   ON bds.employee TO "bds-app";

-- 25a (3) make sure no broader read access remains:
--   * a table-level SELECT on employee would cover ALL columns -> remove it
--     (a column-level REVOKE SELECT (salary) would NOT help, see documentation)
REVOKE SELECT ON bds.employee FROM "bds-app";
GRANT SELECT (employee_id, person_id, branch_id, position_id,
              hire_date, termination_date, is_active)
   ON bds.employee TO "bds-app";                   -- re-grant the permitted columns
--   * PUBLIC: every role is implicitly a member of PUBLIC
REVOKE ALL ON ALL TABLES IN SCHEMA bds FROM PUBLIC;
--   * role membership: bds-app must not be a member of any role
DO $$
DECLARE
    r RECORD;
BEGIN
    FOR r IN
        SELECT g.rolname
        FROM pg_auth_members m
        JOIN pg_roles g ON g.oid = m.roleid
        WHERE m.member = 'bds-app'::regrole
    LOOP
        EXECUTE format('REVOKE %I FROM "bds-app"', r.rolname);
    END LOOP;
END $$;

-- tables created later by postgres in bds: write privileges automatically,
-- read privileges are granted explicitly table by table (as above), so a new
-- table with sensitive columns is never readable by accident
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA bds
    GRANT INSERT, UPDATE, DELETE ON TABLES TO "bds-app";
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA bds
    GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO "bds-app";

-- 25b full privileges on all sequences (identity columns use them)
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA bds TO "bds-app";

-- 25c connection permissions (together with pg_hba.conf, REQ 28)
GRANT CONNECT ON DATABASE fitness_centre TO "bds-app";
ALTER ROLE "bds-app" CONNECTION LIMIT 100;                 -- pool size of the application server
ALTER ROLE "bds-app" SET search_path = bds, public;
ALTER ROLE "bds-app" SET statement_timeout = '30s';        -- runaway queries are cancelled
ALTER ROLE "bds-app" SET idle_in_transaction_session_timeout = '60s';

-- 25d bds-script: read-only access to selected tables (nightly attendance report)
GRANT CONNECT ON DATABASE fitness_centre TO "bds-script";
ALTER ROLE "bds-script" CONNECTION LIMIT 2;
ALTER ROLE "bds-script" SET search_path = bds, public;
ALTER ROLE "bds-script" SET default_transaction_read_only = on;
GRANT SELECT ON bds.branch, bds.room, bds.class_type, bds.class_session,
                bds.booking, bds.check_in, bds.mv_class_attendance_stats
   TO "bds-script";

-- ---------------------------------------------------------------------
-- verification
-- ---------------------------------------------------------------------
-- (1) bds-app is a plain login role: no superuser, no BYPASSRLS, owns no
--     table and is a member of no other role
SELECT r.rolname, r.rolsuper, r.rolinherit, r.rolbypassrls,
       (SELECT COUNT(*) FROM pg_auth_members m WHERE m.member = r.oid)          AS member_of_roles,
       (SELECT COUNT(*) FROM pg_tables t WHERE t.tableowner = r.rolname)         AS owned_tables,
       (SELECT tableowner FROM pg_tables WHERE schemaname = 'bds' AND tablename = 'employee') AS employee_owner
FROM pg_roles r
WHERE r.rolname IN ('bds-app', 'bds-script');

-- (2) table-level privileges of both roles (employee has no SELECT for bds-app)
SELECT grantee, table_name, string_agg(privilege_type, ', ' ORDER BY privilege_type) AS privileges
FROM information_schema.role_table_grants
WHERE grantee IN ('bds-app', 'bds-script', 'PUBLIC') AND table_schema = 'bds'
GROUP BY grantee, table_name
ORDER BY grantee, table_name;

-- (3) effective read access of bds-app on every column of employee
--     (has_column_privilege also takes table-level grants, PUBLIC and role
--      membership into account)
SELECT a.attname AS column_name,
       has_column_privilege('bds-app', 'bds.employee', a.attname, 'SELECT') AS bds_app_can_read
FROM pg_attribute a
WHERE a.attrelid = 'bds.employee'::regclass
  AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY a.attnum;

SELECT has_table_privilege('bds-app', 'bds.employee', 'SELECT') AS table_level_select_on_employee;

-- (4) demonstration as bds-app (SET ROLE switches current_user; every privilege
--     check below is made for bds-app, not for the superuser session)
SET ROLE "bds-app";
SELECT current_user, (SELECT rolsuper FROM pg_roles WHERE rolname = current_user) AS is_superuser;

-- permitted columns can be read
SELECT employee_id, branch_id, position_id, hire_date, is_active
FROM bds.employee
ORDER BY employee_id
LIMIT 5;

-- restricted columns are denied
DO $$
BEGIN
    PERFORM salary FROM bds.employee LIMIT 1;
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'bds-app SELECT salary: %', SQLERRM;
END $$;

DO $$
BEGIN
    PERFORM * FROM bds.employee LIMIT 1;              -- SELECT * includes salary
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'bds-app SELECT *: %', SQLERRM;
END $$;

DO $$
BEGIN
    PERFORM employee_id FROM bds.employee WHERE salary > 50000;   -- also in WHERE
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'bds-app WHERE salary: %', SQLERRM;
END $$;

-- tables without sensitive columns are readable at table level
SELECT COUNT(*) AS members_visible_to_app FROM bds.member;
RESET ROLE;

-- (5) the same from a real bds-app login (psql / pgAdmin connected as bds-app):
--   docker exec -it bds-postgres psql -U bds-app -d fitness_centre
--   fitness_centre=> SELECT salary FROM employee;
--   ERROR:  permission denied for table employee

-- test: bds-script is read-only
SET ROLE "bds-script";
SELECT COUNT(*) AS sessions_visible_to_script FROM bds.class_session;
DO $$
BEGIN
    DELETE FROM bds.check_in WHERE check_in_id = 1;
EXCEPTION WHEN insufficient_privilege OR read_only_sql_transaction THEN
    RAISE NOTICE 'bds-script: %', SQLERRM;
END $$;
RESET ROLE;
```

![](screenshots/2-25_1.png)

![](screenshots/2-25_2.png)

![](screenshots/2-25_3.png)

![](screenshots/2-25_4.png)

*Screenshot 2-25 - role overview, table privileges, `has_column_privilege` result, readable columns and the three "permission denied" notices (tab *Messages*); optionally the direct `bds-app` login in psql.*

### Requirement 26 - Column encryption with pgcrypto

**Rationale:** the IBAN of an employee is sensitive personal and financial data that would allow fraud; it is needed only by the HR payroll export and is never searched or joined. It is therefore encrypted with `pgp_sym_encrypt(..., 'cipher-algo=aes256')` into a `BYTEA` column and the plain-text column is dropped. Whoever obtains a backup, a disk image or reads the table with insufficient rights sees only ciphertext. The key is not stored in the database - the HR application supplies it per session (`SET bds.encryption_key = ...`; in production from a secret store). Passwords are, in contrast, never decrypted - they are hashed one-way with bcrypt (`crypt()` + `gen_salt('bf')`); the sign-in check compares `crypt(input, stored_hash)` with the stored hash.

```sql
CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA public;

-- demo key - in production it comes from a secret store / environment variable
SET bds.encryption_key = 'FitHub-HR-Demo-Key-2026-change-me';

ALTER TABLE bds.employee ADD COLUMN bank_account_encrypted BYTEA;

UPDATE bds.employee
SET bank_account_encrypted = pgp_sym_encrypt(bank_account_number,
                                             current_setting('bds.encryption_key'),
                                             'cipher-algo=aes256')
WHERE bank_account_number IS NOT NULL;

-- the plain-text column is removed completely
ALTER TABLE bds.employee DROP COLUMN bank_account_number;

-- what is stored on disk / in backups (unreadable)
SELECT employee_id, encode(substring(bank_account_encrypted FROM 1 FOR 24), 'hex') || '...' AS stored_value
FROM bds.employee
ORDER BY employee_id
LIMIT 3;

-- decryption with the key (HR report)
SELECT e.employee_id,
       p.first_name,
       p.last_name,
       pgp_sym_decrypt(e.bank_account_encrypted, current_setting('bds.encryption_key')) AS bank_account_number
FROM bds.employee e
JOIN bds.person p ON p.person_id = e.person_id
ORDER BY e.employee_id;

-- passwords are not encrypted but hashed (one-way, bcrypt via crypt()):
-- sign-in check of user "tseda" with the demo password
SELECT username,
       password_hash = crypt('FitHub2026!', password_hash)  AS correct_password,
       password_hash = crypt('wrong-password', password_hash) AS wrong_password
FROM bds.user_account
WHERE username = 'tseda';

RESET bds.encryption_key;
```

![](screenshots/2-26_1.png)

![](screenshots/2-26_2.png)

![](screenshots/2-26_3.png)

*Screenshot 2-26 - ciphertext, decrypted values and the password check.*

### Requirement 27 - Row Level Security

A member signed in to the portal must see only his/her own bookings, although the portal uses one shared database login (`bds-app`). After the sign-in the application sets `bds.current_member_id`; the policy `booking_own_rows` filters reads (`USING`) and rejects writes for another member (`WITH CHECK`). Without the setting the role sees no rows at all (safe default). The reporting role has a read-all policy; the owner `postgres` (superuser) bypasses RLS. Functions that must see all rows (free places) are `SECURITY DEFINER`.

```sql
ALTER TABLE bds.booking ENABLE ROW LEVEL SECURITY;

CREATE POLICY booking_own_rows ON bds.booking
    FOR ALL
    TO "bds-app"
    USING      (member_id = NULLIF(current_setting('bds.current_member_id', TRUE), '')::BIGINT)
    WITH CHECK (member_id = NULLIF(current_setting('bds.current_member_id', TRUE), '')::BIGINT);

CREATE POLICY booking_reporting_read ON bds.booking
    FOR SELECT
    TO "bds-script"
    USING (TRUE);

-- demonstration
SELECT COUNT(*) AS all_bookings_as_postgres FROM bds.booking;

SET ROLE "bds-app";
SET bds.current_member_id = '3';
SELECT booking_id, member_id, session_id, status FROM bds.booking ORDER BY booking_id;   -- only member 3

-- inserting a booking for somebody else violates WITH CHECK
DO $$
BEGIN
    INSERT INTO bds.booking (member_id, session_id, status) VALUES (4, 61, 'booked');
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'RLS: %', SQLERRM;
END $$;

RESET bds.current_member_id;
SELECT COUNT(*) AS bookings_without_member_context FROM bds.booking;  -- 0 rows
RESET ROLE;

SET ROLE "bds-script";
SELECT COUNT(*) AS bookings_visible_to_reporting FROM bds.booking;    -- all rows
RESET ROLE;
```

![](screenshots/2-27_1.png)

![](screenshots/2-27_2.png)

![](screenshots/2-27_3.png)

![](screenshots/2-27_4.png)

*Screenshot 2-27 - postgres sees all bookings, bds-app sees only member 3, the violating insert, bds-script sees all.*

### Requirement 28 - Securing network connections (pg_hba.conf)

**28a - function.** `pg_hba.conf` (host-based authentication, in the data directory; `SHOW hba_file;`) decides *who may connect from where and how they must authenticate*. Each line has the form `TYPE DATABASE USER ADDRESS METHOD`:

* **TYPE** - `local` (Unix socket), `host` (TCP/IP with or without SSL), `hostssl` (TCP/IP only with SSL), `hostnossl`;
* **DATABASE** / **USER** - names, `all`, `+group`, or `@file`;
* **ADDRESS** - client IP range in CIDR (`192.168.10.20/32`), not used for `local`;
* **METHOD** - `scram-sha-256` (recommended password challenge-response), `md5` (deprecated), `peer` (OS user = DB user, for `local`), `cert` (client certificate), `reject`, `trust` (never in production).

Lines are evaluated from top to bottom and the *first* matching line is used; if none matches, the connection is rejected. Changes are applied with `SELECT pg_reload_conf();` and can be checked in the view `pg_hba_file_rules` (column `error`). `listen_addresses` in `postgresql.conf` additionally limits on which network interfaces the server listens at all.

**28b - configuration** (file `config/pg_hba.conf`): `postgres` only through the local socket with `peer`, `bds-script` only from localhost, `bds-app` from localhost and from the application server 192.168.10.20 (TLS required), everything else explicitly rejected.

```text
# =====================================================================
#  BDS Project Assignment 1 - REQ 28: pg_hba.conf for the FitHub database
#
#  Location: $PGDATA/pg_hba.conf   (SHOW hba_file;)
#  Apply   : SELECT pg_reload_conf();   or   sudo systemctl reload postgresql
#  Check   : SELECT * FROM pg_hba_file_rules;
#
#  Rules are evaluated top-down, the FIRST matching line wins; if no line
#  matches, the connection is rejected. Role names containing "-" must be
#  written in double quotes.
#
#  Example addresses:  application server 192.168.10.20
# =====================================================================

# TYPE    DATABASE         USER           ADDRESS              METHOD

# --- postgres: administration only through the local Unix socket ------
#     (peer = the OS user must be "postgres", e.g. sudo -u postgres psql)
local     all              postgres                            peer

# --- bds-script: strictly localhost (cron job on the database server) --
local     fitness_centre   "bds-script"                        scram-sha-256
host      fitness_centre   "bds-script"   127.0.0.1/32         scram-sha-256
host      fitness_centre   "bds-script"   ::1/128              scram-sha-256

# --- bds-app: localhost and the application server --------------------
host      fitness_centre   "bds-app"      127.0.0.1/32         scram-sha-256
host      fitness_centre   "bds-app"      ::1/128              scram-sha-256
#     the network connection from the application server must use TLS
hostssl   fitness_centre   "bds-app"      192.168.10.20/32     scram-sha-256

# --- everything else is refused explicitly (and logged) -----------------
local     all              all                                 reject
host      all              all            0.0.0.0/0            reject
host      all              all            ::/0                 reject

# Replication connections are not used in this project; if a standby is
# added later, allow it explicitly, e.g.:
# hostssl replication      replicator     192.168.10.30/32     scram-sha-256
```

![](screenshots/2-28.png)

*Screenshot 2-28 - pg_hba_file_rules of the Docker container (the rules shown in config/pg_hba.conf are the production example).*

### Requirement 29 - Auditing (pgAudit and an audit trigger)

#### 29a - pgAudit (server-log auditing)

**pgAudit** is an extension that writes detailed audit records of SQL statements into the PostgreSQL **server log**. It is not part of core PostgreSQL:

1. **Install the package** - the project's Docker image is built from `docker/postgres/Dockerfile`, which adds `postgresql-17-pgaudit` to the official `postgres:17` image (on a Debian/Ubuntu server: `sudo apt install postgresql-17-pgaudit`).
2. **Server configuration** - the library must be loaded when the server starts: `ALTER SYSTEM SET shared_preload_libraries = 'pgaudit'` (stored in `postgresql.auto.conf`; on a server with other preloaded libraries the value is appended, e.g. `'pg_stat_statements, pgaudit'`).
3. **Restart** - `docker compose restart postgres` (or `sudo systemctl restart postgresql`). A reload is not enough; without the restart `CREATE EXTENSION pgaudit` fails.
4. **Enable and configure** - `CREATE EXTENSION pgaudit`, then `pgaudit.log = 'write, ddl'` audits the classes *WRITE* (`INSERT`, `UPDATE`, `DELETE`, `TRUNCATE`, `COPY`) and *DDL* (`CREATE`, `ALTER`, `DROP`); `pgaudit.log_relation = on` writes one record per touched table and `pgaudit.log_parameter = on` adds bind-parameter values. These settings need only `pg_reload_conf()`.

```sql
-- the package is installed (otherwise stop here - a server with an unknown
-- library in shared_preload_libraries would not start)
SELECT name, default_version, installed_version
FROM pg_available_extensions
WHERE name = 'pgaudit';

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_available_extensions WHERE name = 'pgaudit') THEN
        RAISE EXCEPTION 'pgaudit is not installed - rebuild the image: docker compose up -d --build';
    END IF;
END $$;

SHOW shared_preload_libraries;          -- empty in the Docker image; append, never overwrite other libraries

-- [run separately - ALTER SYSTEM is not allowed in a transaction block]
ALTER SYSTEM SET shared_preload_libraries = 'pgaudit';

SELECT pg_reload_conf();                -- re-reads the configuration; preload libraries need a restart

SELECT name, setting, pending_restart
FROM pg_settings
WHERE name = 'shared_preload_libraries';  -- pending_restart = true: the change waits for a restart

-- =====================================================================
--  >>> RESTART THE SERVER NOW <<<
--      Docker :  docker compose restart postgres
--      Linux  :  sudo systemctl restart postgresql
--  then continue with part2_security_after_restart.sql
-- =====================================================================
```

![](screenshots/2-29a_1_1.png)

![](screenshots/2-29a_1_2.png)

*Screenshot 2-29a-1 - `pg_available_extensions` with pgaudit, `pending_restart = true` after `ALTER SYSTEM`.*

```sql
-- the library is loaded now
SHOW shared_preload_libraries;

CREATE EXTENSION IF NOT EXISTS pgaudit WITH SCHEMA public;

-- audit class WRITE (INSERT, UPDATE, DELETE, TRUNCATE, COPY) and DDL
-- [run separately]
ALTER SYSTEM SET pgaudit.log = 'write, ddl';
-- [run separately]
ALTER SYSTEM SET pgaudit.log_relation = on;     -- one record per touched table
-- [run separately]
ALTER SYSTEM SET pgaudit.log_parameter = on;    -- values of bind parameters
SELECT pg_reload_conf();                        -- pgaudit.* do not need a restart

SELECT name, setting, source
FROM pg_settings
WHERE name LIKE 'pgaudit.%' AND name IN ('pgaudit.log', 'pgaudit.log_relation', 'pgaudit.log_parameter');

-- sample statements - each one produces an AUDIT record in the server log
CREATE TABLE bds.pgaudit_demo (                                  -- DDL
    demo_id  INTEGER PRIMARY KEY,
    note     VARCHAR(50)
);
INSERT INTO bds.pgaudit_demo VALUES (1, 'inserted');              -- WRITE
UPDATE bds.pgaudit_demo SET note = 'updated' WHERE demo_id = 1;   -- WRITE
UPDATE bds.membership_plan SET description = description          -- WRITE on a real table
WHERE name = 'Student Monthly';
DELETE FROM bds.pgaudit_demo WHERE demo_id = 1;                   -- WRITE
SELECT COUNT(*) FROM bds.member;                                  -- READ: NOT audited (class not enabled)
DROP TABLE bds.pgaudit_demo;                                      -- DDL

-- The records are in the SERVER LOG, not in any table. Show them with:
--   docker compose logs postgres | Select-String "AUDIT"          (PowerShell)
--   docker compose logs postgres | grep AUDIT                     (bash)
-- Example:
--   LOG:  AUDIT: SESSION,1,1,DDL,CREATE TABLE,TABLE,bds.pgaudit_demo,"CREATE TABLE bds.pgaudit_demo (...)",<none>
--   LOG:  AUDIT: SESSION,2,1,WRITE,INSERT,TABLE,bds.pgaudit_demo,"INSERT INTO bds.pgaudit_demo VALUES (1, 'inserted')",<none>
-- After REQ 30 (logging_collector = on + restart) the log is written into
-- files in $PGDATA/log instead:
--   docker exec bds-postgres sh -c "grep -h AUDIT /data/postgres/pgdata/log/*.log"

-- pgAudit does NOT fill any table - there is no table with these records:
SELECT COUNT(*) AS pgaudit_tables
FROM pg_tables
WHERE tablename ILIKE '%audit%' AND schemaname NOT IN ('pg_catalog', 'information_schema');
```

The sample statements (create table, insert, two updates, delete, drop table) each produce an `AUDIT` record; the `SELECT` produces none, because the class *READ* is not enabled. The records are read from the server log:

```text
PS> docker compose logs postgres | Select-String "AUDIT"
bds-postgres | LOG:  AUDIT: SESSION,1,1,DDL,CREATE TABLE,TABLE,bds.pgaudit_demo,"CREATE TABLE bds.pgaudit_demo (...)",<none>
bds-postgres | LOG:  AUDIT: SESSION,2,1,WRITE,INSERT,TABLE,bds.pgaudit_demo,"INSERT INTO bds.pgaudit_demo VALUES (1, 'inserted')",<none>
bds-postgres | LOG:  AUDIT: SESSION,3,1,WRITE,UPDATE,TABLE,bds.pgaudit_demo,"UPDATE bds.pgaudit_demo SET note = 'updated' ...",<none>
...
```

Each record contains the audit type (`SESSION`), statement and sub-statement id, class, command, object type and name, the full statement text and the parameters. With `logging_collector = on` (requirement 30) the same records are written into files in `$PGDATA/log` (`docker exec bds-postgres sh -c "grep -h AUDIT /data/postgres/pgdata/log/*.log"`).

![](screenshots/2-29a_2_1.png)

![](screenshots/2-29a_2_2.png)

*Screenshot 2-29a-2 - pgAudit settings in pgAdmin and the AUDIT records in the server log (docker compose logs postgres).*

**pgAudit writes only to the server log - it does not populate any audit table.** Its records cannot be queried with SQL inside the database (the last query of the block shows that no audit table exists at this point); they are processed by log tools (grep, a SIEM, a log shipper). This is intentional: a database user, even the table owner, cannot change records that have already left the database.

#### 29b - Trigger-based auditing (audit table)

The table `bds.audit_log` stores table name, operation, record id, the executing database role (`current_user`), the login role (`session_user`), the application user (`bds.app_user` set by the application), client address, timestamp, transaction id, the old and new row as JSONB and, for UPDATE, only the changed columns. One generic trigger function (`AFTER INSERT OR UPDATE OR DELETE ... FOR EACH ROW`) is attached to `employee`, `payment`, `membership` and `user_account`. The application role may only *insert* into the audit table (through the trigger) - it can neither read nor change it. The demonstration raises a salary (HR), inserts a payment and changes a membership as `bds-app` (reception) and deletes the payment (admin).

```sql
CREATE TABLE bds.audit_log (
    audit_id        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name      VARCHAR(63)  NOT NULL,
    operation       VARCHAR(6)   NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    record_id       VARCHAR(40),
    db_user         VARCHAR(63)  NOT NULL,                 -- role that executed the statement (current_user)
    login_user      VARCHAR(63)  NOT NULL,                 -- role used to log in (session_user)
    app_user        VARCHAR(63),                           -- user of the application, if provided
    client_address  INET,
    changed_at      TIMESTAMP    NOT NULL DEFAULT clock_timestamp(),
    transaction_id  BIGINT       NOT NULL DEFAULT txid_current(),
    old_values      JSONB,
    new_values      JSONB,
    changed_columns JSONB                                  -- UPDATE only: new values of changed columns
);

CREATE INDEX idx_audit_log_table_time ON bds.audit_log (table_name, changed_at);

-- append-only for the application: it may write audit rows (through the
-- trigger) but never read, change or delete them
REVOKE ALL ON bds.audit_log FROM "bds-app", "bds-script";
GRANT INSERT ON bds.audit_log TO "bds-app";

CREATE OR REPLACE FUNCTION bds.fn_audit_row_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = bds, pg_catalog        -- SECURITY INVOKER: current_user = real executor
AS $$
DECLARE
    v_old  JSONB;
    v_new  JSONB;
    v_diff JSONB;
BEGIN
    IF TG_OP IN ('UPDATE', 'DELETE') THEN v_old := to_jsonb(OLD); END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') THEN v_new := to_jsonb(NEW); END IF;

    IF TG_OP = 'UPDATE' THEN
        SELECT jsonb_object_agg(n.key, n.value) INTO v_diff
        FROM jsonb_each(v_new) n
        WHERE v_old -> n.key IS DISTINCT FROM n.value;
        IF v_diff IS NULL THEN                 -- nothing really changed
            RETURN NEW;
        END IF;
    END IF;

    INSERT INTO audit_log (table_name, operation, record_id, db_user, login_user, app_user,
                           client_address, old_values, new_values, changed_columns)
    VALUES (TG_TABLE_NAME, TG_OP, COALESCE(v_new, v_old) ->> TG_ARGV[0], current_user, session_user,
            NULLIF(current_setting('bds.app_user', TRUE), ''), inet_client_addr(),
            v_old, v_new, v_diff);

    RETURN COALESCE(NEW, OLD);
END;
$$;

CREATE TRIGGER trg_audit_employee
    AFTER INSERT OR UPDATE OR DELETE ON bds.employee
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('employee_id');
CREATE TRIGGER trg_audit_payment
    AFTER INSERT OR UPDATE OR DELETE ON bds.payment
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('payment_id');
CREATE TRIGGER trg_audit_membership
    AFTER INSERT OR UPDATE OR DELETE ON bds.membership
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('membership_id');
CREATE TRIGGER trg_audit_user_account
    AFTER INSERT OR UPDATE OR DELETE ON bds.user_account
    FOR EACH ROW EXECUTE FUNCTION bds.fn_audit_row_change('user_account_id');

-- demonstration: salary raise (HR), new payment (reception app), deleted payment
SET bds.app_user = 'hr.konecny';
UPDATE bds.employee SET salary = salary + 2000 WHERE employee_id = 5;

SET ROLE "bds-app";
SET bds.app_user = 'reception.mach';
INSERT INTO bds.payment (membership_id, payment_method_id, amount, paid_at, transaction_reference)
VALUES (1, 2, 690.00, LOCALTIMESTAMP(0), 'TX-DEMO-0001');
UPDATE bds.membership SET auto_renew = TRUE WHERE membership_id = 1;
RESET ROLE;

SET bds.app_user = 'admin.konecny';
DELETE FROM bds.payment WHERE transaction_reference = 'TX-DEMO-0001';
RESET bds.app_user;

SELECT audit_id, table_name, operation, record_id, db_user, login_user, app_user, changed_at,
       changed_columns, old_values ->> 'amount' AS old_amount, new_values ->> 'amount' AS new_amount
FROM bds.audit_log
ORDER BY audit_id;
```

![](screenshots/2-29b_1.png)

![](screenshots/2-29b_2.png)

*Screenshot 2-29b - content of `bds.audit_log` after the demonstration.*

**Advantages of trigger auditing:** works without extensions and restarts, records the old and new values of each row, is queryable with SQL (reports, investigations), can store application context (application user), is transactional (a rolled-back change leaves no audit row). **Limitations:** it does not see `SELECT`, `TRUNCATE` (unless a statement trigger is added) or DDL; it slows down every write and the audit table grows quickly (partitioning/archiving needed); a superuser or the table owner can disable the trigger or delete audit rows (`session_replication_role = replica` also skips triggers); it records only the tables the trigger was attached to.

**Differences from pgAudit**

| | pgAudit | Audit trigger |
|---|---|---|
| Where records go | server log files | table `bds.audit_log` |
| Query with SQL | no (log tools) | yes |
| What is captured | statement text and parameters, per statement | old and new row values, per row |
| Statement classes | READ, WRITE, DDL, ROLE, FUNCTION, MISC | only INSERT / UPDATE / DELETE on chosen tables |
| `SELECT`, DDL, `GRANT` | yes (by class) | no |
| Setup | package, `shared_preload_libraries`, restart | plain SQL, no restart |
| Application context (app user) | no | yes (`bds.app_user`) |
| Tamper resistance | high - records leave the database | lower - superuser/owner can disable the trigger or delete rows |
| Rolled-back changes | logged (the statement was executed) | not logged (audit row is rolled back too) |

The two mechanisms are complementary: pgAudit answers *who executed which statement*, the trigger answers *how exactly the data changed*.

### Requirement 30 - Security hardening parameters

`ALTER SYSTEM` writes the parameters into `postgresql.auto.conf`, which is read after `postgresql.conf` and therefore overrides it; `pg_reload_conf()` applies parameters that do not need a restart.

| Parameter | Value | Purpose and benefit |
|---|---|---|
| `log_destination` | `stderr` | log format/target; with the logging collector stderr is redirected into files |
| `logging_collector` | `on` | background process that captures stderr into rotated log files, so no message is lost (restart required) |
| `log_filename` | `postgresql-%Y-%m-%d_%H%M%S.log` | time-stamped file names - easy to find the log of an incident and to archive |
| `log_file_mode` | `0640` | logs readable only by the owner and its group (e.g. a log shipper), not by other OS users - logs contain queries and personal data |
| `log_truncate_on_rotation` | `off` | an existing log file is never overwritten - evidence is preserved |
| `log_min_messages` | `warning` | server messages of severity WARNING and higher are logged; less noise than INFO/DEBUG |
| `log_min_error_statement` | `error` | the SQL statement that caused an ERROR is logged - shows failed attacks such as SQL injection probes |
| `log_connections` | `on` | every connection attempt with user, database and client address - detection of brute-force and unknown clients |
| `log_disconnections` | `on` | end and duration of each session - completes the access record |
| `log_statement` | `ddl` | all CREATE/ALTER/DROP are logged - unauthorised schema changes are traceable, without the volume of logging every query |

```sql
-- 30a logging
ALTER SYSTEM SET log_destination = 'stderr';
ALTER SYSTEM SET logging_collector = on;                         -- restart required
ALTER SYSTEM SET log_filename = 'postgresql-%Y-%m-%d_%H%M%S.log';
ALTER SYSTEM SET log_file_mode = '0640';
ALTER SYSTEM SET log_truncate_on_rotation = off;
ALTER SYSTEM SET log_min_messages = 'warning';
ALTER SYSTEM SET log_min_error_statement = 'error';
ALTER SYSTEM SET log_connections = on;
ALTER SYSTEM SET log_disconnections = on;
ALTER SYSTEM SET log_statement = 'ddl';

-- 30b encryption in transit (certificate files must exist in the data directory,
--     see the documentation for the openssl commands)
-- ALTER SYSTEM SET ssl = on;
-- ALTER SYSTEM SET ssl_cert_file = 'server.crt';
-- ALTER SYSTEM SET ssl_key_file = 'server.key';
-- ALTER SYSTEM SET ssl_min_protocol_version = 'TLSv1.2';
-- ALTER SYSTEM SET password_encryption = 'scram-sha-256';

SELECT pg_reload_conf();

-- check 1: what ALTER SYSTEM wrote into postgresql.auto.conf and whether it was applied
SELECT name, setting, applied, error
FROM pg_file_settings
WHERE sourcefile LIKE '%postgresql.auto.conf'
ORDER BY seqno;

-- check 2 (run in a new session after the reload): active value and pending restart
SELECT name, setting, pending_restart
FROM pg_settings
WHERE name IN ('log_destination', 'logging_collector', 'log_filename', 'log_file_mode',
               'log_truncate_on_rotation', 'log_min_messages', 'log_min_error_statement',
               'log_connections', 'log_disconnections', 'log_statement', 'ssl')
ORDER BY name;

-- SSL status of the current connection (after SSL has been enabled)
SELECT pid, ssl, version, cipher, bits
FROM pg_stat_ssl
WHERE pid = pg_backend_pid();
```

![](screenshots/2-30.png)

*Screenshot 2-30 - `pg_file_settings` result and the content of `postgresql.auto.conf`.*

**30b - SSL/TLS.** TLS encrypts the client-server traffic (passwords, personal data) and authenticates the server. Steps on Linux:

```bash
# 1. certificate and private key in the data directory (production: certificate from a CA)
cd /var/lib/postgresql/17/main          # SHOW data_directory;
sudo -u postgres openssl req -new -x509 -days 365 -nodes -text \
     -out server.crt -keyout server.key -subj "/CN=db.fithub.local"
sudo -u postgres chmod 600 server.key   # the server refuses a key readable by others
```

```sql
-- 2. enable SSL (since PostgreSQL 10 a reload is enough)
ALTER SYSTEM SET ssl = on;
ALTER SYSTEM SET ssl_cert_file = 'server.crt';
ALTER SYSTEM SET ssl_key_file = 'server.key';
ALTER SYSTEM SET ssl_min_protocol_version = 'TLSv1.2';
SELECT pg_reload_conf();
-- 3. verify the encrypted connection:  psql "host=localhost dbname=fitness_centre user=postgres sslmode=require"
SELECT ssl, version, cipher, bits FROM pg_stat_ssl WHERE pid = pg_backend_pid();
--  t | TLSv1.3 | TLS_AES_256_GCM_SHA384 | 256
```

4. In `pg_hba.conf` use `hostssl` for remote clients so that unencrypted connections are refused, and clients use `sslmode=verify-full` with the CA certificate (`sslrootcert`) to prevent man-in-the-middle attacks. Optionally the server can require client certificates (`clientcert=verify-full` or the `cert` method).

### Requirement 31 - Data directory and tablespaces

**Why a custom data directory.** In production the database files are placed on a dedicated volume (`/data/postgres`, `/postgres`): the volume can be sized, extended and backed up (snapshots) independently of the operating system, a full disk caused by data does not stop the OS (and vice versa), it can use faster storage (SSD/RAID, SAN), it survives reinstallation of the OS or of PostgreSQL packages, and different mount options and monitoring can be applied.

**Moving the data directory (Debian/Ubuntu, PostgreSQL 17):**

```bash
sudo -u postgres psql -c "SHOW data_directory;"        # /var/lib/postgresql/17/main
sudo systemctl stop postgresql
sudo mkdir -p /data/postgres/17
sudo rsync -av /var/lib/postgresql/17/main /data/postgres/17/
sudo chown -R postgres:postgres /data/postgres
sudo chmod 700 /data/postgres/17/main
# postgresql.conf (/etc/postgresql/17/main/postgresql.conf):
#     data_directory = '/data/postgres/17/main'
sudo systemctl start postgresql
sudo -u postgres psql -c "SHOW data_directory;"        # /data/postgres/17/main
# after verification:  sudo mv /var/lib/postgresql/17/main /var/lib/postgresql/17/main.bak
```

**Using PGDATA (RHEL/Fedora, manual start, Docker):**

```bash
# a new cluster directly in the dedicated location
sudo -u postgres /usr/pgsql-17/bin/initdb -D /data/postgres/17/data
# systemd unit override:  sudo systemctl edit postgresql-17
#   [Service]
#   Environment=PGDATA=/data/postgres/17/data
sudo systemctl daemon-reload && sudo systemctl restart postgresql-17
# manual start
export PGDATA=/data/postgres/17/data && pg_ctl start -l /data/postgres/logfile
# Docker
docker run -d -e POSTGRES_PASSWORD=secret -e PGDATA=/var/lib/postgresql/data/pgdata \
       -v /data/postgres:/var/lib/postgresql/data postgres:17
```

The project's own environment uses exactly this approach: `docker-compose.yml` sets `PGDATA=/data/postgres/pgdata` and stores it on the dedicated Docker volume `pg_data`, so `SHOW data_directory` returns `/data/postgres/pgdata` (see the screenshot). The tablespace directory `/data/pg_tablespaces/archive` lives on a second volume, `pg_tablespaces`.

(The procedure was tested on PostgreSQL 16: after copying the directory and starting the server with `PGDATA=/data/postgres/main`, `SHOW data_directory` returned the new path and all data were available.)

**Tablespaces.** A tablespace is a named directory on the server where PostgreSQL stores the files of the tables and indexes assigned to it (`CREATE TABLESPACE name LOCATION '/path'`). The data directory then contains only a symbolic link in `pg_tblspc`. Tablespaces allow placing hot data (busy tables, indexes) on fast SSDs and cold/archive data on cheap large disks, or spreading I/O over several volumes. Objects are moved with `ALTER TABLE ... SET TABLESPACE` (rewrites the table under an exclusive lock), the default for new objects is set with `default_tablespace`. A tablespace is not a separate backup unit - it is part of the cluster and must be backed up with it. The script creates `archive_space` and moves old check-ins into an archive table stored there.

```sql
SHOW data_directory;
SHOW config_file;

-- Tablespace for cold data on a cheaper, larger volume.
-- The directory must exist, be empty and be owned by the postgres OS user:
--   sudo mkdir -p /data/pg_tablespaces/archive && sudo chown postgres:postgres /data/pg_tablespaces/archive
--   [psql/pgAdmin: run separately - CREATE TABLESPACE is not allowed in a transaction]
CREATE TABLESPACE archive_space LOCATION '/data/pg_tablespaces/archive';

-- archive table for old check-ins, stored in that tablespace
-- (production policy: older than 1 year; the sample data cover only the last
--  30 days, therefore the demo archives visits older than 28 days)
CREATE TABLE bds.check_in_archive (LIKE bds.check_in INCLUDING ALL) TABLESPACE archive_space;

WITH moved AS (
    DELETE FROM bds.check_in
    WHERE checked_in_at < CURRENT_DATE - INTERVAL '28 days'
    RETURNING *
)
INSERT INTO bds.check_in_archive SELECT * FROM moved;

SELECT spcname AS tablespace, pg_tablespace_location(oid) AS location,
       pg_size_pretty(pg_tablespace_size(oid)) AS size
FROM pg_tablespace;

SELECT tablename, COALESCE(tablespace, '(default: pg_default)') AS tablespace
FROM pg_tables
WHERE schemaname = 'bds' AND tablename IN ('check_in', 'check_in_archive');
```

![](screenshots/2-31_1.png)

![](screenshots/2-31_2.png)

![](screenshots/2-31_3.png)

*Screenshot 2-31 - `SHOW data_directory`, the tablespace query and `check_in_archive` in `archive_space`.*

### Requirement 32 - Performance optimisation (PGTune)

**32a** - configuration generated by PGTune for PostgreSQL 17, Linux, Web application, 32 GB RAM, 4 CPUs, 150 connections, HDD (file `config/postgresql_pgtune.conf`):

```text
# =====================================================================
#  BDS Project Assignment 1 - REQ 32: performance configuration
#  Generated with PGTune (https://pgtune.leopard.in.ua/) for:
#
# DB Version: 17
# OS Type: Linux
# DB Type: Web application
# Total Memory (RAM): 32 GB
# CPUs num: 4
# Connections num: 150
# Data Storage: HDD storage
# Total Data Size: 1x - 3x RAM   (PGTune default)
#
#  Use: append to postgresql.conf (or include it with
#       include_if_exists = 'postgresql_pgtune.conf'), or apply the
#       ALTER SYSTEM version below, then restart PostgreSQL
#       ("restart required" parameters).
# =====================================================================

# NOTE (from PGTune)
# shared_buffers is large: reserve Linux huge pages
# (vm.nr_hugepages) to reduce memory used by page tables
# of each connection. Required number of huge pages
# (with these settings, while the server is stopped):
# postgres -D $PGDATA -C shared_memory_size_in_huge_pages
#
# WARNING (may prevent startup)
# wal_compression = lz4 requires PostgreSQL compiled
# with --with-lz4. Check build support:
# SELECT enumvals FROM pg_settings WHERE name = 'wal_compression';

max_connections = 150                # restart required
shared_buffers = 8GB                 # restart required
effective_cache_size = 24GB
maintenance_work_mem = 2GB
wal_buffers = 16MB                   # restart required
random_page_cost = 4
effective_io_concurrency = 2
maintenance_io_concurrency = 2
work_mem = 53MB
jit = off
wal_compression = lz4
autovacuum_work_mem = 1GB
min_wal_size = 1GB
max_wal_size = 4GB                   # needs free disk space
max_worker_processes = 8             # restart required
max_parallel_workers_per_gather = 2
max_parallel_workers = 4
max_parallel_maintenance_workers = 2

# ---------------------------------------------------------------------
#  Same configuration as ALTER SYSTEM commands (run one by one as postgres,
#  values are stored in postgresql.auto.conf):
# ---------------------------------------------------------------------
# ALTER SYSTEM SET max_connections = '150';
# ALTER SYSTEM SET shared_buffers = '8GB';
# ALTER SYSTEM SET effective_cache_size = '24GB';
# ALTER SYSTEM SET maintenance_work_mem = '2GB';
# ALTER SYSTEM SET wal_buffers = '16MB';
# ALTER SYSTEM SET random_page_cost = '4';
# ALTER SYSTEM SET effective_io_concurrency = '2';
# ALTER SYSTEM SET maintenance_io_concurrency = '2';
# ALTER SYSTEM SET work_mem = '53MB';
# ALTER SYSTEM SET jit = 'off';
# ALTER SYSTEM SET wal_compression = 'lz4';
# ALTER SYSTEM SET autovacuum_work_mem = '1GB';
# ALTER SYSTEM SET min_wal_size = '1GB';
# ALTER SYSTEM SET max_wal_size = '4GB';
# ALTER SYSTEM SET max_worker_processes = '8';
# ALTER SYSTEM SET max_parallel_workers_per_gather = '2';
# ALTER SYSTEM SET max_parallel_workers = '4';
# ALTER SYSTEM SET max_parallel_maintenance_workers = '2';
# -- then: sudo systemctl restart postgresql
```

![](screenshots/2-32.png)

*Screenshot 2-32 - PGTune page with the parameters and the generated configuration.*

**32b - explanation of the parameters**

| Parameter | Value | Meaning and impact |
|---|---|---|
| `max_connections` | 150 | maximum number of concurrent sessions; every connection is a process with its own memory, so the value directly limits worst-case RAM usage; a connection pooler (PgBouncer) lets many more clients share them |
| `shared_buffers` | 8GB (25 % RAM) | PostgreSQL's own page cache; larger values keep hot tables and indexes in memory; more than ~25-40 % brings little because the OS cache is used as well (double buffering) |
| `effective_cache_size` | 24GB (75 % RAM) | not an allocation - an estimate for the planner how much data may be cached by PostgreSQL + OS; higher values make index scans look cheaper |
| `maintenance_work_mem` | 2GB | memory for VACUUM, CREATE INDEX, ALTER TABLE ADD FOREIGN KEY; speeds up maintenance; only a few such operations run at once |
| `wal_buffers` | 16MB | memory for WAL records not yet written to disk; 16 MB (one WAL segment) avoids frequent writes under many concurrent commits |
| `random_page_cost` | 4 | planner cost of a random page read relative to a sequential one (1.0); 4 is right for rotating HDDs where seeks are expensive (SSD would be 1.1) |
| `effective_io_concurrency` | 2 | number of concurrent I/O requests the storage can handle (prefetching in bitmap heap scans); a single HDD can serve only a few |
| `maintenance_io_concurrency` | 2 | the same for maintenance operations (VACUUM, ANALYZE) |
| `work_mem` | 53MB | memory per sort/hash operation *per query node*; one query can use it several times, so it is computed as (RAM - shared_buffers) / ((connections + parallel workers) × 3); too low → sorts spill to disk, too high → risk of running out of memory |
| `jit` | off | Just-in-time compilation helps only long analytical queries; for short web queries its compilation time causes latency spikes |
| `wal_compression` | lz4 | full-page images in WAL are compressed with fast LZ4 - less WAL written to the slow HDD and less replication traffic, at a small CPU cost (requires a build with lz4) |
| `autovacuum_work_mem` | 1GB | caps memory of each autovacuum worker so several workers cannot use 3 × 2 GB of `maintenance_work_mem` |
| `min_wal_size` | 1GB | WAL space kept for reuse even when idle - fewer new WAL files under load peaks |
| `max_wal_size` | 4GB | WAL volume that triggers a checkpoint; larger values mean fewer, smoother checkpoints (less I/O on the HDD) but longer crash recovery and more disk space |
| `max_worker_processes` | 8 | total background worker processes (parallel query, logical replication, extensions); kept at the default 8 |
| `max_parallel_workers_per_gather` | 2 | how many workers one query node may use - half of the 4 CPUs, so concurrent web queries still get CPU |
| `max_parallel_workers` | 4 | total parallel query workers = number of CPUs |
| `max_parallel_maintenance_workers` | 2 | parallel workers for CREATE INDEX and VACUUM |

PGTune additionally recommends reserving Linux huge pages (`vm.nr_hugepages`, the number is printed by `postgres -D $PGDATA -C shared_memory_size_in_huge_pages`) because 8 GB of shared buffers would otherwise need large page tables in every backend process. Parameters marked "restart required" take effect only after a server restart. The values are a starting point; they should be verified by monitoring (`pg_stat_statements`, cache hit ratio, temporary files) under real load.


# Appendix: repository

| File | Content |
|---|---|
| `ddl_postgresql.sql`, `dml_postgresql.sql` | Part 1 - schema and data for PostgreSQL |
| `ddl_alternative.sql`, `dml_alternative.sql` | Part 1 - schema and data for MySQL 8 / MariaDB |
| `part2_sql_queries.sql` | Part 2 - requirements 1-23 |
| `part2_security.sql` | Part 2 - requirements 24 - 29a step 1 |
| `part2_security_after_restart.sql` | Part 2 - requirements 29a step 2 - 31 (after a server restart) |
| `docker-compose.yml`, `docker/postgres/Dockerfile`, `docker/pgadmin-servers.json` | local environment: PostgreSQL 17 + pgAudit + pgAdmin 4 (`docker compose up -d --build`) |
| `config/pg_hba.conf`, `config/postgresql_pgtune.conf` | requirements 28 and 32 |
| `diagrams/` | ERD, use-case and system context diagrams (PNG, SVG, DOT source) |
| `docs/` | this document (source and exported version) |
