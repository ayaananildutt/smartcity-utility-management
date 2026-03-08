-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 03_anomaly_detection.sql
-- Purpose: Statistical anomaly detection using z-scores and pattern analysis
-- Database: Oracle 19c+
-- ============================================================================

-- ============================================================================
-- VIEW: v_consumption_anomalies
-- Purpose: Detect unusual consumption spikes using statistical z-scores
--
-- Method:
--   1. Calculate rolling 90-reading historical average and stddev per meter
--   2. Compute z-score = (current - avg) / stddev
--   3. Flag readings where |z-score| > 3 (3-sigma rule)
-- ============================================================================

CREATE OR REPLACE VIEW v_consumption_anomalies AS
WITH consumption_stats AS (
    SELECT 
        r.reading_id,
        r.meter_id,
        r.reading_date,
        r.consumption_value,
        r.quality_flag,

        -- Historical average over last 90 readings (excluding current)
        AVG(r.consumption_value) OVER (
            PARTITION BY r.meter_id
            ORDER BY r.reading_date
            ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING
        ) AS historical_avg,

        -- Historical standard deviation over last 90 readings
        STDDEV(r.consumption_value) OVER (
            PARTITION BY r.meter_id
            ORDER BY r.reading_date
            ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING
        ) AS historical_stddev,

        -- Count of historical readings (to ensure statistical significance)
        COUNT(r.consumption_value) OVER (
            PARTITION BY r.meter_id
            ORDER BY r.reading_date
            ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING
        ) AS historical_count
    FROM READINGS r
)
SELECT 
    cs.reading_id,
    cs.meter_id,
    m.meter_serial,
    u.user_id,
    u.full_name,
    u.email,
    u.city_zone,
    m.utility_type,
    cs.reading_date,
    cs.consumption_value,
    ROUND(cs.historical_avg, 2)    AS historical_avg,
    ROUND(cs.historical_stddev, 2) AS historical_stddev,
    cs.historical_count,

    -- Z-Score: measures how many standard deviations from the mean
    ROUND(
        (cs.consumption_value - cs.historical_avg) / 
        NULLIF(cs.historical_stddev, 0), 2
    ) AS z_score,

    -- Severity classification
    CASE 
        WHEN ABS((cs.consumption_value - cs.historical_avg) / 
             NULLIF(cs.historical_stddev, 0)) > 5 THEN 'CRITICAL'
        WHEN ABS((cs.consumption_value - cs.historical_avg) / 
             NULLIF(cs.historical_stddev, 0)) > 4 THEN 'HIGH'
        WHEN ABS((cs.consumption_value - cs.historical_avg) / 
             NULLIF(cs.historical_stddev, 0)) > 3 THEN 'MEDIUM'
        ELSE 'NORMAL'
    END AS anomaly_severity,

    -- Direction of anomaly
    CASE 
        WHEN (cs.consumption_value - cs.historical_avg) / 
             NULLIF(cs.historical_stddev, 0) > 3 THEN 'SPIKE'
        WHEN (cs.consumption_value - cs.historical_avg) / 
             NULLIF(cs.historical_stddev, 0) < -3 THEN 'DROP'
        ELSE 'NORMAL'
    END AS anomaly_direction,

    cs.quality_flag

FROM consumption_stats cs
JOIN METERS m ON cs.meter_id = m.meter_id
JOIN USERS u ON m.user_id = u.user_id
WHERE cs.historical_count >= 10              -- Need minimum data points
  AND cs.historical_stddev IS NOT NULL
  AND cs.historical_stddev > 0
  AND ABS(
        (cs.consumption_value - cs.historical_avg) / 
        cs.historical_stddev
      ) > 3;

COMMENT ON TABLE v_consumption_anomalies IS 
    'Statistical anomaly detection view using z-scores to identify unusual consumption patterns';

-- ============================================================================
-- VIEW: v_meter_health_report
-- Purpose: Monitor meter health based on reading patterns
-- ============================================================================

CREATE OR REPLACE VIEW v_meter_health_report AS
SELECT
    m.meter_id,
    m.meter_serial,
    m.utility_type,
    m.meter_status,
    m.installation_date,
    m.last_maintenance_date,
    u.full_name AS owner_name,
    u.city_zone,

    -- Days since last maintenance
    TRUNC(SYSDATE) - NVL(m.last_maintenance_date, m.installation_date) 
        AS days_since_maintenance,

    -- Total readings count
    (SELECT COUNT(*) FROM READINGS r 
     WHERE r.meter_id = m.meter_id) AS total_readings,

    -- Last reading date
    (SELECT MAX(r.reading_date) FROM READINGS r 
     WHERE r.meter_id = m.meter_id) AS last_reading_date,

    -- Days since last reading (potential connectivity issue)
    TRUNC(SYSDATE) - CAST(
        (SELECT MAX(r.reading_date) FROM READINGS r 
         WHERE r.meter_id = m.meter_id) AS DATE
    ) AS days_since_last_reading,

    -- Anomaly count in last 30 days
    (SELECT COUNT(*) FROM READINGS r
     WHERE r.meter_id = m.meter_id
       AND r.quality_flag = 'ANOMALY'
       AND r.reading_date >= SYSDATE - 30) AS anomalies_last_30days,

    -- Open maintenance requests
    (SELECT COUNT(*) FROM MAINTENANCE_REQUESTS mr
     WHERE mr.meter_id = m.meter_id
       AND mr.status IN ('OPEN', 'IN_PROGRESS')) AS open_requests,

    -- Health score (lower = needs attention)
    CASE
        WHEN m.meter_status = 'DECOMMISSIONED' THEN 0
        WHEN m.meter_status = 'FAULTY' THEN 1
        WHEN TRUNC(SYSDATE) - CAST(
            (SELECT MAX(r.reading_date) FROM READINGS r 
             WHERE r.meter_id = m.meter_id) AS DATE) > 7 THEN 2
        WHEN (SELECT COUNT(*) FROM READINGS r
              WHERE r.meter_id = m.meter_id
                AND r.quality_flag = 'ANOMALY'
                AND r.reading_date >= SYSDATE - 30) > 5 THEN 3
        WHEN TRUNC(SYSDATE) - NVL(m.last_maintenance_date, m.installation_date) > 365 THEN 5
        ELSE 10
    END AS health_score

FROM METERS m
JOIN USERS u ON m.user_id = u.user_id;

COMMENT ON TABLE v_meter_health_report IS 
    'Meter health monitoring view tracking maintenance needs, connectivity, and anomaly rates';
