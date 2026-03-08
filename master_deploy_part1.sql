-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM - MASTER DEPLOY (PART 1 of 2)
-- Oracle Live SQL Compatible
-- Contents: Tables, Constraints, Indexes, Procedures, Triggers
-- ============================================================================

-- ====================== SECTION 1: CREATE TABLES ===========================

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
COMMENT ON COLUMN USERS.city_zone IS 'Geographic zone within the smart city';
COMMENT ON COLUMN USERS.account_type IS 'Account classification: RESIDENTIAL, COMMERCIAL, or INDUSTRIAL';
COMMENT ON COLUMN USERS.outstanding_balance IS 'Current unpaid balance on the account';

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

-- READINGS: Non-partitioned version for Live SQL compatibility
CREATE TABLE READINGS (
    reading_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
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
    CONSTRAINT chk_positive_consumption CHECK (consumption_value >= 0)
);

COMMENT ON TABLE READINGS IS 'High-volume time-series consumption data from IoT smart meters';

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

-- ====================== SECTION 2: CONSTRAINTS =============================

ALTER TABLE USERS ADD CONSTRAINT chk_email_format
    CHECK (REGEXP_LIKE(email, '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'));

ALTER TABLE USERS ADD CONSTRAINT chk_ssn_format
    CHECK (REGEXP_LIKE(ssn, '^\d{3}-\d{2}-\d{4}$'));

ALTER TABLE USERS ADD CONSTRAINT chk_balance_non_negative
    CHECK (outstanding_balance >= 0);

ALTER TABLE USERS ADD CONSTRAINT chk_phone_format
    CHECK (phone IS NULL OR REGEXP_LIKE(phone, '^\+?[0-9\-\(\) ]{7,15}$'));

ALTER TABLE READINGS ADD CONSTRAINT uq_meter_reading_date
    UNIQUE (meter_id, reading_date);

ALTER TABLE INVOICES ADD CONSTRAINT chk_due_after_generated
    CHECK (due_date >= TRUNC(generated_date));

ALTER TABLE INVOICES ADD CONSTRAINT chk_consumption_non_negative
    CHECK (consumption_total >= 0);

ALTER TABLE INVOICES ADD CONSTRAINT chk_base_amount_non_negative
    CHECK (base_amount >= 0);

ALTER TABLE INVOICES ADD CONSTRAINT chk_tax_amount_non_negative
    CHECK (tax_amount >= 0);

ALTER TABLE PAYMENTS ADD CONSTRAINT chk_payment_positive
    CHECK (amount_paid > 0);

ALTER TABLE BILL_RATES ADD CONSTRAINT chk_rate_positive
    CHECK (rate_per_unit > 0);

ALTER TABLE BILL_RATES ADD CONSTRAINT chk_min_consumption_non_negative
    CHECK (min_consumption >= 0);

ALTER TABLE BILL_RATES ADD CONSTRAINT chk_tax_percentage_range
    CHECK (tax_percentage >= 0 AND tax_percentage <= 100);

ALTER TABLE BILL_RATES ADD CONSTRAINT uq_rate_tier
    UNIQUE (utility_type, account_type, tier_level, effective_from);

ALTER TABLE MAINTENANCE_REQUESTS ADD CONSTRAINT chk_resolved_after_created
    CHECK (resolved_date IS NULL OR resolved_date >= created_date);

ALTER TABLE METERS ADD CONSTRAINT chk_maintenance_after_install
    CHECK (last_maintenance_date IS NULL OR last_maintenance_date >= installation_date);

ALTER TABLE METERS ADD CONSTRAINT chk_valid_latitude
    CHECK (location_lat IS NULL OR (location_lat >= -90 AND location_lat <= 90));

ALTER TABLE METERS ADD CONSTRAINT chk_valid_longitude
    CHECK (location_long IS NULL OR (location_long >= -180 AND location_long <= 180));

-- ====================== SECTION 3: INDEXES =================================

CREATE INDEX idx_users_email ON USERS(email);
CREATE INDEX idx_users_zone ON USERS(city_zone);
CREATE INDEX idx_users_account_type ON USERS(account_type);
CREATE INDEX idx_meters_user ON METERS(user_id);
CREATE INDEX idx_meters_user_utility ON METERS(user_id, utility_type);
CREATE INDEX idx_readings_meter_date ON READINGS(meter_id, reading_date);
CREATE INDEX idx_readings_lookup ON READINGS(meter_id, reading_date, consumption_value);
CREATE INDEX idx_invoices_user ON INVOICES(user_id);
CREATE INDEX idx_invoices_period ON INVOICES(billing_period_start, billing_period_end);
CREATE INDEX idx_invoices_meter ON INVOICES(meter_id);
CREATE INDEX idx_invoices_due_date ON INVOICES(due_date);
CREATE INDEX idx_payments_invoice ON PAYMENTS(invoice_id);
CREATE INDEX idx_payments_user ON PAYMENTS(user_id);
CREATE INDEX idx_rates_effective ON BILL_RATES(effective_from);
CREATE INDEX idx_rates_utility_account ON BILL_RATES(utility_type, account_type);
CREATE INDEX idx_audit_table ON AUDIT_LOG(table_name, changed_at);
CREATE INDEX idx_audit_record ON AUDIT_LOG(record_id);
CREATE INDEX idx_maint_status_priority ON MAINTENANCE_REQUESTS(status, priority);
CREATE INDEX idx_maint_meter ON MAINTENANCE_REQUESTS(meter_id);
CREATE INDEX idx_meters_utility ON METERS(utility_type);
CREATE INDEX idx_meters_status ON METERS(meter_status);
CREATE INDEX idx_invoices_status ON INVOICES(invoice_status);
CREATE INDEX idx_readings_type ON READINGS(reading_type);
CREATE INDEX idx_readings_quality ON READINGS(quality_flag);
CREATE INDEX idx_readings_month ON READINGS(TRUNC(reading_date, 'MM'));
CREATE INDEX idx_users_email_upper ON USERS(UPPER(email));
CREATE INDEX idx_invoices_billing_month ON INVOICES(TRUNC(billing_period_start, 'MM'));

-- ====================== SECTION 4: PROCEDURES ==============================

CREATE OR REPLACE PROCEDURE generate_monthly_bill(
    p_meter_id      IN NUMBER,
    p_billing_month IN DATE
) AS
    v_user_id               NUMBER;
    v_utility_type          VARCHAR2(20);
    v_account_type          VARCHAR2(20);
    v_current_reading       NUMBER;
    v_previous_reading      NUMBER;
    v_consumption           NUMBER;
    v_base_amount           NUMBER := 0;
    v_tax_amount            NUMBER := 0;
    v_total_amount          NUMBER := 0;
    v_remaining_consumption NUMBER;
    v_tier_consumption      NUMBER;
    v_billing_start         DATE;
    v_billing_end           DATE;
    v_rate_count            NUMBER;

    CURSOR rate_cursor IS
        SELECT tier_level, min_consumption, max_consumption, 
               rate_per_unit, tax_percentage
        FROM BILL_RATES
        WHERE utility_type = v_utility_type
          AND account_type = v_account_type
          AND p_billing_month BETWEEN effective_from 
              AND NVL(effective_to, TO_DATE('9999-12-31', 'YYYY-MM-DD'))
        ORDER BY tier_level;

BEGIN
    v_billing_start := TRUNC(p_billing_month, 'MM');
    v_billing_end   := LAST_DAY(p_billing_month);

    SELECT m.user_id, m.utility_type, u.account_type
    INTO   v_user_id, v_utility_type, v_account_type
    FROM   METERS m
    JOIN   USERS u ON m.user_id = u.user_id
    WHERE  m.meter_id = p_meter_id
      AND  m.meter_status = 'OPERATIONAL';

    SELECT COUNT(*) INTO v_rate_count
    FROM   BILL_RATES
    WHERE  utility_type = v_utility_type
      AND  account_type = v_account_type
      AND  p_billing_month BETWEEN effective_from 
           AND NVL(effective_to, TO_DATE('9999-12-31', 'YYYY-MM-DD'));

    IF v_rate_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 
            'No active rate schedule found for ' || v_utility_type || 
            ' / ' || v_account_type);
    END IF;

    SELECT MAX(consumption_value) INTO v_current_reading
    FROM   READINGS
    WHERE  meter_id = p_meter_id
      AND  reading_date >= v_billing_start
      AND  reading_date < ADD_MONTHS(v_billing_start, 1);

    SELECT MAX(consumption_value) INTO v_previous_reading
    FROM   READINGS
    WHERE  meter_id = p_meter_id
      AND  reading_date < v_billing_start;

    IF v_current_reading IS NULL THEN
        RAISE_APPLICATION_ERROR(-20003, 
            'No readings found for meter ' || p_meter_id || 
            ' in ' || TO_CHAR(v_billing_start, 'YYYY-MM'));
    END IF;

    v_consumption := v_current_reading - NVL(v_previous_reading, 0);
    v_remaining_consumption := v_consumption;

    FOR rate_rec IN rate_cursor LOOP
        IF v_remaining_consumption > 0 THEN
            IF rate_rec.max_consumption IS NULL THEN
                v_tier_consumption := v_remaining_consumption;
            ELSE
                v_tier_consumption := LEAST(
                    v_remaining_consumption,
                    rate_rec.max_consumption - rate_rec.min_consumption
                );
            END IF;
            v_base_amount := v_base_amount + (v_tier_consumption * rate_rec.rate_per_unit);
            v_tax_amount  := v_tax_amount + (v_tier_consumption * rate_rec.rate_per_unit * rate_rec.tax_percentage / 100);
            v_remaining_consumption := v_remaining_consumption - v_tier_consumption;
        END IF;
    END LOOP;

    v_base_amount  := ROUND(v_base_amount, 2);
    v_tax_amount   := ROUND(v_tax_amount, 2);
    v_total_amount := v_base_amount + v_tax_amount;

    INSERT INTO INVOICES (
        user_id, meter_id, billing_period_start, billing_period_end,
        consumption_total, base_amount, tax_amount, total_amount, due_date
    ) VALUES (
        v_user_id, p_meter_id, v_billing_start, v_billing_end,
        v_consumption, v_base_amount, v_tax_amount, v_total_amount,
        ADD_MONTHS(v_billing_end, 1) + 15
    );

    UPDATE USERS
    SET    outstanding_balance = outstanding_balance + v_total_amount,
           updated_at = SYSTIMESTAMP
    WHERE  user_id = v_user_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Invoice Generated: Meter=' || p_meter_id || ' Total=$' || v_total_amount);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Meter ID ' || p_meter_id || ' not found or not operational');
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20002, 'Error generating bill: ' || SQLERRM);
END;
/

CREATE OR REPLACE PROCEDURE process_payment(
    p_invoice_id    IN NUMBER,
    p_user_id       IN NUMBER,
    p_amount        IN NUMBER,
    p_method        IN VARCHAR2,
    p_trans_ref     IN VARCHAR2 DEFAULT NULL
) AS
    v_invoice_total     NUMBER;
    v_invoice_status    VARCHAR2(20);
    v_invoice_user      NUMBER;
    v_amount_already_paid NUMBER;
    v_remaining_balance NUMBER;
BEGIN
    IF p_method NOT IN ('CREDIT_CARD', 'BANK_TRANSFER', 'CASH', 'CHECK') THEN
        RAISE_APPLICATION_ERROR(-20012, 'Invalid payment method: ' || p_method);
    END IF;
    IF p_amount <= 0 THEN
        RAISE_APPLICATION_ERROR(-20013, 'Payment amount must be positive.');
    END IF;

    BEGIN
        SELECT total_amount, invoice_status, user_id
        INTO   v_invoice_total, v_invoice_status, v_invoice_user
        FROM   INVOICES WHERE invoice_id = p_invoice_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010, 'Invoice ID ' || p_invoice_id || ' not found.');
    END;

    IF v_invoice_user != p_user_id THEN
        RAISE_APPLICATION_ERROR(-20010, 'Invoice does not belong to user ' || p_user_id);
    END IF;
    IF v_invoice_status IN ('PAID', 'CANCELLED') THEN
        RAISE_APPLICATION_ERROR(-20010, 'Invoice is already ' || v_invoice_status);
    END IF;

    SELECT NVL(SUM(amount_paid), 0) INTO v_amount_already_paid
    FROM   PAYMENTS WHERE invoice_id = p_invoice_id;
    v_remaining_balance := v_invoice_total - v_amount_already_paid;

    IF p_amount > v_remaining_balance THEN
        RAISE_APPLICATION_ERROR(-20011, 'Payment exceeds remaining balance ($' || v_remaining_balance || ').');
    END IF;

    INSERT INTO PAYMENTS (invoice_id, user_id, amount_paid, payment_method, transaction_ref)
    VALUES (p_invoice_id, p_user_id, p_amount, p_method, p_trans_ref);

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Payment Processed: Invoice=' || p_invoice_id || ' Amount=$' || p_amount);

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        IF SQLCODE BETWEEN -20013 AND -20010 THEN RAISE;
        ELSE RAISE_APPLICATION_ERROR(-20013, 'Error processing payment: ' || SQLERRM);
        END IF;
END;
/

CREATE OR REPLACE PROCEDURE check_consumption_anomalies(
    p_days_lookback IN NUMBER DEFAULT 30,
    p_z_threshold   IN NUMBER DEFAULT 3
) AS
    v_anomaly_count NUMBER := 0;

    CURSOR anomaly_cursor IS
        WITH consumption_stats AS (
            SELECT r.reading_id, r.meter_id, r.reading_date, r.consumption_value, r.quality_flag,
                AVG(r.consumption_value) OVER (PARTITION BY r.meter_id ORDER BY r.reading_date ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING) AS historical_avg,
                STDDEV(r.consumption_value) OVER (PARTITION BY r.meter_id ORDER BY r.reading_date ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING) AS historical_stddev
            FROM READINGS r
        )
        SELECT cs.reading_id, cs.meter_id, m.meter_serial, u.full_name, cs.reading_date,
               cs.consumption_value, cs.historical_avg, cs.historical_stddev,
               ROUND((cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0), 2) AS z_score
        FROM consumption_stats cs
        JOIN METERS m ON cs.meter_id = m.meter_id
        JOIN USERS u ON m.user_id = u.user_id
        WHERE cs.reading_date >= SYSDATE - p_days_lookback
          AND cs.historical_avg IS NOT NULL AND cs.historical_stddev > 0
          AND ABS((cs.consumption_value - cs.historical_avg) / cs.historical_stddev) > p_z_threshold
          AND cs.quality_flag = 'VALID'
        ORDER BY ABS((cs.consumption_value - cs.historical_avg) / cs.historical_stddev) DESC;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Anomaly Detection Report ===');
    FOR anomaly_rec IN anomaly_cursor LOOP
        v_anomaly_count := v_anomaly_count + 1;
        UPDATE READINGS SET quality_flag = 'ANOMALY'
        WHERE reading_id = anomaly_rec.reading_id;
        DBMS_OUTPUT.PUT_LINE('ALERT: Meter=' || anomaly_rec.meter_serial || ' Z=' || anomaly_rec.z_score);
        IF ABS(anomaly_rec.z_score) > 5 THEN
            INSERT INTO MAINTENANCE_REQUESTS (meter_id, user_id, request_type, description, priority, status)
            SELECT anomaly_rec.meter_id, u.user_id, 'ANOMALY_INVESTIGATION',
                'Auto: Z-Score=' || anomaly_rec.z_score, 'HIGH', 'OPEN'
            FROM USERS u JOIN METERS m ON u.user_id = m.user_id
            WHERE m.meter_id = anomaly_rec.meter_id AND ROWNUM = 1;
        END IF;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Total Anomalies: ' || v_anomaly_count);
EXCEPTION
    WHEN OTHERS THEN ROLLBACK; RAISE_APPLICATION_ERROR(-20020, 'Anomaly detection failed: ' || SQLERRM);
END;
/

-- ====================== SECTION 5: TRIGGERS ================================

CREATE OR REPLACE TRIGGER trg_update_balance
AFTER INSERT ON PAYMENTS
FOR EACH ROW
DECLARE
    v_total_paid    NUMBER;
    v_invoice_total NUMBER;
BEGIN
    UPDATE USERS
    SET    outstanding_balance = outstanding_balance - :NEW.amount_paid,
           updated_at = SYSTIMESTAMP
    WHERE  user_id = :NEW.user_id;

    SELECT NVL(SUM(amount_paid), 0) INTO v_total_paid
    FROM   PAYMENTS WHERE invoice_id = :NEW.invoice_id;

    SELECT total_amount INTO v_invoice_total
    FROM   INVOICES WHERE invoice_id = :NEW.invoice_id;

    IF v_total_paid >= v_invoice_total THEN
        UPDATE INVOICES
        SET    invoice_status = 'PAID',
               payment_date = CAST(:NEW.payment_date AS DATE)
        WHERE  invoice_id = :NEW.invoice_id;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_invoices
AFTER INSERT OR UPDATE OR DELETE ON INVOICES
FOR EACH ROW
DECLARE
    v_operation  VARCHAR2(10);
    v_old_values CLOB;
    v_new_values CLOB;
BEGIN
    IF INSERTING THEN
        v_operation := 'INSERT';
        v_new_values := 'invoice_id=' || :NEW.invoice_id || ',user_id=' || :NEW.user_id ||
                        ',total_amount=' || :NEW.total_amount || ',status=' || :NEW.invoice_status;
    ELSIF UPDATING THEN
        v_operation := 'UPDATE';
        v_old_values := 'status=' || :OLD.invoice_status || ',total=' || :OLD.total_amount;
        v_new_values := 'status=' || :NEW.invoice_status || ',total=' || :NEW.total_amount;
    ELSIF DELETING THEN
        v_operation := 'DELETE';
        v_old_values := 'invoice_id=' || :OLD.invoice_id || ',total=' || :OLD.total_amount;
    END IF;
    INSERT INTO AUDIT_LOG (table_name, operation_type, record_id, old_values, new_values)
    VALUES ('INVOICES', v_operation, COALESCE(:NEW.invoice_id, :OLD.invoice_id), v_old_values, v_new_values);
END;
/

CREATE OR REPLACE TRIGGER trg_check_billing_overlap
BEFORE INSERT OR UPDATE ON INVOICES
FOR EACH ROW
DECLARE
    v_overlap_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_overlap_count
    FROM   INVOICES
    WHERE  meter_id = :NEW.meter_id
      AND  invoice_id != NVL(:NEW.invoice_id, -1)
      AND  invoice_status != 'CANCELLED'
      AND  ((:NEW.billing_period_start BETWEEN billing_period_start AND billing_period_end)
        OR  (:NEW.billing_period_end BETWEEN billing_period_start AND billing_period_end)
        OR  (billing_period_start BETWEEN :NEW.billing_period_start AND :NEW.billing_period_end));
    IF v_overlap_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 
            'Billing period overlap detected for meter ' || :NEW.meter_id);
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OR DELETE ON USERS
FOR EACH ROW
DECLARE
    v_operation  VARCHAR2(10);
    v_old_values CLOB;
    v_new_values CLOB;
BEGIN
    IF INSERTING THEN
        v_operation := 'INSERT';
        v_new_values := 'user_id=' || :NEW.user_id || ',name=' || :NEW.full_name || ',email=' || :NEW.email;
    ELSIF UPDATING THEN
        v_operation := 'UPDATE';
        v_old_values := 'status=' || :OLD.status || ',balance=' || :OLD.outstanding_balance;
        v_new_values := 'status=' || :NEW.status || ',balance=' || :NEW.outstanding_balance;
    ELSIF DELETING THEN
        v_operation := 'DELETE';
        v_old_values := 'user_id=' || :OLD.user_id || ',name=' || :OLD.full_name;
    END IF;
    INSERT INTO AUDIT_LOG (table_name, operation_type, record_id, old_values, new_values)
    VALUES ('USERS', v_operation, COALESCE(:NEW.user_id, :OLD.user_id), v_old_values, v_new_values);
END;
/

CREATE OR REPLACE TRIGGER trg_meter_status_check
BEFORE INSERT ON READINGS
FOR EACH ROW
DECLARE
    v_meter_status VARCHAR2(20);
    v_meter_serial VARCHAR2(50);
BEGIN
    SELECT meter_status, meter_serial INTO v_meter_status, v_meter_serial
    FROM   METERS WHERE meter_id = :NEW.meter_id;
    IF v_meter_status = 'FAULTY' THEN
        RAISE_APPLICATION_ERROR(-20030, 'Cannot record reading for FAULTY meter: ' || v_meter_serial);
    ELSIF v_meter_status = 'DECOMMISSIONED' THEN
        RAISE_APPLICATION_ERROR(-20031, 'Cannot record reading for DECOMMISSIONED meter: ' || v_meter_serial);
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20032, 'Meter ID ' || :NEW.meter_id || ' does not exist.');
END;
/

CREATE OR REPLACE TRIGGER trg_auto_update_timestamp
BEFORE UPDATE ON USERS
FOR EACH ROW
BEGIN
    :NEW.updated_at := SYSTIMESTAMP;
END;
/

CREATE OR REPLACE TRIGGER trg_overdue_invoice_check
BEFORE UPDATE ON INVOICES
FOR EACH ROW
BEGIN
    IF :OLD.invoice_status = 'PENDING' 
       AND :NEW.invoice_status = 'PENDING'
       AND :OLD.due_date < TRUNC(SYSDATE) THEN
        :NEW.invoice_status := 'OVERDUE';
    END IF;
END;
/

-- ============================================================================
-- END OF PART 1 - Run master_deploy_part2.sql next
-- ============================================================================
