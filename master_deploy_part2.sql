-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM - MASTER DEPLOY (PART 2 of 2)
-- Oracle Live SQL Compatible
-- Contents: Views, VPD Policy Functions, Sample Data, Test Suite
-- ============================================================================

-- ====================== SECTION 6: VIEWS ===================================

CREATE OR REPLACE VIEW v_consumption_analysis AS
SELECT 
    r.meter_id, u.user_id, u.full_name, u.city_zone, u.account_type,
    m.utility_type, m.meter_serial, r.reading_date, r.consumption_value,
    AVG(r.consumption_value) OVER (
        PARTITION BY u.city_zone, m.utility_type
        ORDER BY r.reading_date ROWS BETWEEN 30 PRECEDING AND CURRENT ROW
    ) AS zone_30day_avg,
    AVG(r.consumption_value) OVER (
        PARTITION BY r.meter_id
        ORDER BY r.reading_date ROWS BETWEEN 30 PRECEDING AND CURRENT ROW
    ) AS user_30day_avg,
    RANK() OVER (
        PARTITION BY u.city_zone, m.utility_type ORDER BY r.consumption_value DESC
    ) AS zone_consumption_rank,
    PERCENT_RANK() OVER (
        PARTITION BY u.city_zone, m.utility_type ORDER BY r.consumption_value
    ) AS zone_percentile,
    CASE 
        WHEN r.consumption_value > AVG(r.consumption_value) OVER (
            PARTITION BY u.city_zone, m.utility_type) * 1.5 THEN 'HIGH'
        WHEN r.consumption_value < AVG(r.consumption_value) OVER (
            PARTITION BY u.city_zone, m.utility_type) * 0.5 THEN 'LOW'
        ELSE 'NORMAL'
    END AS usage_category,
    r.consumption_value - LAG(r.consumption_value) OVER (
        PARTITION BY r.meter_id ORDER BY r.reading_date
    ) AS reading_change,
    r.quality_flag
FROM   READINGS r
JOIN   METERS m ON r.meter_id = m.meter_id
JOIN   USERS u ON m.user_id = u.user_id
WHERE  r.reading_date >= ADD_MONTHS(SYSDATE, -3);

CREATE OR REPLACE VIEW v_user_dashboard AS
SELECT 
    u.user_id, u.full_name, u.email, u.city_zone, u.account_type,
    u.outstanding_balance, u.status,
    (SELECT COUNT(*) FROM METERS m WHERE m.user_id = u.user_id AND m.meter_status = 'OPERATIONAL') AS active_meters,
    (SELECT MAX(r.reading_date) FROM READINGS r JOIN METERS m ON r.meter_id = m.meter_id WHERE m.user_id = u.user_id) AS last_reading_date,
    (SELECT COUNT(*) FROM INVOICES i WHERE i.user_id = u.user_id AND i.invoice_status = 'PENDING') AS pending_invoices,
    (SELECT COUNT(*) FROM INVOICES i WHERE i.user_id = u.user_id AND i.invoice_status = 'OVERDUE') AS overdue_invoices,
    (SELECT NVL(SUM(p.amount_paid), 0) FROM PAYMENTS p WHERE p.user_id = u.user_id AND p.payment_date >= ADD_MONTHS(SYSTIMESTAMP, -12)) AS total_paid_12m,
    (SELECT COUNT(*) FROM MAINTENANCE_REQUESTS mr WHERE mr.user_id = u.user_id AND mr.status IN ('OPEN', 'IN_PROGRESS')) AS open_maintenance_requests
FROM USERS u WHERE u.status = 'ACTIVE';

CREATE OR REPLACE VIEW v_revenue_by_zone_utility AS
SELECT 
    TRUNC(i.billing_period_start, 'MM') AS billing_month,
    u.city_zone, m.utility_type, u.account_type,
    COUNT(DISTINCT i.invoice_id) AS total_invoices,
    COUNT(DISTINCT i.user_id) AS unique_customers,
    SUM(i.consumption_total) AS total_consumption,
    SUM(i.base_amount) AS gross_revenue,
    SUM(i.tax_amount) AS tax_collected,
    SUM(i.total_amount) AS total_revenue,
    AVG(i.total_amount) AS avg_bill_amount,
    MIN(i.total_amount) AS min_bill_amount,
    MAX(i.total_amount) AS max_bill_amount,
    RATIO_TO_REPORT(SUM(i.total_amount)) OVER (PARTITION BY TRUNC(i.billing_period_start, 'MM')) * 100 AS pct_of_monthly_revenue
FROM   INVOICES i
JOIN   METERS m ON i.meter_id = m.meter_id
JOIN   USERS u ON i.user_id = u.user_id
WHERE  i.invoice_status != 'CANCELLED'
GROUP BY TRUNC(i.billing_period_start, 'MM'), u.city_zone, m.utility_type, u.account_type;

CREATE OR REPLACE VIEW v_collection_efficiency AS
SELECT
    TRUNC(i.billing_period_start, 'MM') AS billing_month,
    m.utility_type, u.city_zone,
    COUNT(i.invoice_id) AS total_invoices,
    SUM(i.total_amount) AS total_billed,
    SUM(CASE WHEN i.invoice_status = 'PAID' THEN i.total_amount ELSE 0 END) AS total_collected,
    SUM(CASE WHEN i.invoice_status = 'OVERDUE' THEN i.total_amount ELSE 0 END) AS total_overdue,
    SUM(CASE WHEN i.invoice_status = 'PENDING' THEN i.total_amount ELSE 0 END) AS total_pending,
    ROUND(SUM(CASE WHEN i.invoice_status = 'PAID' THEN i.total_amount ELSE 0 END) /
        NULLIF(SUM(i.total_amount), 0) * 100, 2) AS collection_rate_pct
FROM   INVOICES i
JOIN   METERS m ON i.meter_id = m.meter_id
JOIN   USERS u ON i.user_id = u.user_id
WHERE  i.invoice_status != 'CANCELLED'
GROUP BY TRUNC(i.billing_period_start, 'MM'), m.utility_type, u.city_zone;

CREATE OR REPLACE VIEW v_consumption_anomalies AS
WITH consumption_stats AS (
    SELECT r.reading_id, r.meter_id, r.reading_date, r.consumption_value, r.quality_flag,
        AVG(r.consumption_value) OVER (PARTITION BY r.meter_id ORDER BY r.reading_date ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING) AS historical_avg,
        STDDEV(r.consumption_value) OVER (PARTITION BY r.meter_id ORDER BY r.reading_date ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING) AS historical_stddev,
        COUNT(r.consumption_value) OVER (PARTITION BY r.meter_id ORDER BY r.reading_date ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING) AS historical_count
    FROM READINGS r
)
SELECT cs.reading_id, cs.meter_id, m.meter_serial, u.user_id, u.full_name, u.email,
    u.city_zone, m.utility_type, cs.reading_date, cs.consumption_value,
    ROUND(cs.historical_avg, 2) AS historical_avg,
    ROUND(cs.historical_stddev, 2) AS historical_stddev,
    cs.historical_count,
    ROUND((cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0), 2) AS z_score,
    CASE 
        WHEN ABS((cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0)) > 5 THEN 'CRITICAL'
        WHEN ABS((cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0)) > 4 THEN 'HIGH'
        WHEN ABS((cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0)) > 3 THEN 'MEDIUM'
        ELSE 'NORMAL'
    END AS anomaly_severity,
    CASE 
        WHEN (cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0) > 3 THEN 'SPIKE'
        WHEN (cs.consumption_value - cs.historical_avg) / NULLIF(cs.historical_stddev, 0) < -3 THEN 'DROP'
        ELSE 'NORMAL'
    END AS anomaly_direction,
    cs.quality_flag
FROM consumption_stats cs
JOIN METERS m ON cs.meter_id = m.meter_id
JOIN USERS u ON m.user_id = u.user_id
WHERE cs.historical_count >= 10
  AND cs.historical_stddev IS NOT NULL AND cs.historical_stddev > 0
  AND ABS((cs.consumption_value - cs.historical_avg) / cs.historical_stddev) > 3;

CREATE OR REPLACE VIEW v_meter_health_report AS
SELECT
    m.meter_id, m.meter_serial, m.utility_type, m.meter_status,
    m.installation_date, m.last_maintenance_date,
    u.full_name AS owner_name, u.city_zone,
    TRUNC(SYSDATE) - NVL(m.last_maintenance_date, m.installation_date) AS days_since_maintenance,
    (SELECT COUNT(*) FROM READINGS r WHERE r.meter_id = m.meter_id) AS total_readings,
    (SELECT MAX(r.reading_date) FROM READINGS r WHERE r.meter_id = m.meter_id) AS last_reading_date,
    (SELECT COUNT(*) FROM READINGS r WHERE r.meter_id = m.meter_id AND r.quality_flag = 'ANOMALY' AND r.reading_date >= SYSDATE - 30) AS anomalies_last_30days,
    (SELECT COUNT(*) FROM MAINTENANCE_REQUESTS mr WHERE mr.meter_id = m.meter_id AND mr.status IN ('OPEN', 'IN_PROGRESS')) AS open_requests,
    CASE
        WHEN m.meter_status = 'DECOMMISSIONED' THEN 0
        WHEN m.meter_status = 'FAULTY' THEN 1
        ELSE 10
    END AS health_score
FROM METERS m JOIN USERS u ON m.user_id = u.user_id;

-- ====================== SECTION 7: VPD POLICY FUNCTIONS ====================
-- (Functions only - DBMS_RLS calls require DBA privileges, not on Live SQL)

CREATE OR REPLACE FUNCTION user_invoice_policy(
    schema_name IN VARCHAR2, table_name IN VARCHAR2
) RETURN VARCHAR2 AS
    v_user_context VARCHAR2(100);
BEGIN
    v_user_context := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user_context IN ('ADMIN', 'SYS', 'SYSTEM') THEN RETURN ''; END IF;
    RETURN 'user_id = (SELECT user_id FROM USERS WHERE email = SYS_CONTEXT(''USERENV'', ''SESSION_USER''))';
END;
/

CREATE OR REPLACE FUNCTION user_payment_policy(
    schema_name IN VARCHAR2, table_name IN VARCHAR2
) RETURN VARCHAR2 AS
    v_user_context VARCHAR2(100);
BEGIN
    v_user_context := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user_context IN ('ADMIN', 'SYS', 'SYSTEM') THEN RETURN ''; END IF;
    RETURN 'user_id = (SELECT user_id FROM USERS WHERE email = SYS_CONTEXT(''USERENV'', ''SESSION_USER''))';
END;
/

CREATE OR REPLACE FUNCTION user_meter_policy(
    schema_name IN VARCHAR2, table_name IN VARCHAR2
) RETURN VARCHAR2 AS
    v_user_context VARCHAR2(100);
BEGIN
    v_user_context := SYS_CONTEXT('USERENV', 'SESSION_USER');
    IF v_user_context IN ('ADMIN', 'SYS', 'SYSTEM') THEN RETURN ''; END IF;
    RETURN 'user_id = (SELECT user_id FROM USERS WHERE email = SYS_CONTEXT(''USERENV'', ''SESSION_USER''))';
END;
/

-- ====================== SECTION 8: SAMPLE DATA =============================

-- 8.1: Insert 100 Users
BEGIN
    FOR i IN 1..100 LOOP
        INSERT INTO USERS (full_name, email, ssn, phone, address, city_zone, account_type)
        VALUES (
            CASE MOD(i, 10)
                WHEN 0 THEN 'James Anderson' WHEN 1 THEN 'Maria Garcia'
                WHEN 2 THEN 'Robert Johnson' WHEN 3 THEN 'Sarah Williams'
                WHEN 4 THEN 'Michael Brown'  WHEN 5 THEN 'Jennifer Davis'
                WHEN 6 THEN 'David Miller'   WHEN 7 THEN 'Lisa Wilson'
                WHEN 8 THEN 'Thomas Moore'   ELSE 'Emily Taylor'
            END || ' ' || TO_CHAR(i),
            'user' || LPAD(i, 3, '0') || '@smartcity.com',
            LPAD(MOD(i * 7 + 100, 900) + 100, 3, '0') || '-' || 
            LPAD(MOD(i * 3, 90) + 10, 2, '0') || '-' || 
            LPAD(MOD(i * 13 + 1000, 9000) + 1000, 4, '0'),
            '+1-555-' || LPAD(MOD(i * 17 + 100, 900) + 100, 3, '0') || '-' || 
            LPAD(MOD(i * 23 + 1000, 9000) + 1000, 4, '0'),
            (i * 10 + 100) || ' ' ||
            CASE MOD(i, 5) WHEN 0 THEN 'Main Street' WHEN 1 THEN 'Oak Avenue'
                WHEN 2 THEN 'Park Drive' WHEN 3 THEN 'Elm Boulevard' ELSE 'Cedar Lane' END,
            CASE MOD(i, 4) WHEN 0 THEN 'North Zone' WHEN 1 THEN 'South Zone'
                WHEN 2 THEN 'East Zone' ELSE 'West Zone' END,
            CASE WHEN i <= 70 THEN 'RESIDENTIAL' WHEN i <= 90 THEN 'COMMERCIAL' ELSE 'INDUSTRIAL' END
        );
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Inserted 100 users.');
END;
/

-- 8.2: Insert Meters
BEGIN
    FOR i IN 1..100 LOOP
        INSERT INTO METERS (user_id, meter_serial, utility_type, installation_date,
                           manufacturer, model, location_lat, location_long)
        VALUES (i, 'WTR-' || LPAD(i, 6, '0'), 'WATER', SYSDATE - 365 - MOD(i, 180),
            CASE MOD(i, 3) WHEN 0 THEN 'Siemens' WHEN 1 THEN 'Honeywell' ELSE 'Itron' END,
            'SmartFlow-' || CASE MOD(i, 3) WHEN 0 THEN '3000' WHEN 1 THEN '2500' ELSE '4000' END,
            40.7128 + (MOD(i, 50) * 0.001), -74.0060 + (MOD(i, 50) * 0.001));

        INSERT INTO METERS (user_id, meter_serial, utility_type, installation_date,
                           manufacturer, model, location_lat, location_long)
        VALUES (i, 'ELEC-' || LPAD(i, 6, '0'), 'ELECTRICITY', SYSDATE - 365 - MOD(i, 180),
            CASE MOD(i, 3) WHEN 0 THEN 'Landis+Gyr' WHEN 1 THEN 'Schneider' ELSE 'ABB' END,
            'PowerSense-' || CASE MOD(i, 3) WHEN 0 THEN 'X100' WHEN 1 THEN 'PRO' ELSE 'ELITE' END,
            40.7128 + (MOD(i, 50) * 0.001), -74.0060 + (MOD(i, 50) * 0.001));

        IF MOD(i, 3) = 0 THEN
            INSERT INTO METERS (user_id, meter_serial, utility_type, installation_date,
                               manufacturer, model, location_lat, location_long)
            VALUES (i, 'GAS-' || LPAD(i, 6, '0'), 'GAS', SYSDATE - 365 - MOD(i, 180),
                CASE MOD(i, 2) WHEN 0 THEN 'Elster' ELSE 'Sensus' END,
                'GasFlow-' || CASE MOD(i, 2) WHEN 0 THEN '200' ELSE '300' END,
                40.7128 + (MOD(i, 50) * 0.001), -74.0060 + (MOD(i, 50) * 0.001));
        END IF;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Inserted ~233 meters.');
END;
/

-- 8.3: Billing Rates
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'RESIDENTIAL', 1, 0, 100, 0.12, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'RESIDENTIAL', 2, 100, 300, 0.18, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'RESIDENTIAL', 3, 300, NULL, 0.25, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'COMMERCIAL', 1, 0, 500, 0.15, SYSDATE - 365, 10);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'COMMERCIAL', 2, 500, NULL, 0.22, SYSDATE - 365, 10);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'INDUSTRIAL', 1, 0, 1000, 0.10, SYSDATE - 365, 12);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('ELECTRICITY', 'INDUSTRIAL', 2, 1000, NULL, 0.16, SYSDATE - 365, 12);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'RESIDENTIAL', 1, 0, 50, 0.02, SYSDATE - 365, 5);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'RESIDENTIAL', 2, 50, 150, 0.03, SYSDATE - 365, 5);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'RESIDENTIAL', 3, 150, NULL, 0.045, SYSDATE - 365, 5);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'COMMERCIAL', 1, 0, 200, 0.025, SYSDATE - 365, 7);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'COMMERCIAL', 2, 200, NULL, 0.04, SYSDATE - 365, 7);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'INDUSTRIAL', 1, 0, 500, 0.015, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('WATER', 'INDUSTRIAL', 2, 500, NULL, 0.03, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('GAS', 'RESIDENTIAL', 1, 0, 100, 0.08, SYSDATE - 365, 6);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('GAS', 'RESIDENTIAL', 2, 100, NULL, 0.12, SYSDATE - 365, 6);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('GAS', 'COMMERCIAL', 1, 0, 300, 0.07, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('GAS', 'COMMERCIAL', 2, 300, NULL, 0.11, SYSDATE - 365, 8);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('GAS', 'INDUSTRIAL', 1, 0, 800, 0.05, SYSDATE - 365, 10);
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage) VALUES ('GAS', 'INDUSTRIAL', 2, 800, NULL, 0.09, SYSDATE - 365, 10);
COMMIT;

-- 8.4: Generate Readings (deterministic - no DBMS_RANDOM for Live SQL)
DECLARE
    v_cumulative    NUMBER;
    v_daily_usage   NUMBER;
    v_reading_date  TIMESTAMP;
    v_temperature   NUMBER;
    v_seed          NUMBER;
BEGIN
    FOR meter_rec IN (
        SELECT meter_id, utility_type, user_id
        FROM   METERS WHERE meter_status = 'OPERATIONAL' ORDER BY meter_id
    ) LOOP
        v_cumulative := 0;
        FOR day_offset IN 0..179 LOOP
            v_reading_date := CAST(TRUNC(SYSDATE) - 180 + day_offset AS TIMESTAMP) + INTERVAL '8' HOUR;
            v_seed := MOD(meter_rec.meter_id * 31 + day_offset * 17, 100);
            CASE meter_rec.utility_type
                WHEN 'ELECTRICITY' THEN
                    v_daily_usage := 5 + (v_seed / 5) + CASE WHEN meter_rec.user_id > 70 THEN 30 ELSE 0 END;
                WHEN 'WATER' THEN
                    v_daily_usage := 1 + (v_seed / 14) + CASE WHEN meter_rec.user_id > 70 THEN 15 ELSE 0 END;
                WHEN 'GAS' THEN
                    v_daily_usage := 2 + (v_seed / 12) + CASE WHEN meter_rec.user_id > 90 THEN 25 ELSE 0 END;
            END CASE;
            v_cumulative := v_cumulative + v_daily_usage;
            v_temperature := 60 + 20 * SIN(3.14159 * day_offset / 180) + MOD(v_seed, 10) - 5;
            INSERT INTO READINGS (meter_id, reading_date, consumption_value, unit_of_measure, reading_type, temperature)
            VALUES (meter_rec.meter_id, v_reading_date, ROUND(v_cumulative, 3),
                CASE meter_rec.utility_type WHEN 'ELECTRICITY' THEN 'kWh' WHEN 'WATER' THEN 'GAL' WHEN 'GAS' THEN 'THM' END,
                CASE WHEN MOD(day_offset, 30) = 0 THEN 'MANUAL' ELSE 'AUTOMATED' END,
                ROUND(v_temperature, 2));
        END LOOP;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Generated 6 months of daily readings.');
END;
/

-- 8.5: Maintenance Requests
BEGIN
    FOR i IN 1..20 LOOP
        INSERT INTO MAINTENANCE_REQUESTS (meter_id, user_id, request_type, description, priority, status, assigned_technician)
        VALUES (MOD(i * 7, 100) + 1, MOD(i * 7, 100) + 1,
            CASE MOD(i, 4) WHEN 0 THEN 'Meter Repair' WHEN 1 THEN 'Calibration Check' WHEN 2 THEN 'Meter Replacement' ELSE 'Leak Investigation' END,
            'Maintenance request #' || i,
            CASE MOD(i, 4) WHEN 0 THEN 'HIGH' WHEN 1 THEN 'LOW' WHEN 2 THEN 'MEDIUM' ELSE 'CRITICAL' END,
            CASE WHEN i <= 10 THEN 'OPEN' WHEN i <= 15 THEN 'IN_PROGRESS' ELSE 'RESOLVED' END,
            CASE MOD(i, 3) WHEN 0 THEN 'John Tech' WHEN 1 THEN 'Maria Engineer' ELSE 'Alex Repair' END);
        IF i > 15 THEN
            UPDATE MAINTENANCE_REQUESTS SET resolved_date = created_date + INTERVAL '3' DAY WHERE request_id = i;
        END IF;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Generated 20 maintenance requests.');
END;
/

-- ====================== SECTION 9: TEST SUITE ==============================

-- TEST 1: Table Data Verification
DECLARE v_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 1: Table Structure & Data ===');
    SELECT COUNT(*) INTO v_count FROM USERS;   DBMS_OUTPUT.PUT_LINE('USERS:       ' || v_count);
    SELECT COUNT(*) INTO v_count FROM METERS;  DBMS_OUTPUT.PUT_LINE('METERS:      ' || v_count);
    SELECT COUNT(*) INTO v_count FROM READINGS;DBMS_OUTPUT.PUT_LINE('READINGS:    ' || v_count);
    SELECT COUNT(*) INTO v_count FROM BILL_RATES; DBMS_OUTPUT.PUT_LINE('BILL_RATES:  ' || v_count);
    DBMS_OUTPUT.PUT_LINE('>> TEST 1: PASSED');
END;
/

-- TEST 2: Bill Generation
DECLARE
    v_before NUMBER; v_after NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 2: Bill Generation ===');
    SELECT COUNT(*) INTO v_before FROM INVOICES;
    generate_monthly_bill(p_meter_id => 1, p_billing_month => ADD_MONTHS(SYSDATE, -1));
    SELECT COUNT(*) INTO v_after FROM INVOICES;
    IF v_after = v_before + 1 THEN DBMS_OUTPUT.PUT_LINE('>> TEST 2: PASSED');
    ELSE DBMS_OUTPUT.PUT_LINE('>> TEST 2: FAILED'); END IF;
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('>> TEST 2: ERROR - ' || SQLERRM);
END;
/

-- TEST 3: Overlap Prevention
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 3: Billing Overlap Prevention ===');
    BEGIN
        INSERT INTO INVOICES (user_id, meter_id, billing_period_start, billing_period_end,
            consumption_total, base_amount, tax_amount, total_amount, due_date)
        VALUES (1, 1, TRUNC(ADD_MONTHS(SYSDATE, -1), 'MM'), LAST_DAY(ADD_MONTHS(SYSDATE, -1)),
            100, 15.00, 1.20, 16.20, SYSDATE + 15);
        DBMS_OUTPUT.PUT_LINE('>> TEST 3: FAILED');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = -20003 THEN DBMS_OUTPUT.PUT_LINE('>> TEST 3: PASSED - Overlap blocked');
        ELSE DBMS_OUTPUT.PUT_LINE('>> TEST 3: FAILED - ' || SQLERRM); END IF;
    END;
END;
/

-- TEST 4: Audit Trail
DECLARE v_cnt NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 4: Audit Trail ===');
    SELECT COUNT(*) INTO v_cnt FROM AUDIT_LOG WHERE table_name = 'INVOICES' AND operation_type = 'INSERT';
    IF v_cnt > 0 THEN DBMS_OUTPUT.PUT_LINE('>> TEST 4: PASSED - ' || v_cnt || ' audit records');
    ELSE DBMS_OUTPUT.PUT_LINE('>> TEST 4: FAILED'); END IF;
END;
/

-- TEST 5: Payment Processing
DECLARE
    v_bal_before NUMBER; v_bal_after NUMBER;
    v_inv_id NUMBER; v_inv_total NUMBER; v_inv_status VARCHAR2(20);
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 5: Payment Processing ===');
    SELECT outstanding_balance INTO v_bal_before FROM USERS WHERE user_id = 1;
    SELECT invoice_id, total_amount INTO v_inv_id, v_inv_total
    FROM INVOICES WHERE user_id = 1 AND invoice_status = 'PENDING' FETCH FIRST 1 ROW ONLY;
    process_payment(p_invoice_id => v_inv_id, p_user_id => 1, p_amount => v_inv_total,
        p_method => 'CREDIT_CARD', p_trans_ref => 'TXN-TEST-001');
    SELECT outstanding_balance INTO v_bal_after FROM USERS WHERE user_id = 1;
    SELECT invoice_status INTO v_inv_status FROM INVOICES WHERE invoice_id = v_inv_id;
    IF v_bal_after < v_bal_before AND v_inv_status = 'PAID' THEN DBMS_OUTPUT.PUT_LINE('>> TEST 5: PASSED');
    ELSE DBMS_OUTPUT.PUT_LINE('>> TEST 5: FAILED'); END IF;
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('>> TEST 5: ERROR - ' || SQLERRM);
END;
/

-- TEST 6: Email Constraint
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 6: Email Format Constraint ===');
    BEGIN
        INSERT INTO USERS (full_name, email, ssn, city_zone, account_type)
        VALUES ('Test', 'invalid-email', '999-99-9999', 'North Zone', 'RESIDENTIAL');
        DBMS_OUTPUT.PUT_LINE('>> TEST 6: FAILED'); ROLLBACK;
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('>> TEST 6: PASSED - Invalid email rejected');
    END;
END;
/

-- TEST 7: SSN Constraint
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 7: SSN Format Constraint ===');
    BEGIN
        INSERT INTO USERS (full_name, email, ssn, city_zone, account_type)
        VALUES ('Test', 'valid@email.com', '12345', 'North Zone', 'RESIDENTIAL');
        DBMS_OUTPUT.PUT_LINE('>> TEST 7: FAILED'); ROLLBACK;
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('>> TEST 7: PASSED - Invalid SSN rejected');
    END;
END;
/

-- TEST 8: Meter Status Check
DECLARE v_test_meter NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 8: Meter Status Check ===');
    SELECT meter_id INTO v_test_meter FROM METERS WHERE ROWNUM = 1;
    UPDATE METERS SET meter_status = 'FAULTY' WHERE meter_id = v_test_meter;
    BEGIN
        INSERT INTO READINGS (meter_id, reading_date, consumption_value, unit_of_measure)
        VALUES (v_test_meter, SYSTIMESTAMP + INTERVAL '1' DAY, 999, 'kWh');
        DBMS_OUTPUT.PUT_LINE('>> TEST 8: FAILED');
    EXCEPTION WHEN OTHERS THEN
        IF SQLCODE = -20030 THEN DBMS_OUTPUT.PUT_LINE('>> TEST 8: PASSED');
        ELSE DBMS_OUTPUT.PUT_LINE('>> TEST 8: FAILED - ' || SQLERRM); END IF;
    END;
    UPDATE METERS SET meter_status = 'OPERATIONAL' WHERE meter_id = v_test_meter;
    COMMIT;
END;
/

-- TEST 9: View Queries
DECLARE v_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 9: Analytical Views ===');
    SELECT COUNT(*) INTO v_count FROM v_consumption_analysis WHERE ROWNUM <= 100;
    DBMS_OUTPUT.PUT_LINE('v_consumption_analysis: ' || v_count || ' rows');
    SELECT COUNT(*) INTO v_count FROM v_user_dashboard;
    DBMS_OUTPUT.PUT_LINE('v_user_dashboard:       ' || v_count || ' rows');
    SELECT COUNT(*) INTO v_count FROM v_meter_health_report;
    DBMS_OUTPUT.PUT_LINE('v_meter_health_report:  ' || v_count || ' rows');
    DBMS_OUTPUT.PUT_LINE('>> TEST 9: PASSED');
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('>> TEST 9: ERROR - ' || SQLERRM);
END;
/

-- TEST 10: Negative Balance
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 10: Negative Balance Constraint ===');
    BEGIN
        UPDATE USERS SET outstanding_balance = -100 WHERE user_id = 1;
        DBMS_OUTPUT.PUT_LINE('>> TEST 10: FAILED'); ROLLBACK;
    EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('>> TEST 10: PASSED');
    END;
END;
/

-- TEST 11: Index Verification
DECLARE v_idx NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 11: Index Verification ===');
    SELECT COUNT(*) INTO v_idx FROM USER_INDEXES
    WHERE table_name IN ('USERS','METERS','READINGS','INVOICES','PAYMENTS','BILL_RATES','AUDIT_LOG','MAINTENANCE_REQUESTS');
    DBMS_OUTPUT.PUT_LINE('Total indexes: ' || v_idx);
    IF v_idx >= 20 THEN DBMS_OUTPUT.PUT_LINE('>> TEST 11: PASSED');
    ELSE DBMS_OUTPUT.PUT_LINE('>> TEST 11: WARNING - Expected 20+'); END IF;
END;
/

-- FINAL SUMMARY
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('ALL TESTS COMPLETE');
    DBMS_OUTPUT.PUT_LINE('Smart City Utility Management System');
    DBMS_OUTPUT.PUT_LINE('============================================');
END;
/
