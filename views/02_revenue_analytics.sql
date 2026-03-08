-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 02_revenue_analytics.sql
-- Purpose: Revenue breakdown and financial analytics queries
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- VIEW: v_revenue_by_zone_utility
-- Purpose: Monthly revenue breakdown by utility type and city zone
-- 
-- Features:
--   - Revenue aggregation with tax breakdown
--   - Percentage of monthly revenue per segment
--   - Year-over-year comparison capability
-- ============================================================================

CREATE OR REPLACE VIEW v_revenue_by_zone_utility AS
SELECT 
    TRUNC(i.billing_period_start, 'MM')      AS billing_month,
    u.city_zone,
    m.utility_type,
    u.account_type,
    COUNT(DISTINCT i.invoice_id)             AS total_invoices,
    COUNT(DISTINCT i.user_id)                AS unique_customers,
    SUM(i.consumption_total)                 AS total_consumption,
    SUM(i.base_amount)                       AS gross_revenue,
    SUM(i.tax_amount)                        AS tax_collected,
    SUM(i.total_amount)                      AS total_revenue,
    AVG(i.total_amount)                      AS avg_bill_amount,
    MIN(i.total_amount)                      AS min_bill_amount,
    MAX(i.total_amount)                      AS max_bill_amount,
    MEDIAN(i.total_amount)                   AS median_bill_amount,

    -- Percentage of monthly total revenue contributed by this segment
    RATIO_TO_REPORT(SUM(i.total_amount)) OVER (
        PARTITION BY TRUNC(i.billing_period_start, 'MM')
    ) * 100 AS pct_of_monthly_revenue,

    -- Cumulative revenue within the month (running total by zone)
    SUM(SUM(i.total_amount)) OVER (
        PARTITION BY TRUNC(i.billing_period_start, 'MM')
        ORDER BY SUM(i.total_amount) DESC
        ROWS UNBOUNDED PRECEDING
    ) AS cumulative_revenue

FROM   INVOICES i
JOIN   METERS m ON i.meter_id = m.meter_id
JOIN   USERS u ON i.user_id = u.user_id
WHERE  i.invoice_status != 'CANCELLED'
GROUP BY TRUNC(i.billing_period_start, 'MM'), 
         u.city_zone, 
         m.utility_type, 
         u.account_type;

COMMENT ON TABLE v_revenue_by_zone_utility IS 
    'Monthly revenue analytics broken down by zone, utility type, and account type';

-- ============================================================================
-- VIEW: v_collection_efficiency
-- Purpose: Track payment collection rates and outstanding amounts
-- ============================================================================

CREATE OR REPLACE VIEW v_collection_efficiency AS
SELECT
    TRUNC(i.billing_period_start, 'MM')      AS billing_month,
    m.utility_type,
    u.city_zone,

    -- Total invoices and amounts
    COUNT(i.invoice_id)                      AS total_invoices,
    SUM(i.total_amount)                      AS total_billed,

    -- Paid invoices
    SUM(CASE WHEN i.invoice_status = 'PAID' 
             THEN i.total_amount ELSE 0 END) AS total_collected,

    -- Overdue invoices
    SUM(CASE WHEN i.invoice_status = 'OVERDUE' 
             THEN i.total_amount ELSE 0 END) AS total_overdue,

    -- Pending invoices 
    SUM(CASE WHEN i.invoice_status = 'PENDING' 
             THEN i.total_amount ELSE 0 END) AS total_pending,

    -- Collection rate percentage
    ROUND(
        SUM(CASE WHEN i.invoice_status = 'PAID' THEN i.total_amount ELSE 0 END) /
        NULLIF(SUM(i.total_amount), 0) * 100, 2
    ) AS collection_rate_pct,

    -- Average days to payment (for paid invoices)
    AVG(CASE WHEN i.payment_date IS NOT NULL 
             THEN i.payment_date - CAST(i.generated_date AS DATE) 
             ELSE NULL END) AS avg_days_to_pay

FROM   INVOICES i
JOIN   METERS m ON i.meter_id = m.meter_id
JOIN   USERS u ON i.user_id = u.user_id
WHERE  i.invoice_status != 'CANCELLED'
GROUP BY TRUNC(i.billing_period_start, 'MM'), 
         m.utility_type, 
         u.city_zone;

COMMENT ON TABLE v_collection_efficiency IS 
    'Payment collection analytics tracking billing, payment rates, and overdue amounts';

-- ============================================================================
-- QUERY: Top Revenue Generating Zones (standalone analytical query)
-- Purpose: Identify highest revenue zones with trend analysis
-- ============================================================================

-- Usage: Run this query directly for ad-hoc analysis
/*
SELECT 
    u.city_zone,
    TRUNC(i.billing_period_start, 'MM') AS month,
    SUM(i.total_amount) AS monthly_revenue,
    LAG(SUM(i.total_amount)) OVER (
        PARTITION BY u.city_zone 
        ORDER BY TRUNC(i.billing_period_start, 'MM')
    ) AS prev_month_revenue,
    ROUND(
        (SUM(i.total_amount) - LAG(SUM(i.total_amount)) OVER (
            PARTITION BY u.city_zone 
            ORDER BY TRUNC(i.billing_period_start, 'MM')
        )) / NULLIF(LAG(SUM(i.total_amount)) OVER (
            PARTITION BY u.city_zone 
            ORDER BY TRUNC(i.billing_period_start, 'MM')
        ), 0) * 100, 2
    ) AS month_over_month_growth_pct
FROM INVOICES i
JOIN USERS u ON i.user_id = u.user_id
WHERE i.invoice_status != 'CANCELLED'
GROUP BY u.city_zone, TRUNC(i.billing_period_start, 'MM')
ORDER BY month DESC, monthly_revenue DESC;
*/
