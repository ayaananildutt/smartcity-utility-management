-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 01_vpd_policies.sql
-- Purpose: Virtual Private Database (VPD) row-level security policies
-- Database: Oracle 19c+
-- Note: Requires DBA/Schema owner privileges to execute
-- ============================================================================

-- ============================================================================
-- POLICY FUNCTION: user_invoice_policy
-- Purpose: Restrict invoice access so regular users only see their own records
--          while admin users see everything
-- ============================================================================

CREATE OR REPLACE FUNCTION user_invoice_policy(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2 AS
    v_user_context VARCHAR2(100);
    v_predicate    VARCHAR2(400);
BEGIN
    -- Get the current database session user
    v_user_context := SYS_CONTEXT('USERENV', 'SESSION_USER');

    -- Admin and schema owner bypass all row-level security
    IF v_user_context IN ('ADMIN', 'SYS', 'SYSTEM') THEN
        RETURN '';  -- Empty predicate = no filtering = see all rows
    END IF;

    -- Regular users can only see their own invoices
    -- Maps the database user to a user record via email
    v_predicate := 'user_id = (SELECT user_id FROM USERS WHERE email = SYS_CONTEXT(''USERENV'', ''SESSION_USER''))';

    RETURN v_predicate;
END;
/

-- ============================================================================
-- POLICY FUNCTION: user_payment_policy
-- Purpose: Restrict payment access using the same logic as invoices
-- ============================================================================

CREATE OR REPLACE FUNCTION user_payment_policy(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2 AS
    v_user_context VARCHAR2(100);
BEGIN
    v_user_context := SYS_CONTEXT('USERENV', 'SESSION_USER');

    IF v_user_context IN ('ADMIN', 'SYS', 'SYSTEM') THEN
        RETURN '';
    END IF;

    RETURN 'user_id = (SELECT user_id FROM USERS WHERE email = SYS_CONTEXT(''USERENV'', ''SESSION_USER''))';
END;
/

-- ============================================================================
-- POLICY FUNCTION: user_meter_policy
-- Purpose: Restrict meter visibility to only the user's own meters
-- ============================================================================

CREATE OR REPLACE FUNCTION user_meter_policy(
    schema_name IN VARCHAR2,
    table_name  IN VARCHAR2
) RETURN VARCHAR2 AS
    v_user_context VARCHAR2(100);
BEGIN
    v_user_context := SYS_CONTEXT('USERENV', 'SESSION_USER');

    IF v_user_context IN ('ADMIN', 'SYS', 'SYSTEM') THEN
        RETURN '';
    END IF;

    RETURN 'user_id = (SELECT user_id FROM USERS WHERE email = SYS_CONTEXT(''USERENV'', ''SESSION_USER''))';
END;
/

-- ============================================================================
-- APPLY VPD POLICIES
-- Note: Replace 'YOUR_SCHEMA' with your actual schema name before executing
-- ============================================================================

-- Apply policy to INVOICES table
-- Users can only SELECT, UPDATE, DELETE their own invoices
BEGIN
    DBMS_RLS.ADD_POLICY(
        object_schema   => USER,
        object_name     => 'INVOICES',
        policy_name     => 'invoice_access_policy',
        function_schema => USER,
        policy_function => 'user_invoice_policy',
        statement_types => 'SELECT, UPDATE, DELETE',
        update_check    => TRUE,
        enable          => TRUE
    );
END;
/

-- Apply policy to PAYMENTS table
BEGIN
    DBMS_RLS.ADD_POLICY(
        object_schema   => USER,
        object_name     => 'PAYMENTS',
        policy_name     => 'payment_access_policy',
        function_schema => USER,
        policy_function => 'user_payment_policy',
        statement_types => 'SELECT, UPDATE, DELETE',
        update_check    => TRUE,
        enable          => TRUE
    );
END;
/

-- Apply policy to METERS table (SELECT only — users can view their meters)
BEGIN
    DBMS_RLS.ADD_POLICY(
        object_schema   => USER,
        object_name     => 'METERS',
        policy_name     => 'meter_access_policy',
        function_schema => USER,
        policy_function => 'user_meter_policy',
        statement_types => 'SELECT',
        update_check    => FALSE,
        enable          => TRUE
    );
END;
/

-- ============================================================================
-- VERIFICATION: Check that policies are applied
-- ============================================================================
/*
-- Run this to verify VPD policies are active:
SELECT object_name, policy_name, function, sel, ins, upd, del, enable
FROM   ALL_POLICIES
WHERE  object_owner = USER
ORDER BY object_name;
*/
