-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 02_roles_and_grants.sql
-- Purpose: Role-based access control (RBAC) with privilege grants
-- Database: Oracle 19c+
-- Note: Must be run by a DBA or schema owner with GRANT privileges
-- ============================================================================

-- ============================================================================
-- ROLE DEFINITIONS
-- Three-tier access model:
--   1. utility_customer  - End users who pay bills
--   2. utility_admin     - System administrators who manage everything
--   3. utility_analyst   - Read-only analysts for reporting
-- ============================================================================

-- Create roles (ignore errors if they already exist)
CREATE ROLE utility_customer;
CREATE ROLE utility_admin;
CREATE ROLE utility_analyst;

-- ============================================================================
-- ROLE: utility_customer
-- Purpose: Residential/commercial/industrial end users
-- Permissions: View own data, make payments, submit maintenance requests
-- ============================================================================

-- Can view their own invoices (VPD restricts to their records)
GRANT SELECT ON INVOICES TO utility_customer;

-- Can view their own meter readings
GRANT SELECT ON READINGS TO utility_customer;

-- Can view their own meters
GRANT SELECT ON METERS TO utility_customer;

-- Can view their own payment history
GRANT SELECT ON PAYMENTS TO utility_customer;

-- Can submit maintenance requests
GRANT INSERT ON MAINTENANCE_REQUESTS TO utility_customer;

-- Can view their own maintenance requests
GRANT SELECT ON MAINTENANCE_REQUESTS TO utility_customer;

-- Can view their own user profile
GRANT SELECT ON USERS TO utility_customer;

-- Can view consumption analysis dashboard
GRANT SELECT ON v_consumption_analysis TO utility_customer;

-- Can view their own dashboard
GRANT SELECT ON v_user_dashboard TO utility_customer;

-- ============================================================================
-- ROLE: utility_admin
-- Purpose: System administrators with full data management access
-- Permissions: Full CRUD on all tables, execute procedures, manage meters
-- ============================================================================

-- Full access to all core tables
GRANT ALL ON USERS TO utility_admin;
GRANT ALL ON METERS TO utility_admin;
GRANT ALL ON READINGS TO utility_admin;
GRANT ALL ON INVOICES TO utility_admin;
GRANT ALL ON BILL_RATES TO utility_admin;
GRANT ALL ON PAYMENTS TO utility_admin;
GRANT ALL ON MAINTENANCE_REQUESTS TO utility_admin;
GRANT ALL ON AUDIT_LOG TO utility_admin;

-- Execute permissions on stored procedures
GRANT EXECUTE ON generate_monthly_bill TO utility_admin;
GRANT EXECUTE ON process_payment TO utility_admin;
GRANT EXECUTE ON check_consumption_anomalies TO utility_admin;

-- View access to all analytical views
GRANT SELECT ON v_consumption_analysis TO utility_admin;
GRANT SELECT ON v_user_dashboard TO utility_admin;
GRANT SELECT ON v_revenue_by_zone_utility TO utility_admin;
GRANT SELECT ON v_collection_efficiency TO utility_admin;
GRANT SELECT ON v_consumption_anomalies TO utility_admin;
GRANT SELECT ON v_meter_health_report TO utility_admin;

-- Access to materialized views
GRANT SELECT ON mv_monthly_summary TO utility_admin;
GRANT SELECT ON mv_billing_summary TO utility_admin;

-- ============================================================================
-- ROLE: utility_analyst
-- Purpose: Data analysts who need read-only access for reporting
-- Permissions: SELECT on all tables and views, no modifications
-- ============================================================================

-- Read-only access to core data
GRANT SELECT ON USERS TO utility_analyst;
GRANT SELECT ON METERS TO utility_analyst;
GRANT SELECT ON READINGS TO utility_analyst;
GRANT SELECT ON INVOICES TO utility_analyst;
GRANT SELECT ON BILL_RATES TO utility_analyst;
GRANT SELECT ON PAYMENTS TO utility_analyst;
GRANT SELECT ON MAINTENANCE_REQUESTS TO utility_analyst;

-- Full access to all analytical views
GRANT SELECT ON v_consumption_analysis TO utility_analyst;
GRANT SELECT ON v_user_dashboard TO utility_analyst;
GRANT SELECT ON v_revenue_by_zone_utility TO utility_analyst;
GRANT SELECT ON v_collection_efficiency TO utility_analyst;
GRANT SELECT ON v_consumption_anomalies TO utility_analyst;
GRANT SELECT ON v_meter_health_report TO utility_analyst;

-- Full access to materialized views (key for reporting)
GRANT SELECT ON mv_monthly_summary TO utility_analyst;
GRANT SELECT ON mv_billing_summary TO utility_analyst;

-- Read-only access to audit log for compliance reporting
GRANT SELECT ON AUDIT_LOG TO utility_analyst;

-- ============================================================================
-- EXAMPLE: Assign roles to users (uncomment and modify as needed)
-- ============================================================================

/*
-- Create a customer user and assign the role
CREATE USER customer1 IDENTIFIED BY SecurePass123;
GRANT utility_customer TO customer1;
GRANT CREATE SESSION TO customer1;

-- Create an admin user and assign the role
CREATE USER utility_mgr IDENTIFIED BY AdminPass456;
GRANT utility_admin TO utility_mgr;
GRANT CREATE SESSION TO utility_mgr;

-- Create an analyst user and assign the role
CREATE USER report_analyst IDENTIFIED BY AnalystPass789;
GRANT utility_analyst TO report_analyst;
GRANT CREATE SESSION TO report_analyst;
*/

-- ============================================================================
-- VERIFICATION: Check role grants
-- ============================================================================
/*
-- View all role privileges:
SELECT grantee, table_name, privilege
FROM   DBA_TAB_PRIVS
WHERE  grantee IN ('UTILITY_CUSTOMER', 'UTILITY_ADMIN', 'UTILITY_ANALYST')
ORDER BY grantee, table_name;

-- View role assignments:
SELECT grantee, granted_role
FROM   DBA_ROLE_PRIVS
WHERE  granted_role IN ('UTILITY_CUSTOMER', 'UTILITY_ADMIN', 'UTILITY_ANALYST');
*/
