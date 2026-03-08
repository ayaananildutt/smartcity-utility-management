-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 04_materialized_views.sql
-- Purpose: Materialized views for reporting performance + scheduler jobs
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- MATERIALIZED VIEW: mv_monthly_summary
-- Purpose: Pre-aggregated monthly consumption summary for fast reporting
-- 
-- Refresh Strategy: COMPLETE ON DEMAND, scheduled daily at 2 AM
-- This avoids recalculating aggregates every time a report is run
-- ============================================================================

CREATE MATERIALIZED VIEW mv_monthly_summary
BUILD IMMEDIATE
REFRESH COMPLETE ON DEMAND
AS
SELECT 
    TRUNC(r.reading_date, 'MM')              AS month,
    m.utility_type,
    u.city_zone,
    u.account_type,
    COUNT(DISTINCT u.user_id)                AS active_users,
    COUNT(DISTINCT m.meter_id)               AS active_meters,
    COUNT(r.reading_id)                      AS total_readings,
    SUM(r.consumption_value)                 AS total_consumption,
    AVG(r.consumption_value)                 AS avg_consumption,
    MEDIAN(r.consumption_value)              AS median_consumption,
    MIN(r.consumption_value)                 AS min_consumption,
    MAX(r.consumption_value)                 AS max_consumption,
    STDDEV(r.consumption_value)              AS stddev_consumption,
    -- Count of anomalous readings
    SUM(CASE WHEN r.quality_flag = 'ANOMALY' THEN 1 ELSE 0 END) AS anomaly_count
FROM   READINGS r
JOIN   METERS m ON r.meter_id = m.meter_id
JOIN   USERS u ON m.user_id = u.user_id
GROUP BY TRUNC(r.reading_date, 'MM'), 
         m.utility_type, 
         u.city_zone, 
         u.account_type;

COMMENT ON MATERIALIZED VIEW mv_monthly_summary IS 
    'Pre-aggregated monthly consumption statistics by zone, utility type, and account type';

-- ============================================================================
-- MATERIALIZED VIEW: mv_billing_summary
-- Purpose: Pre-aggregated billing and payment summary
-- ============================================================================

CREATE MATERIALIZED VIEW mv_billing_summary
BUILD IMMEDIATE
REFRESH COMPLETE ON DEMAND
AS
SELECT 
    TRUNC(i.billing_period_start, 'MM')      AS billing_month,
    m.utility_type,
    u.city_zone,
    u.account_type,
    COUNT(i.invoice_id)                      AS total_invoices,
    SUM(i.consumption_total)                 AS total_consumption_billed,
    SUM(i.base_amount)                       AS total_base_amount,
    SUM(i.tax_amount)                        AS total_tax_amount,
    SUM(i.total_amount)                      AS total_revenue,
    AVG(i.total_amount)                      AS avg_invoice_amount,
    SUM(CASE WHEN i.invoice_status = 'PAID' 
             THEN i.total_amount ELSE 0 END) AS total_collected,
    SUM(CASE WHEN i.invoice_status = 'OVERDUE' 
             THEN i.total_amount ELSE 0 END) AS total_overdue,
    SUM(CASE WHEN i.invoice_status = 'PENDING' 
             THEN i.total_amount ELSE 0 END) AS total_pending
FROM   INVOICES i
JOIN   METERS m ON i.meter_id = m.meter_id
JOIN   USERS u ON i.user_id = u.user_id
WHERE  i.invoice_status != 'CANCELLED'
GROUP BY TRUNC(i.billing_period_start, 'MM'), 
         m.utility_type, 
         u.city_zone, 
         u.account_type;

COMMENT ON MATERIALIZED VIEW mv_billing_summary IS 
    'Pre-aggregated billing and payment summary for financial reporting';

-- ============================================================================
-- SCHEDULER JOBS
-- Purpose: Automate materialized view refresh and maintenance tasks
-- ============================================================================

-- Job 1: Refresh monthly consumption summary daily at 2 AM
BEGIN
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'refresh_monthly_summary',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN DBMS_MVIEW.REFRESH(''mv_monthly_summary''); END;',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=DAILY; BYHOUR=2; BYMINUTE=0; BYSECOND=0',
        enabled         => TRUE,
        comments        => 'Daily refresh of monthly consumption summary materialized view'
    );
END;
/

-- Job 2: Refresh billing summary daily at 2:30 AM  
BEGIN
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'refresh_billing_summary',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN DBMS_MVIEW.REFRESH(''mv_billing_summary''); END;',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=DAILY; BYHOUR=2; BYMINUTE=30; BYSECOND=0',
        enabled         => TRUE,
        comments        => 'Daily refresh of billing summary materialized view'
    );
END;
/

-- Job 3: Run anomaly detection daily at 3 AM
BEGIN
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'daily_anomaly_check',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN check_consumption_anomalies(p_days_lookback => 1, p_z_threshold => 3); END;',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=DAILY; BYHOUR=3; BYMINUTE=0; BYSECOND=0',
        enabled         => TRUE,
        comments        => 'Daily automated anomaly detection scan on new readings'
    );
END;
/

-- Job 4: Mark overdue invoices daily at midnight
BEGIN
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'mark_overdue_invoices',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN
            UPDATE INVOICES 
            SET invoice_status = ''OVERDUE'' 
            WHERE invoice_status = ''PENDING'' 
              AND due_date < TRUNC(SYSDATE);
            COMMIT;
        END;',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=DAILY; BYHOUR=0; BYMINUTE=5; BYSECOND=0',
        enabled         => TRUE,
        comments        => 'Daily job to mark past-due invoices as OVERDUE'
    );
END;
/
