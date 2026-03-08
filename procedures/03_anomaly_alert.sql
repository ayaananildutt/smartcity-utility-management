-- ============================================================================
-- SMART CITY UTILITY MANAGEMENT SYSTEM
-- File: 03_anomaly_alert.sql
-- Purpose: Real-time anomaly detection and alerting procedure
-- Database: Oracle 19c+
-- ============================================================================

CREATE OR REPLACE PROCEDURE check_consumption_anomalies(
    p_days_lookback IN NUMBER DEFAULT 30,
    p_z_threshold   IN NUMBER DEFAULT 3
) AS
    -- ========================================================================
    -- Purpose: Scan recent readings for anomalous consumption spikes
    --
    -- Logic:
    --   1. For each meter, compute historical average and standard deviation
    --      over the last 90 readings
    --   2. Calculate z-score for each recent reading
    --   3. Flag readings with |z-score| > threshold as anomalies
    --   4. Update quality_flag on flagged readings
    --   5. Output alert details
    --
    -- Parameters:
    --   p_days_lookback - How many days back to scan for anomalies (default 30)
    --   p_z_threshold   - Z-score threshold for anomaly detection (default 3)
    -- ========================================================================

    v_anomaly_count NUMBER := 0;
    v_alert_msg     VARCHAR2(500);

    -- Cursor to find anomalous readings using statistical analysis
    CURSOR anomaly_cursor IS
        WITH consumption_stats AS (
            SELECT 
                r.reading_id,
                r.meter_id,
                r.reading_date,
                r.consumption_value,
                r.quality_flag,
                AVG(r.consumption_value) OVER (
                    PARTITION BY r.meter_id
                    ORDER BY r.reading_date
                    ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING
                ) AS historical_avg,
                STDDEV(r.consumption_value) OVER (
                    PARTITION BY r.meter_id
                    ORDER BY r.reading_date
                    ROWS BETWEEN 90 PRECEDING AND 1 PRECEDING
                ) AS historical_stddev
            FROM READINGS r
        )
        SELECT 
            cs.reading_id,
            cs.meter_id,
            m.meter_serial,
            u.full_name,
            u.email,
            u.city_zone,
            m.utility_type,
            cs.reading_date,
            cs.consumption_value,
            cs.historical_avg,
            cs.historical_stddev,
            ROUND(
                (cs.consumption_value - cs.historical_avg) / 
                NULLIF(cs.historical_stddev, 0), 2
            ) AS z_score
        FROM consumption_stats cs
        JOIN METERS m ON cs.meter_id = m.meter_id
        JOIN USERS u ON m.user_id = u.user_id
        WHERE cs.reading_date >= SYSDATE - p_days_lookback
          AND cs.historical_avg IS NOT NULL
          AND cs.historical_stddev IS NOT NULL
          AND cs.historical_stddev > 0
          AND ABS(
                (cs.consumption_value - cs.historical_avg) / 
                cs.historical_stddev
              ) > p_z_threshold
          AND cs.quality_flag = 'VALID'  -- Only flag readings not already flagged
        ORDER BY ABS(
            (cs.consumption_value - cs.historical_avg) / 
            cs.historical_stddev
        ) DESC;

BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Consumption Anomaly Detection Report ===');
    DBMS_OUTPUT.PUT_LINE('Scan Period:   Last ' || p_days_lookback || ' days');
    DBMS_OUTPUT.PUT_LINE('Z-Score Threshold: ' || p_z_threshold);
    DBMS_OUTPUT.PUT_LINE('Scan Time:     ' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('');

    FOR anomaly_rec IN anomaly_cursor LOOP
        v_anomaly_count := v_anomaly_count + 1;

        -- Update the reading's quality flag to ANOMALY
        UPDATE READINGS
        SET    quality_flag = 'ANOMALY'
        WHERE  reading_id = anomaly_rec.reading_id
          AND  reading_date = anomaly_rec.reading_date;

        -- Build alert message
        v_alert_msg := 'ALERT #' || v_anomaly_count || 
                       ' | Meter: ' || anomaly_rec.meter_serial ||
                       ' | User: ' || anomaly_rec.full_name ||
                       ' | Zone: ' || anomaly_rec.city_zone ||
                       ' | Type: ' || anomaly_rec.utility_type ||
                       ' | Value: ' || anomaly_rec.consumption_value ||
                       ' | Avg: ' || ROUND(anomaly_rec.historical_avg, 2) ||
                       ' | Z-Score: ' || anomaly_rec.z_score;

        DBMS_OUTPUT.PUT_LINE(v_alert_msg);

        -- Auto-create maintenance request for severe anomalies (z > 5)
        IF ABS(anomaly_rec.z_score) > 5 THEN
            INSERT INTO MAINTENANCE_REQUESTS (
                meter_id, user_id, request_type, description,
                priority, status
            )
            SELECT 
                anomaly_rec.meter_id,
                u.user_id,
                'ANOMALY_INVESTIGATION',
                'Auto-generated: Severe consumption anomaly detected. ' ||
                'Z-Score: ' || anomaly_rec.z_score ||
                ' | Value: ' || anomaly_rec.consumption_value ||
                ' | Historical Avg: ' || ROUND(anomaly_rec.historical_avg, 2),
                'HIGH',
                'OPEN'
            FROM USERS u
            JOIN METERS m ON u.user_id = m.user_id
            WHERE m.meter_id = anomaly_rec.meter_id
              AND ROWNUM = 1;

            DBMS_OUTPUT.PUT_LINE('  >> Maintenance request auto-created (severity HIGH)');
        END IF;
    END LOOP;

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('Total Anomalies Detected: ' || v_anomaly_count);
    IF v_anomaly_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Status: All readings within normal parameters.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Status: ' || v_anomaly_count || 
                             ' anomalies flagged for review.');
    END IF;
    DBMS_OUTPUT.PUT_LINE('============================================');

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('ERROR during anomaly detection: ' || SQLERRM);
        RAISE_APPLICATION_ERROR(-20020, 
            'Anomaly detection failed: ' || SQLERRM);
END;
/
