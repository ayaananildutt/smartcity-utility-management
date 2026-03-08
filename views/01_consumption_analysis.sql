-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 01_consumption_analysis.sql
-- Purpose: Consumption analysis view using advanced window functions
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- VIEW: v_consumption_analysis
-- Purpose: Compare individual user consumption against zone averages
-- 
-- Features:
--   - 30-day rolling average per zone and utility type
--   - 30-day rolling average per individual meter
--   - Usage category classification (HIGH / NORMAL / LOW)
--   - Compares last 3 months of data
-- ============================================================================

CREATE OR REPLACE VIEW v_consumption_analysis AS
SELECT 
    r.meter_id,
    u.user_id,
    u.full_name,
    u.city_zone,
    u.account_type,
    m.utility_type,
    m.meter_serial,
    r.reading_date,
    r.consumption_value,

    -- 30-day rolling average for the entire zone + utility type
    -- Shows how the neighborhood is consuming on average
    AVG(r.consumption_value) OVER (
        PARTITION BY u.city_zone, m.utility_type
        ORDER BY r.reading_date
        ROWS BETWEEN 30 PRECEDING AND CURRENT ROW
    ) AS zone_30day_avg,

    -- 30-day rolling average for this specific meter
    -- Shows the individual user's recent trend
    AVG(r.consumption_value) OVER (
        PARTITION BY r.meter_id
        ORDER BY r.reading_date
        ROWS BETWEEN 30 PRECEDING AND CURRENT ROW
    ) AS user_30day_avg,

    -- Rank user's consumption within their zone
    RANK() OVER (
        PARTITION BY u.city_zone, m.utility_type
        ORDER BY r.consumption_value DESC
    ) AS zone_consumption_rank,

    -- Percentile within zone (what % of zone users consume less)
    PERCENT_RANK() OVER (
        PARTITION BY u.city_zone, m.utility_type
        ORDER BY r.consumption_value
    ) AS zone_percentile,

    -- Usage category: compare individual reading to zone average
    CASE 
        WHEN r.consumption_value > AVG(r.consumption_value) OVER (
            PARTITION BY u.city_zone, m.utility_type
        ) * 1.5 THEN 'HIGH'
        WHEN r.consumption_value < AVG(r.consumption_value) OVER (
            PARTITION BY u.city_zone, m.utility_type
        ) * 0.5 THEN 'LOW'
        ELSE 'NORMAL'
    END AS usage_category,

    -- Month-over-month change
    r.consumption_value - LAG(r.consumption_value) OVER (
        PARTITION BY r.meter_id
        ORDER BY r.reading_date
    ) AS reading_change,

    -- Quality flag for data validation
    r.quality_flag

FROM   READINGS r
JOIN   METERS m ON r.meter_id = m.meter_id
JOIN   USERS u ON m.user_id = u.user_id
WHERE  r.reading_date >= ADD_MONTHS(SYSDATE, -3);

COMMENT ON TABLE v_consumption_analysis IS 
    'Analytical view comparing individual consumption against zone averages with rolling metrics';

-- ============================================================================
-- VIEW: v_user_dashboard
-- Purpose: Summary view for customer-facing dashboard
-- ============================================================================

CREATE OR REPLACE VIEW v_user_dashboard AS
SELECT 
    u.user_id,
    u.full_name,
    u.email,
    u.city_zone,
    u.account_type,
    u.outstanding_balance,
    u.status,

    -- Active meter count
    (SELECT COUNT(*) FROM METERS m 
     WHERE m.user_id = u.user_id 
       AND m.meter_status = 'OPERATIONAL') AS active_meters,

    -- Latest reading per utility type (subquery for most recent)
    (SELECT MAX(r.reading_date) FROM READINGS r
     JOIN METERS m ON r.meter_id = m.meter_id
     WHERE m.user_id = u.user_id) AS last_reading_date,

    -- Count of pending invoices
    (SELECT COUNT(*) FROM INVOICES i 
     WHERE i.user_id = u.user_id 
       AND i.invoice_status = 'PENDING') AS pending_invoices,

    -- Count of overdue invoices
    (SELECT COUNT(*) FROM INVOICES i 
     WHERE i.user_id = u.user_id 
       AND i.invoice_status = 'OVERDUE') AS overdue_invoices,

    -- Total paid in last 12 months
    (SELECT NVL(SUM(p.amount_paid), 0) FROM PAYMENTS p
     WHERE p.user_id = u.user_id
       AND p.payment_date >= ADD_MONTHS(SYSTIMESTAMP, -12)) AS total_paid_12m,

    -- Open maintenance requests
    (SELECT COUNT(*) FROM MAINTENANCE_REQUESTS mr
     WHERE mr.user_id = u.user_id
       AND mr.status IN ('OPEN', 'IN_PROGRESS')) AS open_maintenance_requests

FROM USERS u
WHERE u.status = 'ACTIVE';

COMMENT ON TABLE v_user_dashboard IS 
    'Customer dashboard view aggregating account status, billing, and maintenance information';
