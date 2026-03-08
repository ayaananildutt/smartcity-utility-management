-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 02_process_payment.sql
-- Purpose: Payment processing procedure with validation and balance updates
-- Database: Oracle 19c+
-- ============================================================================

CREATE OR REPLACE PROCEDURE process_payment(
    p_invoice_id    IN NUMBER,
    p_user_id       IN NUMBER,
    p_amount        IN NUMBER,
    p_method        IN VARCHAR2,
    p_trans_ref     IN VARCHAR2 DEFAULT NULL
) AS
    -- ========================================================================
    -- Purpose: Process a payment against an existing invoice
    --
    -- Logic:
    --   1. Validate the invoice exists, belongs to the user, and is payable
    --   2. Validate payment amount is positive and does not exceed balance
    --   3. Insert payment record (triggers will handle balance updates)
    --   4. Output confirmation
    --
    -- Parameters:
    --   p_invoice_id  - Target invoice to pay
    --   p_user_id     - User making the payment
    --   p_amount      - Payment amount
    --   p_method      - Payment method (CREDIT_CARD, BANK_TRANSFER, CASH, CHECK)
    --   p_trans_ref   - External transaction reference (optional)
    --
    -- Error Codes:
    --   -20010: Invoice not found or not payable
    --   -20011: Payment amount exceeds remaining balance
    --   -20012: Invalid payment method
    --   -20013: General payment processing error
    -- ========================================================================

    v_invoice_total     NUMBER;
    v_invoice_status    VARCHAR2(20);
    v_invoice_user      NUMBER;
    v_amount_already_paid NUMBER;
    v_remaining_balance NUMBER;

BEGIN
    -- Step 1: Validate payment method
    IF p_method NOT IN ('CREDIT_CARD', 'BANK_TRANSFER', 'CASH', 'CHECK') THEN
        RAISE_APPLICATION_ERROR(-20012, 
            'Invalid payment method: ' || p_method || 
            '. Must be CREDIT_CARD, BANK_TRANSFER, CASH, or CHECK.');
    END IF;

    -- Step 2: Validate payment amount
    IF p_amount <= 0 THEN
        RAISE_APPLICATION_ERROR(-20013, 
            'Payment amount must be positive. Received: ' || p_amount);
    END IF;

    -- Step 3: Retrieve invoice details
    BEGIN
        SELECT total_amount, invoice_status, user_id
        INTO   v_invoice_total, v_invoice_status, v_invoice_user
        FROM   INVOICES
        WHERE  invoice_id = p_invoice_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010, 
                'Invoice ID ' || p_invoice_id || ' not found.');
    END;

    -- Step 4: Verify the invoice belongs to the user
    IF v_invoice_user != p_user_id THEN
        RAISE_APPLICATION_ERROR(-20010, 
            'Invoice ID ' || p_invoice_id || 
            ' does not belong to user ID ' || p_user_id);
    END IF;

    -- Step 5: Verify the invoice is payable
    IF v_invoice_status IN ('PAID', 'CANCELLED') THEN
        RAISE_APPLICATION_ERROR(-20010, 
            'Invoice ID ' || p_invoice_id || 
            ' is already ' || v_invoice_status || ' and cannot accept payments.');
    END IF;

    -- Step 6: Calculate remaining balance on the invoice
    SELECT NVL(SUM(amount_paid), 0)
    INTO   v_amount_already_paid
    FROM   PAYMENTS
    WHERE  invoice_id = p_invoice_id;

    v_remaining_balance := v_invoice_total - v_amount_already_paid;

    -- Step 7: Validate payment does not exceed remaining balance
    IF p_amount > v_remaining_balance THEN
        RAISE_APPLICATION_ERROR(-20011, 
            'Payment amount ($' || p_amount || 
            ') exceeds remaining invoice balance ($' || 
            v_remaining_balance || ').');
    END IF;

    -- Step 8: Insert payment record
    -- Note: The trg_update_balance trigger will automatically:
    --   - Reduce the user's outstanding_balance
    --   - Mark the invoice as PAID if fully paid
    INSERT INTO PAYMENTS (
        invoice_id, user_id, amount_paid, payment_method, transaction_ref
    ) VALUES (
        p_invoice_id, p_user_id, p_amount, p_method, p_trans_ref
    );

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('=== Payment Processed Successfully ===');
    DBMS_OUTPUT.PUT_LINE('Invoice ID:      ' || p_invoice_id);
    DBMS_OUTPUT.PUT_LINE('Amount Paid:     $' || TO_CHAR(p_amount, '999,990.00'));
    DBMS_OUTPUT.PUT_LINE('Method:          ' || p_method);
    DBMS_OUTPUT.PUT_LINE('Remaining:       $' || 
                         TO_CHAR(v_remaining_balance - p_amount, '999,990.00'));
    IF p_amount = v_remaining_balance THEN
        DBMS_OUTPUT.PUT_LINE('Status:          FULLY PAID');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status:          PARTIAL PAYMENT');
    END IF;

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        IF SQLCODE BETWEEN -20013 AND -20010 THEN
            RAISE;  -- Re-raise our custom errors
        ELSE
            RAISE_APPLICATION_ERROR(-20013, 
                'Error processing payment: ' || SQLERRM);
        END IF;
END;
/
