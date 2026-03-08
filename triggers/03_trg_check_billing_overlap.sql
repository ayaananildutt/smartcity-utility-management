-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 03_trg_check_billing_overlap.sql
-- Purpose: Prevent overlapping billing periods for the same meter
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_check_billing_overlap
-- Fires: BEFORE INSERT OR UPDATE ON INVOICES
-- Purpose: Enforce business rule that no two invoices for the same meter
--          can have overlapping billing periods. This prevents double-billing.
--
-- Overlap Logic: Two periods [A_start, A_end] and [B_start, B_end] overlap if:
--   A_start <= B_end AND A_end >= B_start
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_check_billing_overlap
BEFORE INSERT OR UPDATE ON INVOICES
FOR EACH ROW
DECLARE
    v_overlap_count NUMBER;
BEGIN
    -- Check for any existing invoice with an overlapping billing period
    -- for the same meter, excluding the current record (for updates)
    SELECT COUNT(*)
    INTO   v_overlap_count
    FROM   INVOICES
    WHERE  meter_id = :NEW.meter_id
      AND  invoice_id != NVL(:NEW.invoice_id, -1)
      AND  invoice_status != 'CANCELLED'  -- Cancelled invoices don't count
      AND  (
          -- New period start falls within an existing period
          (:NEW.billing_period_start BETWEEN billing_period_start AND billing_period_end)
          OR
          -- New period end falls within an existing period
          (:NEW.billing_period_end BETWEEN billing_period_start AND billing_period_end)
          OR
          -- New period completely contains an existing period
          (billing_period_start BETWEEN :NEW.billing_period_start AND :NEW.billing_period_end)
      );

    IF v_overlap_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 
            'Billing period overlap detected for meter ' || :NEW.meter_id || 
            '. Period ' || TO_CHAR(:NEW.billing_period_start, 'YYYY-MM-DD') || 
            ' to ' || TO_CHAR(:NEW.billing_period_end, 'YYYY-MM-DD') ||
            ' conflicts with ' || v_overlap_count || ' existing invoice(s).');
    END IF;
END;
/
