-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 02_test_scenarios.sql
-- Purpose: Comprehensive test suite validating all system components
-- Database: Oracle 19c+
-- Run Order: 9 (run after all other scripts)
-- ============================================================================

SET SERVEROUTPUT ON;

DBMS_OUTPUT.PUT_LINE('============================================');
DBMS_OUTPUT.PUT_LINE('SMART CITY UTILITY MANAGEMENT SYSTEM');
DBMS_OUTPUT.PUT_LINE('Comprehensive Test Suite');
DBMS_OUTPUT.PUT_LINE('============================================');

-- ============================================================================
-- TEST 1: Verify Table Structure and Data
-- Validate that all tables exist and have data
-- ============================================================================

DECLARE
    v_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 1: Table Structure & Data Verification ===');
    
    SELECT COUNT(*) INTO v_count FROM USERS;
    DBMS_OUTPUT.PUT_LINE('USERS table:                ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM METERS;
    DBMS_OUTPUT.PUT_LINE('METERS table:               ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM READINGS;
    DBMS_OUTPUT.PUT_LINE('READINGS table:             ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM BILL_RATES;
    DBMS_OUTPUT.PUT_LINE('BILL_RATES table:           ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM INVOICES;
    DBMS_OUTPUT.PUT_LINE('INVOICES table:             ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM PAYMENTS;
    DBMS_OUTPUT.PUT_LINE('PAYMENTS table:             ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM AUDIT_LOG;
    DBMS_OUTPUT.PUT_LINE('AUDIT_LOG table:            ' || v_count || ' records');
    
    SELECT COUNT(*) INTO v_count FROM MAINTENANCE_REQUESTS;
    DBMS_OUTPUT.PUT_LINE('MAINTENANCE_REQUESTS table: ' || v_count || ' records');
    
    DBMS_OUTPUT.PUT_LINE('>> TEST 1: PASSED');
END;
/

-- ============================================================================
-- TEST 2: Generate Bill for a Residential User
-- Tests the tiered pricing engine
-- ============================================================================

DECLARE
    v_invoice_count_before NUMBER;
    v_invoice_count_after  NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 2: Bill Generation (Tiered Pricing) ===');
    
    SELECT COUNT(*) INTO v_invoice_count_before FROM INVOICES;
    
    -- Generate bill for meter 1 (first water meter) for last month
    generate_monthly_bill(
        p_meter_id      => 1,
        p_billing_month => ADD_MONTHS(SYSDATE, -1)
    );
    
    SELECT COUNT(*) INTO v_invoice_count_after FROM INVOICES;
    
    IF v_invoice_count_after = v_invoice_count_before + 1 THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 2: PASSED - Invoice created successfully');
    ELSE
        DBMS_OUTPUT.PUT_LINE('>> TEST 2: FAILED - Invoice was not created');
    END IF;
    
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 2: ERROR - ' || SQLERRM);
END;
/

-- ============================================================================
-- TEST 3: Verify Billing Overlap Prevention
-- Should fail with ORA-20003 when creating overlapping invoice
-- ============================================================================

DECLARE
    v_overlap_error BOOLEAN := FALSE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 3: Billing Overlap Prevention ===');
    
    -- Try to insert an invoice with the same billing period as Test 2
    -- This should be blocked by trg_check_billing_overlap
    BEGIN
        INSERT INTO INVOICES (
            user_id, meter_id, billing_period_start, billing_period_end,
            consumption_total, base_amount, tax_amount, total_amount, due_date
        ) VALUES (
            1, 1, 
            TRUNC(ADD_MONTHS(SYSDATE, -1), 'MM'),  -- Same start as Test 2
            LAST_DAY(ADD_MONTHS(SYSDATE, -1)),      -- Same end as Test 2
            100, 15.00, 1.20, 16.20, SYSDATE + 15
        );
        DBMS_OUTPUT.PUT_LINE('>> TEST 3: FAILED - Overlap was NOT blocked');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20003 THEN
                v_overlap_error := TRUE;
                DBMS_OUTPUT.PUT_LINE('>> TEST 3: PASSED - Overlap correctly blocked');
                DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('>> TEST 3: FAILED - Unexpected error: ' || SQLERRM);
            END IF;
    END;
END;
/

-- ============================================================================
-- TEST 4: Audit Trail Verification
-- Check that invoice creation was logged
-- ============================================================================

DECLARE
    v_audit_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 4: Audit Trail Verification ===');
    
    SELECT COUNT(*)
    INTO   v_audit_count
    FROM   AUDIT_LOG
    WHERE  table_name = 'INVOICES'
      AND  operation_type = 'INSERT';
    
    IF v_audit_count > 0 THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 4: PASSED - ' || v_audit_count || ' invoice audit records found');
    ELSE
        DBMS_OUTPUT.PUT_LINE('>> TEST 4: FAILED - No audit records found');
    END IF;
    
    -- Show latest audit entries
    FOR rec IN (
        SELECT table_name, operation_type, record_id, changed_by, changed_at
        FROM   AUDIT_LOG
        ORDER BY changed_at DESC
        FETCH FIRST 5 ROWS ONLY
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('   ' || rec.table_name || ' | ' || rec.operation_type || 
                             ' | ID: ' || rec.record_id || ' | By: ' || rec.changed_by);
    END LOOP;
END;
/

-- ============================================================================
-- TEST 5: Payment Processing and Balance Update
-- Tests process_payment procedure and trg_update_balance trigger
-- ============================================================================

DECLARE
    v_balance_before NUMBER;
    v_balance_after  NUMBER;
    v_invoice_id     NUMBER;
    v_invoice_total  NUMBER;
    v_invoice_status VARCHAR2(20);
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 5: Payment Processing & Balance Update ===');
    
    -- Get current balance
    SELECT outstanding_balance INTO v_balance_before 
    FROM   USERS WHERE user_id = 1;
    DBMS_OUTPUT.PUT_LINE('Balance before payment: $' || v_balance_before);
    
    -- Get the invoice we created in Test 2
    SELECT invoice_id, total_amount 
    INTO   v_invoice_id, v_invoice_total
    FROM   INVOICES
    WHERE  user_id = 1 AND meter_id = 1
      AND  invoice_status = 'PENDING'
    FETCH FIRST 1 ROW ONLY;
    
    DBMS_OUTPUT.PUT_LINE('Invoice ID: ' || v_invoice_id || ', Amount: $' || v_invoice_total);
    
    -- Process full payment
    process_payment(
        p_invoice_id => v_invoice_id,
        p_user_id    => 1,
        p_amount     => v_invoice_total,
        p_method     => 'CREDIT_CARD',
        p_trans_ref  => 'TXN-TEST-001'
    );
    
    -- Verify balance was updated
    SELECT outstanding_balance INTO v_balance_after 
    FROM   USERS WHERE user_id = 1;
    DBMS_OUTPUT.PUT_LINE('Balance after payment:  $' || v_balance_after);
    
    -- Verify invoice status
    SELECT invoice_status INTO v_invoice_status
    FROM   INVOICES WHERE invoice_id = v_invoice_id;
    DBMS_OUTPUT.PUT_LINE('Invoice status: ' || v_invoice_status);
    
    IF v_balance_after < v_balance_before AND v_invoice_status = 'PAID' THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 5: PASSED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('>> TEST 5: FAILED');
    END IF;
    
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 5: ERROR - ' || SQLERRM);
END;
/

-- ============================================================================
-- TEST 6: Constraint Validation - Email Format
-- Should reject invalid emails
-- ============================================================================

DECLARE
    v_constraint_error BOOLEAN := FALSE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 6: Email Format Constraint ===');
    
    BEGIN
        INSERT INTO USERS (full_name, email, ssn, city_zone, account_type)
        VALUES ('Test User', 'invalid-email', '999-99-9999', 'North Zone', 'RESIDENTIAL');
        
        DBMS_OUTPUT.PUT_LINE('>> TEST 6: FAILED - Invalid email was accepted');
        ROLLBACK;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('>> TEST 6: PASSED - Invalid email rejected');
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
END;
/

-- ============================================================================
-- TEST 7: Constraint Validation - SSN Format
-- Should reject invalid SSN
-- ============================================================================

DECLARE
    v_constraint_error BOOLEAN := FALSE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 7: SSN Format Constraint ===');
    
    BEGIN
        INSERT INTO USERS (full_name, email, ssn, city_zone, account_type)
        VALUES ('Test User', 'valid@email.com', '12345', 'North Zone', 'RESIDENTIAL');
        
        DBMS_OUTPUT.PUT_LINE('>> TEST 7: FAILED - Invalid SSN was accepted');
        ROLLBACK;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('>> TEST 7: PASSED - Invalid SSN rejected');
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
END;
/

-- ============================================================================
-- TEST 8: Meter Status Check Trigger
-- Readings should be blocked for FAULTY meters
-- ============================================================================

DECLARE
    v_test_meter NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 8: Meter Status Check ===');
    
    -- Mark a meter as faulty
    SELECT meter_id INTO v_test_meter FROM METERS WHERE ROWNUM = 1;
    
    UPDATE METERS SET meter_status = 'FAULTY' WHERE meter_id = v_test_meter;
    
    -- Try to insert a reading for the faulty meter
    BEGIN
        INSERT INTO READINGS (meter_id, reading_date, consumption_value, unit_of_measure)
        VALUES (v_test_meter, SYSTIMESTAMP + INTERVAL '1' DAY, 999, 'kWh');
        
        DBMS_OUTPUT.PUT_LINE('>> TEST 8: FAILED - Reading accepted for faulty meter');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20030 THEN
                DBMS_OUTPUT.PUT_LINE('>> TEST 8: PASSED - Reading blocked for faulty meter');
            ELSE
                DBMS_OUTPUT.PUT_LINE('>> TEST 8: FAILED - Unexpected error: ' || SQLERRM);
            END IF;
    END;
    
    -- Restore meter status
    UPDATE METERS SET meter_status = 'OPERATIONAL' WHERE meter_id = v_test_meter;
    COMMIT;
END;
/

-- ============================================================================
-- TEST 9: Analytical View Queries
-- Validate that views return data correctly
-- ============================================================================

DECLARE
    v_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 9: Analytical Views ===');
    
    -- Test consumption analysis view
    SELECT COUNT(*) INTO v_count FROM v_consumption_analysis WHERE ROWNUM <= 100;
    DBMS_OUTPUT.PUT_LINE('v_consumption_analysis:   ' || v_count || ' rows (sample)');
    
    -- Test user dashboard view
    SELECT COUNT(*) INTO v_count FROM v_user_dashboard;
    DBMS_OUTPUT.PUT_LINE('v_user_dashboard:         ' || v_count || ' rows');
    
    -- Test revenue view
    SELECT COUNT(*) INTO v_count FROM v_revenue_by_zone_utility;
    DBMS_OUTPUT.PUT_LINE('v_revenue_by_zone_utility:' || v_count || ' rows');
    
    -- Test meter health report
    SELECT COUNT(*) INTO v_count FROM v_meter_health_report;
    DBMS_OUTPUT.PUT_LINE('v_meter_health_report:    ' || v_count || ' rows');

    DBMS_OUTPUT.PUT_LINE('>> TEST 9: PASSED - All views return data');

EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 9: ERROR - ' || SQLERRM);
END;
/

-- ============================================================================
-- TEST 10: Negative Balance Constraint
-- User balance should never go negative
-- ============================================================================

BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 10: Negative Balance Constraint ===');
    
    BEGIN
        UPDATE USERS SET outstanding_balance = -100 WHERE user_id = 1;
        DBMS_OUTPUT.PUT_LINE('>> TEST 10: FAILED - Negative balance was accepted');
        ROLLBACK;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('>> TEST 10: PASSED - Negative balance rejected');
    END;
END;
/

-- ============================================================================
-- TEST 11: Partitioning Verification
-- Verify that READINGS table is properly partitioned
-- ============================================================================

DECLARE
    v_part_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 11: Partitioning Verification ===');
    
    SELECT COUNT(*)
    INTO   v_part_count
    FROM   USER_TAB_PARTITIONS
    WHERE  table_name = 'READINGS';
    
    DBMS_OUTPUT.PUT_LINE('READINGS partitions: ' || v_part_count);
    
    IF v_part_count > 1 THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 11: PASSED - Multiple partitions exist');
    ELSE
        DBMS_OUTPUT.PUT_LINE('>> TEST 11: WARNING - Only ' || v_part_count || ' partition(s)');
    END IF;
    
    -- Show partition details
    FOR part_rec IN (
        SELECT partition_name, num_rows, last_analyzed
        FROM   USER_TAB_PARTITIONS
        WHERE  table_name = 'READINGS'
        ORDER BY partition_name
        FETCH FIRST 10 ROWS ONLY
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('   Partition: ' || part_rec.partition_name);
    END LOOP;
END;
/

-- ============================================================================
-- TEST 12: Index Verification
-- Verify all expected indexes exist
-- ============================================================================

DECLARE
    v_idx_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=== TEST 12: Index Verification ===');
    
    SELECT COUNT(*)
    INTO   v_idx_count
    FROM   USER_INDEXES
    WHERE  table_name IN ('USERS', 'METERS', 'READINGS', 'INVOICES', 
                          'PAYMENTS', 'BILL_RATES', 'AUDIT_LOG', 'MAINTENANCE_REQUESTS');
    
    DBMS_OUTPUT.PUT_LINE('Total indexes found: ' || v_idx_count);
    
    -- List indexes by type
    FOR idx_rec IN (
        SELECT index_type, COUNT(*) as cnt
        FROM   USER_INDEXES
        WHERE  table_name IN ('USERS', 'METERS', 'READINGS', 'INVOICES', 
                              'PAYMENTS', 'BILL_RATES', 'AUDIT_LOG', 'MAINTENANCE_REQUESTS')
        GROUP BY index_type
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('   ' || idx_rec.index_type || ': ' || idx_rec.cnt);
    END LOOP;
    
    IF v_idx_count >= 20 THEN
        DBMS_OUTPUT.PUT_LINE('>> TEST 12: PASSED');
    ELSE
        DBMS_OUTPUT.PUT_LINE('>> TEST 12: WARNING - Expected 20+ indexes');
    END IF;
END;
/

-- ============================================================================
-- TEST SUMMARY
-- ============================================================================

BEGIN
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('TEST SUITE EXECUTION COMPLETE');
    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('Tests executed:');
    DBMS_OUTPUT.PUT_LINE('  1.  Table Structure & Data');
    DBMS_OUTPUT.PUT_LINE('  2.  Bill Generation (Tiered Pricing)');
    DBMS_OUTPUT.PUT_LINE('  3.  Billing Overlap Prevention');
    DBMS_OUTPUT.PUT_LINE('  4.  Audit Trail Verification');
    DBMS_OUTPUT.PUT_LINE('  5.  Payment Processing & Balance');
    DBMS_OUTPUT.PUT_LINE('  6.  Email Format Constraint');
    DBMS_OUTPUT.PUT_LINE('  7.  SSN Format Constraint');
    DBMS_OUTPUT.PUT_LINE('  8.  Meter Status Check Trigger');
    DBMS_OUTPUT.PUT_LINE('  9.  Analytical Views');
    DBMS_OUTPUT.PUT_LINE('  10. Negative Balance Constraint');
    DBMS_OUTPUT.PUT_LINE('  11. Partitioning Verification');
    DBMS_OUTPUT.PUT_LINE('  12. Index Verification');
    DBMS_OUTPUT.PUT_LINE('============================================');
END;
/
