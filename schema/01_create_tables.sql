-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 01_create_tables.sql
-- Purpose: Create all 8 core and supporting tables with inline constraints
-- Database: Oracle 19c+
-- Run Order: 1 (run this first)
-- ============================================================================

-- ============================================================================
-- TABLE 1: USERS
-- Purpose: Store resident and business account information
-- ============================================================================
CREATE TABLE USERS (
    user_id             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name           VARCHAR2(100) NOT NULL,
    email               VARCHAR2(100) UNIQUE NOT NULL,
    ssn                 VARCHAR2(11) UNIQUE NOT NULL,
    phone               VARCHAR2(15),
    address             VARCHAR2(200),
    city_zone           VARCHAR2(50) NOT NULL,
    account_type        VARCHAR2(20) CHECK (account_type IN ('RESIDENTIAL', 'COMMERCIAL', 'INDUSTRIAL')),
    outstanding_balance NUMBER(10,2) DEFAULT 0,
    registration_date   DATE DEFAULT SYSDATE,
    status              VARCHAR2(20) DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'SUSPENDED', 'CLOSED')),
    created_at          TIMESTAMP DEFAULT SYSTIMESTAMP,
    updated_at          TIMESTAMP DEFAULT SYSTIMESTAMP
);

COMMENT ON TABLE USERS IS 'Store resident and business account information for the smart city utility system';
COMMENT ON COLUMN USERS.city_zone IS 'Geographic zone within the smart city (e.g., North Zone, South Zone)';
COMMENT ON COLUMN USERS.account_type IS 'Account classification: RESIDENTIAL, COMMERCIAL, or INDUSTRIAL';
COMMENT ON COLUMN USERS.outstanding_balance IS 'Current unpaid balance on the account';
COMMENT ON COLUMN USERS.status IS 'Account lifecycle status: ACTIVE, SUSPENDED, or CLOSED';

-- ============================================================================
-- TABLE 2: METERS
-- Purpose: Physical smart meter hardware registry
-- ============================================================================
CREATE TABLE METERS (
    meter_id            NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id             NUMBER NOT NULL,
    meter_serial        VARCHAR2(50) UNIQUE NOT NULL,
    utility_type        VARCHAR2(20) NOT NULL CHECK (utility_type IN ('WATER', 'GAS', 'ELECTRICITY')),
    installation_date   DATE NOT NULL,
    last_maintenance_date DATE,
    meter_status        VARCHAR2(20) DEFAULT 'OPERATIONAL' 
                        CHECK (meter_status IN ('OPERATIONAL', 'FAULTY', 'DECOMMISSIONED')),
    location_lat        NUMBER(10,7),
    location_long       NUMBER(10,7),
    manufacturer        VARCHAR2(50),
    model               VARCHAR2(50),
    CONSTRAINT fk_meter_user FOREIGN KEY (user_id) REFERENCES USERS(user_id) ON DELETE CASCADE
);

COMMENT ON TABLE METERS IS 'Physical smart meter hardware registry tracking IoT devices';
COMMENT ON COLUMN METERS.meter_serial IS 'Unique serial number of the physical meter device';
COMMENT ON COLUMN METERS.utility_type IS 'Type of utility measured: WATER, GAS, or ELECTRICITY';
COMMENT ON COLUMN METERS.meter_status IS 'Operational state of the meter hardware';
COMMENT ON COLUMN METERS.location_lat IS 'GPS latitude coordinate of meter installation';
COMMENT ON COLUMN METERS.location_long IS 'GPS longitude coordinate of meter installation';

-- ============================================================================
-- TABLE 3: READINGS
-- Purpose: High-volume time-series consumption data
-- Note: Partitioned by reading_date with monthly interval for performance
-- ============================================================================
CREATE TABLE READINGS (
    reading_id          NUMBER GENERATED ALWAYS AS IDENTITY,
    meter_id            NUMBER NOT NULL,
    reading_date        TIMESTAMP NOT NULL,
    consumption_value   NUMBER(12,3) NOT NULL,
    unit_of_measure     VARCHAR2(10) NOT NULL,
    reading_type        VARCHAR2(20) DEFAULT 'AUTOMATED' 
                        CHECK (reading_type IN ('AUTOMATED', 'MANUAL', 'ESTIMATED')),
    temperature         NUMBER(5,2),
    quality_flag        VARCHAR2(20) DEFAULT 'VALID' 
                        CHECK (quality_flag IN ('VALID', 'ANOMALY', 'CORRECTED')),
    CONSTRAINT fk_reading_meter FOREIGN KEY (meter_id) REFERENCES METERS(meter_id),
    CONSTRAINT chk_positive_consumption CHECK (consumption_value >= 0),
    PRIMARY KEY (reading_id, reading_date)
) PARTITION BY RANGE (reading_date) INTERVAL (NUMTOYMINTERVAL(1, 'MONTH'))
(
    PARTITION readings_initial VALUES LESS THAN (TO_DATE('2024-01-01', 'YYYY-MM-DD'))
);

COMMENT ON TABLE READINGS IS 'High-volume time-series consumption data from IoT smart meters (partitioned monthly)';
COMMENT ON COLUMN READINGS.consumption_value IS 'Cumulative meter reading value at the time of recording';
COMMENT ON COLUMN READINGS.reading_type IS 'How the reading was captured: AUTOMATED (IoT), MANUAL, or ESTIMATED';
COMMENT ON COLUMN READINGS.temperature IS 'Environmental temperature at time of reading for correlation analysis';
COMMENT ON COLUMN READINGS.quality_flag IS 'Data quality indicator: VALID, ANOMALY (detected spike), or CORRECTED';

-- ============================================================================
-- TABLE 4: BILL_RATES
-- Purpose: Dynamic pricing tiers with temporal validity
-- Supports multi-level rate structures per utility type and account type
-- ============================================================================
CREATE TABLE BILL_RATES (
    rate_id             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    utility_type        VARCHAR2(20) NOT NULL CHECK (utility_type IN ('WATER', 'GAS', 'ELECTRICITY')),
    account_type        VARCHAR2(20) CHECK (account_type IN ('RESIDENTIAL', 'COMMERCIAL', 'INDUSTRIAL')),
    tier_level          NUMBER NOT NULL,
    min_consumption     NUMBER(10,2) NOT NULL,
    max_consumption     NUMBER(10,2),
    rate_per_unit       NUMBER(8,4) NOT NULL,
    effective_from      DATE NOT NULL,
    effective_to        DATE,
    tax_percentage      NUMBER(5,2) DEFAULT 0,
    CONSTRAINT chk_tier_order CHECK (max_consumption IS NULL OR max_consumption > min_consumption),
    CONSTRAINT chk_date_range CHECK (effective_to IS NULL OR effective_to > effective_from)
);

COMMENT ON TABLE BILL_RATES IS 'Dynamic tiered pricing structure with temporal validity for billing calculations';
COMMENT ON COLUMN BILL_RATES.tier_level IS 'Pricing tier level (1=lowest consumption tier, higher=more expensive)';
COMMENT ON COLUMN BILL_RATES.min_consumption IS 'Lower bound of the consumption range for this tier';
COMMENT ON COLUMN BILL_RATES.max_consumption IS 'Upper bound (NULL means unlimited for highest tier)';
COMMENT ON COLUMN BILL_RATES.rate_per_unit IS 'Price charged per unit of consumption in this tier';
COMMENT ON COLUMN BILL_RATES.effective_from IS 'Start date of this rate schedule validity';
COMMENT ON COLUMN BILL_RATES.effective_to IS 'End date of this rate schedule (NULL means currently active)';
COMMENT ON COLUMN BILL_RATES.tax_percentage IS 'Tax rate applied to this tier as a percentage';

-- ============================================================================
-- TABLE 5: INVOICES
-- Purpose: Calculated bills with payment tracking
-- ============================================================================
CREATE TABLE INVOICES (
    invoice_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id             NUMBER NOT NULL,
    meter_id            NUMBER NOT NULL,
    billing_period_start DATE NOT NULL,
    billing_period_end  DATE NOT NULL,
    consumption_total   NUMBER(12,3) NOT NULL,
    base_amount         NUMBER(10,2) NOT NULL,
    tax_amount          NUMBER(10,2) NOT NULL,
    total_amount        NUMBER(10,2) NOT NULL,
    invoice_status      VARCHAR2(20) DEFAULT 'PENDING' 
                        CHECK (invoice_status IN ('PENDING', 'PAID', 'OVERDUE', 'CANCELLED')),
    generated_date      TIMESTAMP DEFAULT SYSTIMESTAMP,
    due_date            DATE NOT NULL,
    payment_date        DATE,
    CONSTRAINT fk_invoice_user FOREIGN KEY (user_id) REFERENCES USERS(user_id),
    CONSTRAINT fk_invoice_meter FOREIGN KEY (meter_id) REFERENCES METERS(meter_id),
    CONSTRAINT chk_billing_period CHECK (billing_period_end > billing_period_start),
    CONSTRAINT chk_amounts CHECK (total_amount = base_amount + tax_amount)
);

COMMENT ON TABLE INVOICES IS 'Calculated utility bills with tiered pricing and payment tracking';
COMMENT ON COLUMN INVOICES.consumption_total IS 'Total consumption units for the billing period';
COMMENT ON COLUMN INVOICES.base_amount IS 'Bill amount before tax (calculated from tiered rates)';
COMMENT ON COLUMN INVOICES.tax_amount IS 'Total tax amount based on tier-specific tax percentages';
COMMENT ON COLUMN INVOICES.total_amount IS 'Final bill amount (base_amount + tax_amount)';
COMMENT ON COLUMN INVOICES.invoice_status IS 'PENDING, PAID, OVERDUE, or CANCELLED';

-- ============================================================================
-- TABLE 6: PAYMENTS
-- Purpose: Track payment transactions against invoices
-- ============================================================================
CREATE TABLE PAYMENTS (
    payment_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    invoice_id          NUMBER NOT NULL,
    user_id             NUMBER NOT NULL,
    amount_paid         NUMBER(10,2) NOT NULL,
    payment_date        TIMESTAMP DEFAULT SYSTIMESTAMP,
    payment_method      VARCHAR2(20) 
                        CHECK (payment_method IN ('CREDIT_CARD', 'BANK_TRANSFER', 'CASH', 'CHECK')),
    transaction_ref     VARCHAR2(100),
    CONSTRAINT fk_payment_invoice FOREIGN KEY (invoice_id) REFERENCES INVOICES(invoice_id),
    CONSTRAINT fk_payment_user FOREIGN KEY (user_id) REFERENCES USERS(user_id)
);

COMMENT ON TABLE PAYMENTS IS 'Payment transactions linked to invoices for tracking collections';
COMMENT ON COLUMN PAYMENTS.payment_method IS 'CREDIT_CARD, BANK_TRANSFER, CASH, or CHECK';
COMMENT ON COLUMN PAYMENTS.transaction_ref IS 'External transaction reference number from payment gateway';

-- ============================================================================
-- TABLE 7: AUDIT_LOG
-- Purpose: System-wide change tracking for compliance and debugging
-- ============================================================================
CREATE TABLE AUDIT_LOG (
    audit_id            NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name          VARCHAR2(50) NOT NULL,
    operation_type      VARCHAR2(10) CHECK (operation_type IN ('INSERT', 'UPDATE', 'DELETE')),
    record_id           NUMBER,
    old_values          CLOB,
    new_values          CLOB,
    changed_by          VARCHAR2(50) DEFAULT USER,
    changed_at          TIMESTAMP DEFAULT SYSTIMESTAMP
);

COMMENT ON TABLE AUDIT_LOG IS 'System-wide audit trail for change tracking across all tables';
COMMENT ON COLUMN AUDIT_LOG.table_name IS 'Name of the table where the change occurred';
COMMENT ON COLUMN AUDIT_LOG.operation_type IS 'DML operation type: INSERT, UPDATE, or DELETE';
COMMENT ON COLUMN AUDIT_LOG.old_values IS 'Serialized previous values of changed columns';
COMMENT ON COLUMN AUDIT_LOG.new_values IS 'Serialized new values of changed columns';
COMMENT ON COLUMN AUDIT_LOG.changed_by IS 'Database user who performed the change';

-- ============================================================================
-- TABLE 8: MAINTENANCE_REQUESTS
-- Purpose: Infrastructure service tracking for meter maintenance
-- ============================================================================
CREATE TABLE MAINTENANCE_REQUESTS (
    request_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    meter_id            NUMBER NOT NULL,
    user_id             NUMBER NOT NULL,
    request_type        VARCHAR2(50) NOT NULL,
    description         VARCHAR2(500),
    priority            VARCHAR2(20) DEFAULT 'MEDIUM' 
                        CHECK (priority IN ('LOW', 'MEDIUM', 'HIGH', 'CRITICAL')),
    status              VARCHAR2(20) DEFAULT 'OPEN' 
                        CHECK (status IN ('OPEN', 'IN_PROGRESS', 'RESOLVED', 'CANCELLED')),
    created_date        TIMESTAMP DEFAULT SYSTIMESTAMP,
    resolved_date       TIMESTAMP,
    assigned_technician VARCHAR2(100),
    CONSTRAINT fk_maint_meter FOREIGN KEY (meter_id) REFERENCES METERS(meter_id),
    CONSTRAINT fk_maint_user FOREIGN KEY (user_id) REFERENCES USERS(user_id)
);

COMMENT ON TABLE MAINTENANCE_REQUESTS IS 'Service requests for meter maintenance and infrastructure issues';
COMMENT ON COLUMN MAINTENANCE_REQUESTS.request_type IS 'Category of maintenance needed (e.g., Repair, Replacement, Inspection)';
COMMENT ON COLUMN MAINTENANCE_REQUESTS.priority IS 'Urgency level: LOW, MEDIUM, HIGH, or CRITICAL';
COMMENT ON COLUMN MAINTENANCE_REQUESTS.status IS 'Current workflow state: OPEN, IN_PROGRESS, RESOLVED, CANCELLED';
COMMENT ON COLUMN MAINTENANCE_REQUESTS.assigned_technician IS 'Name of the technician assigned to handle the request';

-- ============================================================================
-- END OF TABLE CREATION SCRIPT
-- Next: Run 02_add_constraints.sql to add additional validation constraints
-- ============================================================================
