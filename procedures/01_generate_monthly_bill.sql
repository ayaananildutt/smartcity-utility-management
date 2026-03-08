-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 01_generate_monthly_bill.sql
-- Purpose: Auto-bill generation procedure using tiered pricing engine
-- Database: Oracle 19c+
-- ============================================================================

CREATE OR REPLACE PROCEDURE generate_monthly_bill(
    p_meter_id      IN NUMBER,
    p_billing_month IN DATE
) AS
    -- ========================================================================
    -- Purpose: Generate a monthly utility bill for a specific meter
    -- 
    -- Logic:
    --   1. Look up the meter's user and utility type
    --   2. Calculate consumption = MAX reading in current month - MAX reading 
    --      from prior months
    --   3. Apply tiered pricing rates based on utility type, account type, 
    --      and effective date
    --   4. Insert an invoice record with base amount + taxes
    --
    -- Parameters:
    --   p_meter_id      - The meter to generate a bill for
    --   p_billing_month - Any date within the target billing month
    --
    -- Error Codes:
    --   -20001: Meter or reading data not found
    --   -20002: General billing error
    --   -20003: No consumption recorded for the period
    -- ========================================================================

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

    -- Cursor to fetch applicable tiered rates in order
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
    -- Calculate billing period boundaries
    v_billing_start := TRUNC(p_billing_month, 'MM');
    v_billing_end   := LAST_DAY(p_billing_month);

    -- Step 1: Get meter and user details
    SELECT m.user_id, m.utility_type, u.account_type
    INTO   v_user_id, v_utility_type, v_account_type
    FROM   METERS m
    JOIN   USERS u ON m.user_id = u.user_id
    WHERE  m.meter_id = p_meter_id
      AND  m.meter_status = 'OPERATIONAL';

    -- Step 2: Verify applicable rates exist
    SELECT COUNT(*)
    INTO   v_rate_count
    FROM   BILL_RATES
    WHERE  utility_type = v_utility_type
      AND  account_type = v_account_type
      AND  p_billing_month BETWEEN effective_from 
           AND NVL(effective_to, TO_DATE('9999-12-31', 'YYYY-MM-DD'));

    IF v_rate_count = 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 
            'No active rate schedule found for ' || v_utility_type || 
            ' / ' || v_account_type || ' on ' || TO_CHAR(p_billing_month, 'YYYY-MM-DD'));
    END IF;

    -- Step 3: Get current month's highest (latest cumulative) reading
    SELECT MAX(consumption_value)
    INTO   v_current_reading
    FROM   READINGS
    WHERE  meter_id = p_meter_id
      AND  reading_date >= v_billing_start
      AND  reading_date < ADD_MONTHS(v_billing_start, 1);

    -- Step 4: Get previous period's highest reading (baseline)
    SELECT MAX(consumption_value)
    INTO   v_previous_reading
    FROM   READINGS
    WHERE  meter_id = p_meter_id
      AND  reading_date < v_billing_start;

    -- Validate we have readings to calculate consumption
    IF v_current_reading IS NULL THEN
        RAISE_APPLICATION_ERROR(-20003, 
            'No readings found for meter ' || p_meter_id || 
            ' in ' || TO_CHAR(v_billing_start, 'YYYY-MM'));
    END IF;

    -- Step 5: Calculate net consumption for the billing period
    v_consumption := v_current_reading - NVL(v_previous_reading, 0);
    v_remaining_consumption := v_consumption;

    -- Step 6: Apply tiered pricing
    -- Each tier has a consumption range; we consume from lowest tier upward
    FOR rate_rec IN rate_cursor LOOP
        IF v_remaining_consumption > 0 THEN
            -- Calculate how much consumption falls in this tier
            IF rate_rec.max_consumption IS NULL THEN
                -- Highest tier: all remaining consumption
                v_tier_consumption := v_remaining_consumption;
            ELSE
                -- Bounded tier: take the lesser of remaining or tier range
                v_tier_consumption := LEAST(
                    v_remaining_consumption,
                    rate_rec.max_consumption - rate_rec.min_consumption
                );
            END IF;

            -- Accumulate charges
            v_base_amount := v_base_amount + 
                             (v_tier_consumption * rate_rec.rate_per_unit);
            v_tax_amount  := v_tax_amount + 
                             (v_tier_consumption * rate_rec.rate_per_unit * 
                              rate_rec.tax_percentage / 100);

            -- Reduce remaining consumption
            v_remaining_consumption := v_remaining_consumption - v_tier_consumption;
        END IF;
    END LOOP;

    -- Round amounts to 2 decimal places
    v_base_amount  := ROUND(v_base_amount, 2);
    v_tax_amount   := ROUND(v_tax_amount, 2);
    v_total_amount := v_base_amount + v_tax_amount;

    -- Step 7: Create the invoice
    INSERT INTO INVOICES (
        user_id, meter_id, billing_period_start, billing_period_end,
        consumption_total, base_amount, tax_amount, total_amount, due_date
    ) VALUES (
        v_user_id, p_meter_id,
        v_billing_start,
        v_billing_end,
        v_consumption, v_base_amount, v_tax_amount, v_total_amount,
        ADD_MONTHS(v_billing_end, 1) + 15   -- Due 45 days after period end
    );

    -- Step 8: Update user's outstanding balance
    UPDATE USERS
    SET    outstanding_balance = outstanding_balance + v_total_amount,
           updated_at = SYSTIMESTAMP
    WHERE  user_id = v_user_id;

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('=== Invoice Generated Successfully ===');
    DBMS_OUTPUT.PUT_LINE('Meter ID:     ' || p_meter_id);
    DBMS_OUTPUT.PUT_LINE('Period:       ' || TO_CHAR(v_billing_start, 'YYYY-MM-DD') || 
                         ' to ' || TO_CHAR(v_billing_end, 'YYYY-MM-DD'));
    DBMS_OUTPUT.PUT_LINE('Consumption:  ' || v_consumption || ' units');
    DBMS_OUTPUT.PUT_LINE('Base Amount:  $' || TO_CHAR(v_base_amount, '999,990.00'));
    DBMS_OUTPUT.PUT_LINE('Tax Amount:   $' || TO_CHAR(v_tax_amount, '999,990.00'));
    DBMS_OUTPUT.PUT_LINE('Total Amount: $' || TO_CHAR(v_total_amount, '999,990.00'));

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 
            'Meter ID ' || p_meter_id || ' not found or not operational');
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20002, 
            'Error generating bill for meter ' || p_meter_id || ': ' || SQLERRM);
END;
/
