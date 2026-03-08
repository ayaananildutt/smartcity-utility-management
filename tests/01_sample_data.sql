-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 01_sample_data.sql
-- Purpose: Generate comprehensive test data for all tables
-- Database: Oracle 19c+
-- Run Order: 4 (run after all schema scripts)
-- ============================================================================

SET SERVEROUTPUT ON;

-- ============================================================================
-- SECTION 1: Insert 100 Sample Users
-- Distribution: 70 Residential, 20 Commercial, 10 Industrial
-- Spread across 4 city zones: North, South, East, West
-- ============================================================================

BEGIN
    FOR i IN 1..100 LOOP
        INSERT INTO USERS (full_name, email, ssn, phone, address, city_zone, account_type)
        VALUES (
            -- Realistic name generation
            CASE MOD(i, 10)
                WHEN 0 THEN 'James Anderson'
                WHEN 1 THEN 'Maria Garcia'
                WHEN 2 THEN 'Robert Johnson'
                WHEN 3 THEN 'Sarah Williams'
                WHEN 4 THEN 'Michael Brown'
                WHEN 5 THEN 'Jennifer Davis'
                WHEN 6 THEN 'David Miller'
                WHEN 7 THEN 'Lisa Wilson'
                WHEN 8 THEN 'Thomas Moore'
                ELSE 'Emily Taylor'
            END || ' ' || TO_CHAR(i),
            
            -- Unique email
            'user' || LPAD(i, 3, '0') || '@smartcity.com',
            
            -- SSN in XXX-XX-XXXX format
            LPAD(MOD(i * 7 + 100, 900) + 100, 3, '0') || '-' || 
            LPAD(MOD(i * 3, 90) + 10, 2, '0') || '-' || 
            LPAD(MOD(i * 13 + 1000, 9000) + 1000, 4, '0'),
            
            -- Phone number
            '+1-555-' || LPAD(MOD(i * 17 + 100, 900) + 100, 3, '0') || '-' || 
            LPAD(MOD(i * 23 + 1000, 9000) + 1000, 4, '0'),
            
            -- Address
            (i * 10 + 100) || ' ' ||
            CASE MOD(i, 5)
                WHEN 0 THEN 'Main Street'
                WHEN 1 THEN 'Oak Avenue'
                WHEN 2 THEN 'Park Drive'
                WHEN 3 THEN 'Elm Boulevard'
                ELSE 'Cedar Lane'
            END,
            
            -- City zone distribution (25% each)
            CASE MOD(i, 4)
                WHEN 0 THEN 'North Zone'
                WHEN 1 THEN 'South Zone'
                WHEN 2 THEN 'East Zone'
                ELSE 'West Zone'
            END,
            
            -- Account type distribution: 70% Residential, 20% Commercial, 10% Industrial
            CASE 
                WHEN i <= 70 THEN 'RESIDENTIAL'
                WHEN i <= 90 THEN 'COMMERCIAL'
                ELSE 'INDUSTRIAL'
            END
        );
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Inserted 100 users successfully.');
END;
/

-- ============================================================================
-- SECTION 2: Insert Meters for Each User
-- Each user gets: 1 Water + 1 Electricity meter
-- Every 3rd user also gets a Gas meter
-- Total: ~233 meters
-- ============================================================================

BEGIN
    FOR i IN 1..100 LOOP
        -- Water meter for every user
        INSERT INTO METERS (user_id, meter_serial, utility_type, installation_date,
                           manufacturer, model, location_lat, location_long)
        VALUES (
            i, 
            'WTR-' || LPAD(i, 6, '0'), 
            'WATER', 
            SYSDATE - 365 - MOD(i, 180),
            CASE MOD(i, 3) WHEN 0 THEN 'Siemens' WHEN 1 THEN 'Honeywell' ELSE 'Itron' END,
            'SmartFlow-' || CASE MOD(i, 3) WHEN 0 THEN '3000' WHEN 1 THEN '2500' ELSE '4000' END,
            40.7128 + (MOD(i, 50) * 0.001),   -- Simulated lat
            -74.0060 + (MOD(i, 50) * 0.001)   -- Simulated long
        );

        -- Electricity meter for every user
        INSERT INTO METERS (user_id, meter_serial, utility_type, installation_date,
                           manufacturer, model, location_lat, location_long)
        VALUES (
            i, 
            'ELEC-' || LPAD(i, 6, '0'), 
            'ELECTRICITY', 
            SYSDATE - 365 - MOD(i, 180),
            CASE MOD(i, 3) WHEN 0 THEN 'Landis+Gyr' WHEN 1 THEN 'Schneider' ELSE 'ABB' END,
            'PowerSense-' || CASE MOD(i, 3) WHEN 0 THEN 'X100' WHEN 1 THEN 'PRO' ELSE 'ELITE' END,
            40.7128 + (MOD(i, 50) * 0.001),
            -74.0060 + (MOD(i, 50) * 0.001)
        );

        -- Gas meter for every 3rd user
        IF MOD(i, 3) = 0 THEN
            INSERT INTO METERS (user_id, meter_serial, utility_type, installation_date,
                               manufacturer, model, location_lat, location_long)
            VALUES (
                i, 
                'GAS-' || LPAD(i, 6, '0'), 
                'GAS', 
                SYSDATE - 365 - MOD(i, 180),
                CASE MOD(i, 2) WHEN 0 THEN 'Elster' ELSE 'Sensus' END,
                'GasFlow-' || CASE MOD(i, 2) WHEN 0 THEN '200' ELSE '300' END,
                40.7128 + (MOD(i, 50) * 0.001),
                -74.0060 + (MOD(i, 50) * 0.001)
            );
        END IF;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Inserted meters successfully (approx. 233 meters).');
END;
/

-- ============================================================================
-- SECTION 3: Insert Tiered Billing Rates
-- Rates for each utility type and account type combination
-- ============================================================================

-- Residential Electricity Rates (3 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'RESIDENTIAL', 1, 0, 100, 0.12, SYSDATE - 365, 8);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'RESIDENTIAL', 2, 100, 300, 0.18, SYSDATE - 365, 8);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'RESIDENTIAL', 3, 300, NULL, 0.25, SYSDATE - 365, 8);

-- Commercial Electricity Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'COMMERCIAL', 1, 0, 500, 0.15, SYSDATE - 365, 10);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'COMMERCIAL', 2, 500, NULL, 0.22, SYSDATE - 365, 10);

-- Industrial Electricity Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'INDUSTRIAL', 1, 0, 1000, 0.10, SYSDATE - 365, 12);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('ELECTRICITY', 'INDUSTRIAL', 2, 1000, NULL, 0.16, SYSDATE - 365, 12);

-- Residential Water Rates (3 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'RESIDENTIAL', 1, 0, 50, 0.02, SYSDATE - 365, 5);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'RESIDENTIAL', 2, 50, 150, 0.03, SYSDATE - 365, 5);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'RESIDENTIAL', 3, 150, NULL, 0.045, SYSDATE - 365, 5);

-- Commercial Water Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'COMMERCIAL', 1, 0, 200, 0.025, SYSDATE - 365, 7);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'COMMERCIAL', 2, 200, NULL, 0.04, SYSDATE - 365, 7);

-- Industrial Water Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'INDUSTRIAL', 1, 0, 500, 0.015, SYSDATE - 365, 8);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('WATER', 'INDUSTRIAL', 2, 500, NULL, 0.03, SYSDATE - 365, 8);

-- Residential Gas Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('GAS', 'RESIDENTIAL', 1, 0, 100, 0.08, SYSDATE - 365, 6);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('GAS', 'RESIDENTIAL', 2, 100, NULL, 0.12, SYSDATE - 365, 6);

-- Commercial Gas Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('GAS', 'COMMERCIAL', 1, 0, 300, 0.07, SYSDATE - 365, 8);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('GAS', 'COMMERCIAL', 2, 300, NULL, 0.11, SYSDATE - 365, 8);

-- Industrial Gas Rates (2 tiers)
INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('GAS', 'INDUSTRIAL', 1, 0, 800, 0.05, SYSDATE - 365, 10);

INSERT INTO BILL_RATES (utility_type, account_type, tier_level, min_consumption, max_consumption, rate_per_unit, effective_from, tax_percentage)
VALUES ('GAS', 'INDUSTRIAL', 2, 800, NULL, 0.09, SYSDATE - 365, 10);

COMMIT;

-- ============================================================================
-- SECTION 4: Generate Sample Readings
-- Simulate 6 months of daily readings for all meters
-- Readings increase cumulatively to simulate real meter behavior
-- ============================================================================

DECLARE
    v_meter_id      NUMBER;
    v_utility_type  VARCHAR2(20);
    v_base_value    NUMBER;
    v_daily_usage   NUMBER;
    v_cumulative    NUMBER;
    v_reading_date  TIMESTAMP;
    v_temperature   NUMBER;
BEGIN
    -- Iterate over all operational meters
    FOR meter_rec IN (
        SELECT meter_id, utility_type, user_id
        FROM   METERS
        WHERE  meter_status = 'OPERATIONAL'
        ORDER BY meter_id
    ) LOOP
        v_cumulative := 0;  -- Reset cumulative reading for each meter

        -- Generate daily readings for the last 6 months (180 days)
        FOR day_offset IN 0..179 LOOP
            v_reading_date := CAST(TRUNC(SYSDATE) - 180 + day_offset AS TIMESTAMP) + INTERVAL '8' HOUR;

            -- Simulate daily consumption based on utility type
            CASE meter_rec.utility_type
                WHEN 'ELECTRICITY' THEN
                    -- 5-25 kWh/day for residential, more for commercial/industrial
                    v_daily_usage := 5 + DBMS_RANDOM.VALUE(0, 20) + 
                                     CASE WHEN meter_rec.user_id > 70 THEN 30 ELSE 0 END;
                WHEN 'WATER' THEN
                    -- 1-8 gallons/day
                    v_daily_usage := 1 + DBMS_RANDOM.VALUE(0, 7) +
                                     CASE WHEN meter_rec.user_id > 70 THEN 15 ELSE 0 END;
                WHEN 'GAS' THEN
                    -- 2-10 therms/day
                    v_daily_usage := 2 + DBMS_RANDOM.VALUE(0, 8) +
                                     CASE WHEN meter_rec.user_id > 90 THEN 25 ELSE 0 END;
            END CASE;

            v_cumulative := v_cumulative + v_daily_usage;

            -- Simulate temperature (seasonal variation)
            v_temperature := 60 + 20 * SIN(3.14159 * day_offset / 180) + DBMS_RANDOM.VALUE(-5, 5);

            INSERT INTO READINGS (
                meter_id, reading_date, consumption_value, 
                unit_of_measure, reading_type, temperature
            ) VALUES (
                meter_rec.meter_id,
                v_reading_date,
                ROUND(v_cumulative, 3),
                CASE meter_rec.utility_type
                    WHEN 'ELECTRICITY' THEN 'kWh'
                    WHEN 'WATER' THEN 'GAL'
                    WHEN 'GAS' THEN 'THM'
                END,
                CASE 
                    WHEN MOD(day_offset, 30) = 0 THEN 'MANUAL'  -- Monthly manual check
                    ELSE 'AUTOMATED'
                END,
                ROUND(v_temperature, 2)
            );
        END LOOP;
    END LOOP;
    
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Generated 6 months of daily readings for all meters.');
END;
/

-- ============================================================================
-- SECTION 5: Generate Sample Maintenance Requests
-- ============================================================================

BEGIN
    -- Create some maintenance requests for variety
    FOR i IN 1..20 LOOP
        INSERT INTO MAINTENANCE_REQUESTS (
            meter_id, user_id, request_type, description, 
            priority, status, assigned_technician
        ) VALUES (
            MOD(i * 7, 100) + 1,  -- Spread across meters
            MOD(i * 7, 100) + 1,  -- Corresponding user
            CASE MOD(i, 4)
                WHEN 0 THEN 'Meter Repair'
                WHEN 1 THEN 'Calibration Check'
                WHEN 2 THEN 'Meter Replacement'
                ELSE 'Leak Investigation'
            END,
            'Maintenance request #' || i || ': ' ||
            CASE MOD(i, 4)
                WHEN 0 THEN 'Meter displaying erratic readings that need investigation.'
                WHEN 1 THEN 'Annual calibration check is overdue for this meter.'
                WHEN 2 THEN 'Meter has exceeded its service life and needs replacement.'
                ELSE 'Suspected leak based on abnormal consumption patterns.'
            END,
            CASE MOD(i, 4)
                WHEN 0 THEN 'HIGH'
                WHEN 1 THEN 'LOW'
                WHEN 2 THEN 'MEDIUM'
                ELSE 'CRITICAL'
            END,
            CASE 
                WHEN i <= 10 THEN 'OPEN'
                WHEN i <= 15 THEN 'IN_PROGRESS'
                ELSE 'RESOLVED'
            END,
            CASE MOD(i, 3)
                WHEN 0 THEN 'John Tech'
                WHEN 1 THEN 'Maria Engineer'
                ELSE 'Alex Repair'
            END
        );

        -- Set resolved date for resolved requests
        IF i > 15 THEN
            UPDATE MAINTENANCE_REQUESTS
            SET    resolved_date = created_date + INTERVAL '3' DAY
            WHERE  request_id = i;
        END IF;
    END LOOP;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Generated 20 sample maintenance requests.');
END;
/

DBMS_OUTPUT.PUT_LINE('============================================');
DBMS_OUTPUT.PUT_LINE('Sample data generation complete!');
DBMS_OUTPUT.PUT_LINE('  - 100 users');
DBMS_OUTPUT.PUT_LINE('  - ~233 meters');
DBMS_OUTPUT.PUT_LINE('  - ~42,000 readings (6 months daily)');
DBMS_OUTPUT.PUT_LINE('  - 22 billing rate tiers');
DBMS_OUTPUT.PUT_LINE('  - 20 maintenance requests');
DBMS_OUTPUT.PUT_LINE('============================================');
