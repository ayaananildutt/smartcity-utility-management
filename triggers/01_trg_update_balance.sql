-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 01_trg_update_balance.sql
-- Purpose: Automatically update user balance and invoice status on payment
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_update_balance
-- Fires: AFTER INSERT ON PAYMENTS
-- Purpose: When a payment is recorded:
--   1. Reduce the user's outstanding_balance by the payment amount
--   2. If the invoice is fully paid, mark it as 'PAID'
-- ============================================================================

CREATE OR REPLACE TRIGGER trg_update_balance
AFTER INSERT ON PAYMENTS
FOR EACH ROW
DECLARE
    v_total_paid    NUMBER;
    v_invoice_total NUMBER;
BEGIN
    -- Step 1: Reduce user's outstanding balance
    UPDATE USERS
    SET    outstanding_balance = outstanding_balance - :NEW.amount_paid,
           updated_at = SYSTIMESTAMP
    WHERE  user_id = :NEW.user_id;

    -- Step 2: Check if the invoice is now fully paid
    -- Sum all payments for this invoice (including the current one)
    SELECT NVL(SUM(amount_paid), 0)
    INTO   v_total_paid
    FROM   PAYMENTS
    WHERE  invoice_id = :NEW.invoice_id;

    -- Get the invoice total
    SELECT total_amount
    INTO   v_invoice_total
    FROM   INVOICES
    WHERE  invoice_id = :NEW.invoice_id;

    -- If total payments >= invoice amount, mark as PAID
    IF v_total_paid >= v_invoice_total THEN
        UPDATE INVOICES
        SET    invoice_status = 'PAID',
               payment_date = CAST(:NEW.payment_date AS DATE)
        WHERE  invoice_id = :NEW.invoice_id;
    END IF;
END;
/
