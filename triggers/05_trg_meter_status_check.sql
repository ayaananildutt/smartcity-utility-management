-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 05_trg_meter_status_check.sql
-- Purpose: Prevent inserting readings for non-operational meters
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_meter_status_check
-- Fires: BEFORE INSERT ON READINGS
-- Purpose: Block new readings from being recorded against meters that are
--          FAULTY or DECOMMISSIONED. Only OPERATIONAL meters should accept
--          new data from IoT devices.
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_meter_status_check
BEFORE INSERT ON READINGS
FOR EACH ROW
DECLARE
    v_meter_status VARCHAR2(20);
    v_meter_serial VARCHAR2(50);
BEGIN
    -- Look up the current status of the meter
    SELECT meter_status, meter_serial
    INTO   v_meter_status, v_meter_serial
    FROM   METERS
    WHERE  meter_id = :NEW.meter_id;

    -- Block readings on non-operational meters
    IF v_meter_status = 'FAULTY' THEN
        RAISE_APPLICATION_ERROR(-20030, 
            'Cannot record reading for FAULTY meter (Serial: ' || v_meter_serial || 
            '). Submit a maintenance request to resolve the issue first.');

    ELSIF v_meter_status = 'DECOMMISSIONED' THEN
        RAISE_APPLICATION_ERROR(-20031, 
            'Cannot record reading for DECOMMISSIONED meter (Serial: ' || v_meter_serial || 
            '). This meter is no longer in service.');
    END IF;

    -- If meter is operational, allow the reading to proceed

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20032, 
            'Meter ID ' || :NEW.meter_id || ' does not exist in the system.');
END;
/

-- ============================================================================
-- TRIGGER: trg_auto_update_timestamp
-- Fires: BEFORE UPDATE ON USERS
-- Purpose: Automatically update the updated_at timestamp whenever a
--          USERS record is modified
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_auto_update_timestamp
BEFORE UPDATE ON USERS
FOR EACH ROW
BEGIN
    :NEW.updated_at := SYSTIMESTAMP;
END;
/

-- ============================================================================
-- TRIGGER: trg_overdue_invoice_check  
-- Fires: BEFORE UPDATE ON INVOICES
-- Purpose: Automatically mark invoices as OVERDUE when the due date has 
--          passed and the invoice is still PENDING
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_overdue_invoice_check
BEFORE UPDATE ON INVOICES
FOR EACH ROW
BEGIN
    -- If someone is updating a PENDING invoice and the due date has passed,
    -- automatically set it to OVERDUE (unless being explicitly set to PAID/CANCELLED)
    IF :OLD.invoice_status = 'PENDING' 
       AND :NEW.invoice_status = 'PENDING'
       AND :OLD.due_date < TRUNC(SYSDATE) THEN
        :NEW.invoice_status := 'OVERDUE';
    END IF;
END;
/
