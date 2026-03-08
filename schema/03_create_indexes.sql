-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 03_create_indexes.sql
-- Purpose: Create all performance indexes (B-Tree, Bitmap, Function-based)
-- Database: Oracle 19c+
-- Run Order: 3 (run after 02_add_constraints.sql)
-- ============================================================================

-- ============================================================================
-- B-TREE INDEXES
-- Best for: High-cardinality columns, equality and range searches
-- ============================================================================

-- USERS table indexes
-- Email lookups for login and VPD policy resolution
CREATE INDEX idx_users_email ON USERS(email);

-- Zone-based filtering for regional analytics and reporting
CREATE INDEX idx_users_zone ON USERS(city_zone);

-- Account type for billing rate lookups
CREATE INDEX idx_users_account_type ON USERS(account_type);

-- METERS table indexes
-- User-to-meter lookups (frequently joined)
CREATE INDEX idx_meters_user ON METERS(user_id);

-- Composite index for user + utility type (common query pattern)
CREATE INDEX idx_meters_user_utility ON METERS(user_id, utility_type);

-- READINGS table indexes
-- Primary lookup: meter readings by date range (most frequent query)
CREATE INDEX idx_readings_meter_date ON READINGS(meter_id, reading_date) LOCAL;

-- Composite covering index for billing calculations
-- Includes consumption_value to avoid table access for bill generation
CREATE INDEX idx_readings_lookup ON READINGS(meter_id, reading_date, consumption_value) LOCAL;

-- INVOICES table indexes
-- User invoice history lookups
CREATE INDEX idx_invoices_user ON INVOICES(user_id);

-- Billing period range queries for overlap detection
CREATE INDEX idx_invoices_period ON INVOICES(billing_period_start, billing_period_end);

-- Meter-based invoice lookups
CREATE INDEX idx_invoices_meter ON INVOICES(meter_id);

-- Due date index for overdue invoice processing
CREATE INDEX idx_invoices_due_date ON INVOICES(due_date);

-- PAYMENTS table indexes
-- Invoice payment lookups
CREATE INDEX idx_payments_invoice ON PAYMENTS(invoice_id);

-- User payment history
CREATE INDEX idx_payments_user ON PAYMENTS(user_id);

-- BILL_RATES table indexes
-- Rate lookup by effective date (temporal queries)
CREATE INDEX idx_rates_effective ON BILL_RATES(effective_from);

-- Rate lookup by utility and account type
CREATE INDEX idx_rates_utility_account ON BILL_RATES(utility_type, account_type);

-- AUDIT_LOG table indexes
-- Audit trail queries by table and timestamp
CREATE INDEX idx_audit_table ON AUDIT_LOG(table_name, changed_at);

-- Audit trail by record
CREATE INDEX idx_audit_record ON AUDIT_LOG(record_id);

-- MAINTENANCE_REQUESTS table indexes
-- Open requests by priority (for dispatching)
CREATE INDEX idx_maint_status_priority ON MAINTENANCE_REQUESTS(status, priority);

-- Meter maintenance history
CREATE INDEX idx_maint_meter ON MAINTENANCE_REQUESTS(meter_id);

-- ============================================================================
-- BITMAP INDEXES
-- Best for: Low-cardinality columns used in data warehouse / analytical queries
-- Note: Bitmap indexes are ideal for columns with few distinct values
-- and tables that are predominantly read-heavy
-- ============================================================================

-- Utility type filter (only 3 values: WATER, GAS, ELECTRICITY)
CREATE BITMAP INDEX idx_meters_utility_bmp ON METERS(utility_type);

-- Meter operational status (3 values: OPERATIONAL, FAULTY, DECOMMISSIONED)
CREATE BITMAP INDEX idx_meters_status_bmp ON METERS(meter_status);

-- Invoice payment status (4 values: PENDING, PAID, OVERDUE, CANCELLED)
CREATE BITMAP INDEX idx_invoices_status_bmp ON INVOICES(invoice_status);

-- Reading type (3 values: AUTOMATED, MANUAL, ESTIMATED)
CREATE BITMAP INDEX idx_readings_type_bmp ON READINGS(reading_type) LOCAL;

-- Reading quality flag (3 values: VALID, ANOMALY, CORRECTED)
CREATE BITMAP INDEX idx_readings_quality_bmp ON READINGS(quality_flag) LOCAL;

-- Bill rates utility type (for rate table lookups)
CREATE BITMAP INDEX idx_rates_utility_bmp ON BILL_RATES(utility_type);

-- ============================================================================
-- FUNCTION-BASED INDEXES
-- Best for: Queries that use functions/expressions on columns
-- ============================================================================

-- Monthly aggregation queries on READINGS
-- Optimizes: WHERE TRUNC(reading_date, 'MM') = ...
-- and GROUP BY TRUNC(reading_date, 'MM')
CREATE INDEX idx_readings_month ON READINGS(TRUNC(reading_date, 'MM')) LOCAL;

-- Case-insensitive email searches on USERS
CREATE INDEX idx_users_email_upper ON USERS(UPPER(email));

-- Monthly invoice reporting
CREATE INDEX idx_invoices_billing_month ON INVOICES(TRUNC(billing_period_start, 'MM'));

-- ============================================================================
-- END OF INDEX CREATION SCRIPT
-- Next: Run tests/01_sample_data.sql to populate test data
-- ============================================================================
