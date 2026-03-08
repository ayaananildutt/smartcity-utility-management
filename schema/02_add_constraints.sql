-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 02_add_constraints.sql
-- Purpose: Add additional validation constraints beyond inline definitions
-- Database: Oracle 19c+
-- Run Order: 2 (run after 01_create_tables.sql)
-- ============================================================================

-- ============================================================================
-- USERS TABLE - Additional Constraints
-- ============================================================================

-- Email format validation using REGEXP_LIKE
-- Ensures email follows standard format: local@domain.tld
ALTER TABLE USERS ADD CONSTRAINT chk_email_format
    CHECK (REGEXP_LIKE(email, '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'));

-- SSN format validation (XXX-XX-XXXX pattern)
-- Ensures SSN matches the standard US Social Security Number format
ALTER TABLE USERS ADD CONSTRAINT chk_ssn_format
    CHECK (REGEXP_LIKE(ssn, '^\d{3}-\d{2}-\d{4}$'));

-- Outstanding balance cannot be negative
-- Prevents accounting errors where users have negative balances
ALTER TABLE USERS ADD CONSTRAINT chk_balance_non_negative
    CHECK (outstanding_balance >= 0);

-- Phone number format validation (optional field, but if provided must be valid)
ALTER TABLE USERS ADD CONSTRAINT chk_phone_format
    CHECK (phone IS NULL OR REGEXP_LIKE(phone, '^\+?[0-9\-\(\) ]{7,15}$'));

-- ============================================================================
-- READINGS TABLE - Additional Constraints
-- ============================================================================

-- Prevent duplicate readings for the same meter at the same timestamp
-- Critical for data integrity in high-volume IoT data streams
ALTER TABLE READINGS ADD CONSTRAINT uq_meter_reading_date
    UNIQUE (meter_id, reading_date);

-- ============================================================================
-- INVOICES TABLE - Additional Constraints
-- ============================================================================

-- Due date must be after the invoice generated date
-- Business rule: customers must have time to pay before the due date
ALTER TABLE INVOICES ADD CONSTRAINT chk_due_after_generated
    CHECK (due_date >= TRUNC(generated_date));

-- Consumption total must be non-negative
ALTER TABLE INVOICES ADD CONSTRAINT chk_consumption_non_negative
    CHECK (consumption_total >= 0);

-- Base amount must be non-negative
ALTER TABLE INVOICES ADD CONSTRAINT chk_base_amount_non_negative
    CHECK (base_amount >= 0);

-- Tax amount must be non-negative
ALTER TABLE INVOICES ADD CONSTRAINT chk_tax_amount_non_negative
    CHECK (tax_amount >= 0);

-- ============================================================================
-- PAYMENTS TABLE - Additional Constraints
-- ============================================================================

-- Payment amount must be positive
ALTER TABLE PAYMENTS ADD CONSTRAINT chk_payment_positive
    CHECK (amount_paid > 0);

-- ============================================================================
-- BILL_RATES TABLE - Additional Constraints
-- ============================================================================

-- Rate per unit must be positive
ALTER TABLE BILL_RATES ADD CONSTRAINT chk_rate_positive
    CHECK (rate_per_unit > 0);

-- Min consumption must be non-negative
ALTER TABLE BILL_RATES ADD CONSTRAINT chk_min_consumption_non_negative
    CHECK (min_consumption >= 0);

-- Tax percentage must be between 0 and 100
ALTER TABLE BILL_RATES ADD CONSTRAINT chk_tax_percentage_range
    CHECK (tax_percentage >= 0 AND tax_percentage <= 100);

-- Unique tier per utility/account/effective date combination
-- Prevents duplicate tier definitions for the same rate schedule
ALTER TABLE BILL_RATES ADD CONSTRAINT uq_rate_tier
    UNIQUE (utility_type, account_type, tier_level, effective_from);

-- ============================================================================
-- MAINTENANCE_REQUESTS TABLE - Additional Constraints
-- ============================================================================

-- Resolved date must be after created date
ALTER TABLE MAINTENANCE_REQUESTS ADD CONSTRAINT chk_resolved_after_created
    CHECK (resolved_date IS NULL OR resolved_date >= created_date);

-- ============================================================================
-- METERS TABLE - Additional Constraints
-- ============================================================================

-- Last maintenance date cannot be before installation date
ALTER TABLE METERS ADD CONSTRAINT chk_maintenance_after_install
    CHECK (last_maintenance_date IS NULL OR last_maintenance_date >= installation_date);

-- Latitude must be valid (-90 to 90)
ALTER TABLE METERS ADD CONSTRAINT chk_valid_latitude
    CHECK (location_lat IS NULL OR (location_lat >= -90 AND location_lat <= 90));

-- Longitude must be valid (-180 to 180)
ALTER TABLE METERS ADD CONSTRAINT chk_valid_longitude
    CHECK (location_long IS NULL OR (location_long >= -180 AND location_long <= 180));

-- ============================================================================
-- END OF CONSTRAINTS SCRIPT
-- Next: Run 03_create_indexes.sql to create performance indexes
-- ============================================================================
