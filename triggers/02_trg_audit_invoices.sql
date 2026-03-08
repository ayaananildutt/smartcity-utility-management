-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 02_trg_audit_invoices.sql
-- Purpose: Audit trail trigger for all changes to the INVOICES table
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_audit_invoices
-- Fires: AFTER INSERT OR UPDATE OR DELETE ON INVOICES
-- Purpose: Log all DML operations on the INVOICES table to AUDIT_LOG
--   - INSERT: Records new invoice details
--   - UPDATE: Records old and new status/amount changes
--   - DELETE: Records the deleted invoice details
-- ============================================================================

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
        v_new_values := 'invoice_id=' || :NEW.invoice_id ||
                        ',user_id=' || :NEW.user_id ||
                        ',meter_id=' || :NEW.meter_id ||
                        ',total_amount=' || :NEW.total_amount ||
                        ',status=' || :NEW.invoice_status ||
                        ',period=' || TO_CHAR(:NEW.billing_period_start, 'YYYY-MM-DD') ||
                        ' to ' || TO_CHAR(:NEW.billing_period_end, 'YYYY-MM-DD');

    ELSIF UPDATING THEN
        v_operation := 'UPDATE';
        v_old_values := 'status=' || :OLD.invoice_status ||
                        ',total_amount=' || :OLD.total_amount ||
                        ',payment_date=' || TO_CHAR(:OLD.payment_date, 'YYYY-MM-DD');
        v_new_values := 'status=' || :NEW.invoice_status ||
                        ',total_amount=' || :NEW.total_amount ||
                        ',payment_date=' || TO_CHAR(:NEW.payment_date, 'YYYY-MM-DD');

    ELSIF DELETING THEN
        v_operation := 'DELETE';
        v_old_values := 'invoice_id=' || :OLD.invoice_id ||
                        ',user_id=' || :OLD.user_id ||
                        ',total_amount=' || :OLD.total_amount ||
                        ',status=' || :OLD.invoice_status;
    END IF;

    -- Insert the audit record
    INSERT INTO AUDIT_LOG (
        table_name, operation_type, record_id, old_values, new_values
    ) VALUES (
        'INVOICES',
        v_operation,
        COALESCE(:NEW.invoice_id, :OLD.invoice_id),
        v_old_values,
        v_new_values
    );
END;
/
