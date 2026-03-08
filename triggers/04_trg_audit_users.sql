-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 04_trg_audit_users.sql
-- Purpose: Audit trail trigger for all changes to the USERS table
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_audit_users
-- Fires: AFTER INSERT OR UPDATE OR DELETE ON USERS
-- Purpose: Log all DML operations on the USERS table to AUDIT_LOG
--   - Tracks account creation, status changes, balance updates, etc.
-- ============================================================================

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
        v_new_values := 'user_id=' || :NEW.user_id ||
                        ',full_name=' || :NEW.full_name ||
                        ',email=' || :NEW.email ||
                        ',account_type=' || :NEW.account_type ||
                        ',city_zone=' || :NEW.city_zone ||
                        ',status=' || :NEW.status;

    ELSIF UPDATING THEN
        v_operation := 'UPDATE';
        -- Track key field changes
        v_old_values := 'full_name=' || :OLD.full_name ||
                        ',email=' || :OLD.email ||
                        ',status=' || :OLD.status ||
                        ',account_type=' || :OLD.account_type ||
                        ',outstanding_balance=' || :OLD.outstanding_balance ||
                        ',city_zone=' || :OLD.city_zone;
        v_new_values := 'full_name=' || :NEW.full_name ||
                        ',email=' || :NEW.email ||
                        ',status=' || :NEW.status ||
                        ',account_type=' || :NEW.account_type ||
                        ',outstanding_balance=' || :NEW.outstanding_balance ||
                        ',city_zone=' || :NEW.city_zone;

    ELSIF DELETING THEN
        v_operation := 'DELETE';
        v_old_values := 'user_id=' || :OLD.user_id ||
                        ',full_name=' || :OLD.full_name ||
                        ',email=' || :OLD.email ||
                        ',status=' || :OLD.status;
    END IF;

    -- Insert the audit record
    INSERT INTO AUDIT_LOG (
        table_name, operation_type, record_id, old_values, new_values
    ) VALUES (
        'USERS',
        v_operation,
        COALESCE(:NEW.user_id, :OLD.user_id),
        v_old_values,
        v_new_values
    );
END;
/
