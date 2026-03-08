const express = require('express');
const cors = require('cors');
const path = require('path');
const { initDB, getDB } = require('./db');
const generateMonthlyBill = require('./billing-logic');

let db; // will be set after async init

async function startServer() {

    db = getDB();
    const app = express();
    app.use(cors());
    app.use(express.json());
    app.use(express.static(path.join(__dirname, '..', 'public')));

    // ============================================================================
    // DASHBOARD
    // ============================================================================
    app.get('/api/dashboard', (req, res) => {
        const users = db.prepare('SELECT COUNT(*) as c FROM users').get().c;
        const meters = db.prepare("SELECT COUNT(*) as c FROM meters WHERE meter_status='OPERATIONAL'").get().c;
        const revenue = db.prepare("SELECT COALESCE(SUM(total_amount),0) as v FROM invoices WHERE invoice_status != 'CANCELLED'").get().v;
        const pending = db.prepare("SELECT COUNT(*) as c FROM invoices WHERE invoice_status='PENDING'").get().c;
        const overdue = db.prepare("SELECT COUNT(*) as c FROM invoices WHERE invoice_status='OVERDUE'").get().c;

        const recentInvoices = db.prepare(`
        SELECT i.invoice_id, u.full_name, i.total_amount, i.invoice_status, i.generated_date, m.meter_serial
        FROM invoices i JOIN users u ON i.user_id=u.user_id JOIN meters m ON i.meter_id=m.meter_id
        ORDER BY i.generated_date DESC LIMIT 8
    `).all();

        const revenueByZone = db.prepare(`
        SELECT u.city_zone, SUM(i.total_amount) as revenue
        FROM invoices i JOIN users u ON i.user_id=u.user_id
        WHERE i.invoice_status != 'CANCELLED'
        GROUP BY u.city_zone
    `).all();

        const revenueByUtility = db.prepare(`
        SELECT m.utility_type, strftime('%Y-%m', i.billing_period_start) as month, SUM(i.total_amount) as revenue
        FROM invoices i JOIN meters m ON i.meter_id=m.meter_id
        WHERE i.invoice_status != 'CANCELLED'
        GROUP BY m.utility_type, month ORDER BY month
    `).all();

        const alerts = db.prepare(`
        SELECT mr.request_id, mr.priority, mr.request_type, mr.description, m.meter_serial, mr.created_date
        FROM maintenance_requests mr JOIN meters m ON mr.meter_id=m.meter_id
        WHERE mr.status IN ('OPEN','IN_PROGRESS') AND mr.priority IN ('HIGH','CRITICAL')
        ORDER BY CASE mr.priority WHEN 'CRITICAL' THEN 1 ELSE 2 END, mr.created_date DESC LIMIT 5
    `).all();

        res.json({ users, meters, revenue: Math.round(revenue * 100) / 100, pending, overdue, recentInvoices, revenueByZone, revenueByUtility, alerts });
    });

    // ============================================================================
    // USERS
    // ============================================================================
    app.get('/api/users', (req, res) => {
        const { search, zone, account_type, status, page = 1, limit = 10 } = req.query;
        let where = ['1=1'];
        const params = [];
        if (search) { where.push("(full_name LIKE ? OR email LIKE ?)"); params.push(`%${search}%`, `%${search}%`); }
        if (zone && zone !== 'All') { where.push("city_zone=?"); params.push(zone); }
        if (account_type && account_type !== 'All') { where.push("account_type=?"); params.push(account_type); }
        if (status && status !== 'All') { where.push("status=?"); params.push(status); }

        const total = db.prepare(`SELECT COUNT(*) as c FROM users WHERE ${where.join(' AND ')}`).get(...params).c;
        const offset = (page - 1) * limit;
        const users = db.prepare(`SELECT * FROM users WHERE ${where.join(' AND ')} ORDER BY user_id LIMIT ? OFFSET ?`).all(...params, +limit, offset);
        res.json({ users, total, page: +page, pages: Math.ceil(total / limit) });
    });

    app.get('/api/users/:id', (req, res) => {
        const user = db.prepare('SELECT * FROM users WHERE user_id=?').get(req.params.id);
        if (!user) return res.status(404).json({ error: 'User not found' });
        const meters = db.prepare('SELECT * FROM meters WHERE user_id=?').all(req.params.id);
        const invoices = db.prepare('SELECT * FROM invoices WHERE user_id=? ORDER BY generated_date DESC LIMIT 10').all(req.params.id);
        res.json({ user, meters, invoices });
    });

    // ============================================================================
    // METERS
    // ============================================================================
    app.get('/api/meters', (req, res) => {
        const { search, utility_type, status, zone } = req.query;
        let where = ['1=1'];
        const params = [];
        if (search) { where.push("m.meter_serial LIKE ?"); params.push(`%${search}%`); }
        if (utility_type && utility_type !== 'All') { where.push("m.utility_type=?"); params.push(utility_type); }
        if (status && status !== 'All') { where.push("m.meter_status=?"); params.push(status); }
        if (zone && zone !== 'All') { where.push("u.city_zone=?"); params.push(zone); }

        const meters = db.prepare(`
        SELECT m.*, u.full_name, u.city_zone,
            (SELECT MAX(r.reading_date) FROM readings r WHERE r.meter_id=m.meter_id) as last_reading_date,
            (SELECT r.consumption_value FROM readings r WHERE r.meter_id=m.meter_id ORDER BY r.reading_date DESC LIMIT 1) as last_reading_value,
            (SELECT SUM(r.consumption_value) FROM readings r WHERE r.meter_id=m.meter_id) as total_cumulative_usage,
            (SELECT COUNT(*) FROM readings r WHERE r.meter_id=m.meter_id AND r.quality_flag='ANOMALY') as anomaly_count,
            (SELECT COUNT(*) FROM maintenance_requests mr WHERE mr.meter_id=m.meter_id AND mr.status IN ('OPEN','IN_PROGRESS')) as open_requests
        FROM meters m JOIN users u ON m.user_id=u.user_id
        WHERE ${where.join(' AND ')}
        ORDER BY m.meter_id LIMIT 50
    `).all(...params);

        res.json({ meters });
    });

    app.get('/api/meters/stats', (req, res) => {
        const operational = db.prepare("SELECT COUNT(*) as c FROM meters WHERE meter_status='OPERATIONAL'").get().c;
        const faulty = db.prepare("SELECT COUNT(*) as c FROM meters WHERE meter_status='FAULTY'").get().c;
        const decommissioned = db.prepare("SELECT COUNT(*) as c FROM meters WHERE meter_status='DECOMMISSIONED'").get().c;
        res.json({ operational, faulty, decommissioned });
    });

    // ============================================================================
    // BILLING / INVOICES
    // ============================================================================
    app.get('/api/invoices', (req, res) => {
        const { status, utility_type, page = 1, limit = 10 } = req.query;
        let where = ['1=1'];
        const params = [];
        if (status && status !== 'All') { where.push("i.invoice_status=?"); params.push(status); }
        if (utility_type && utility_type !== 'All') { where.push("m.utility_type=?"); params.push(utility_type); }

        const total = db.prepare(`SELECT COUNT(*) as c FROM invoices i JOIN meters m ON i.meter_id=m.meter_id WHERE ${where.join(' AND ')}`).get(...params).c;
        const offset = (page - 1) * limit;
        const invoices = db.prepare(`
        SELECT i.*, u.full_name, m.meter_serial, m.utility_type
        FROM invoices i JOIN users u ON i.user_id=u.user_id JOIN meters m ON i.meter_id=m.meter_id
        WHERE ${where.join(' AND ')}
        ORDER BY i.generated_date DESC LIMIT ? OFFSET ?
    `).all(...params, +limit, offset);
        res.json({ invoices, total, page: +page, pages: Math.ceil(total / limit) });
    });

    app.get('/api/invoices/stats', (req, res) => {
        const billed = db.prepare("SELECT COALESCE(SUM(total_amount),0) as v FROM invoices WHERE invoice_status!='CANCELLED'").get().v;
        const collected = db.prepare("SELECT COALESCE(SUM(total_amount),0) as v FROM invoices WHERE invoice_status='PAID'").get().v;
        const pending = db.prepare("SELECT COALESCE(SUM(total_amount),0) as v FROM invoices WHERE invoice_status='PENDING'").get().v;
        const overdue = db.prepare("SELECT COALESCE(SUM(total_amount),0) as v FROM invoices WHERE invoice_status='OVERDUE'").get().v;
        res.json({ billed: Math.round(billed * 100) / 100, collected: Math.round(collected * 100) / 100, pending: Math.round(pending * 100) / 100, overdue: Math.round(overdue * 100) / 100 });
    });

    app.post('/api/invoices/generate', (req, res) => {
        try {
            const { meter_id, billing_month } = req.body;
            const result = generateMonthlyBill(db, meter_id, billing_month || new Date());
            res.json({ success: true, ...result });
        } catch (e) {
            res.status(400).json({ error: e.message });
        }
    });

    // ============================================================================
    // PAYMENTS
    // ============================================================================
    app.post('/api/payments', (req, res) => {
        try {
            const { invoice_id, amount, method, transaction_ref } = req.body;
            const inv = db.prepare('SELECT * FROM invoices WHERE invoice_id=?').get(invoice_id);
            if (!inv) return res.status(404).json({ error: 'Invoice not found' });
            if (inv.invoice_status === 'PAID') return res.status(400).json({ error: 'Invoice already paid' });
            if (amount <= 0) return res.status(400).json({ error: 'Amount must be positive' });

            const paid = db.prepare('SELECT COALESCE(SUM(amount_paid),0) as v FROM payments WHERE invoice_id=?').get(invoice_id).v;
            const remaining = inv.total_amount - paid;
            if (amount > remaining + 0.01) return res.status(400).json({ error: `Amount exceeds remaining balance $${remaining.toFixed(2)}` });

            db.prepare(`INSERT INTO payments (invoice_id,user_id,amount_paid,payment_method,transaction_ref) VALUES (?,?,?,?,?)`)
                .run(invoice_id, inv.user_id, amount, method, transaction_ref);

            db.prepare(`UPDATE users SET outstanding_balance = MAX(0, outstanding_balance - ?), updated_at=datetime('now') WHERE user_id=?`).run(amount, inv.user_id);

            if (paid + amount >= inv.total_amount - 0.01) {
                db.prepare(`UPDATE invoices SET invoice_status='PAID', payment_date=date('now') WHERE invoice_id=?`).run(invoice_id);
            }

            db.prepare(`INSERT INTO audit_log (table_name,operation_type,record_id,new_values) VALUES ('payments','INSERT',?,?)`).run(invoice_id, `amount=${amount},method=${method}`);
            res.json({ success: true, message: 'Payment processed' });
        } catch (e) {
            res.status(400).json({ error: e.message });
        }
    });

    app.get('/api/payments', (req, res) => {
        const payments = db.prepare(`
        SELECT p.*, u.full_name, i.total_amount as invoice_total
        FROM payments p JOIN users u ON p.user_id=u.user_id JOIN invoices i ON p.invoice_id=i.invoice_id
        ORDER BY p.payment_date DESC LIMIT 50
    `).all();
        res.json({ payments });
    });

    // ============================================================================
    // ANALYTICS
    // ============================================================================
    app.get('/api/analytics/consumption', (req, res) => {
        const trends = db.prepare(`
        SELECT m.utility_type, strftime('%Y-%m', r.reading_date) as month,
            AVG(r.consumption_value) as avg_val, SUM(r.consumption_value) as total_val, COUNT(*) as cnt
        FROM readings r JOIN meters m ON r.meter_id=m.meter_id
        GROUP BY m.utility_type, month ORDER BY month
    `).all();

        const byZone = db.prepare(`
        SELECT u.city_zone, m.utility_type, SUM(r.consumption_value) as total
        FROM readings r JOIN meters m ON r.meter_id=m.meter_id JOIN users u ON m.user_id=u.user_id
        GROUP BY u.city_zone, m.utility_type
    `).all();

        const topConsumers = db.prepare(`
        SELECT u.user_id, u.full_name, u.city_zone, m.utility_type,
            SUM(r.consumption_value) as total_consumption
        FROM readings r JOIN meters m ON r.meter_id=m.meter_id JOIN users u ON m.user_id=u.user_id
        GROUP BY u.user_id, m.utility_type
        ORDER BY total_consumption DESC LIMIT 10
    `).all();

        res.json({ trends, byZone, topConsumers });
    });

    app.get('/api/analytics/anomalies', (req, res) => {
        // Simplified anomaly detection using reading deviation
        const anomalies = db.prepare(`
        SELECT r.reading_id, r.meter_id, m.meter_serial, u.full_name, u.city_zone,
            m.utility_type, r.reading_date, r.consumption_value, r.quality_flag
        FROM readings r JOIN meters m ON r.meter_id=m.meter_id JOIN users u ON m.user_id=u.user_id
        WHERE r.quality_flag = 'ANOMALY'
        ORDER BY r.reading_date DESC LIMIT 20
    `).all();
        res.json({ anomalies });
    });

    app.get('/api/analytics/revenue', (req, res) => {
        const rev = db.prepare(`
        SELECT strftime('%Y-%m', i.billing_period_start) as month, m.utility_type, u.city_zone,
            SUM(i.total_amount) as revenue, SUM(i.base_amount) as base, SUM(i.tax_amount) as tax, COUNT(*) as cnt
        FROM invoices i JOIN meters m ON i.meter_id=m.meter_id JOIN users u ON i.user_id=u.user_id
        WHERE i.invoice_status != 'CANCELLED'
        GROUP BY month, m.utility_type, u.city_zone ORDER BY month
    `).all();
        res.json({ revenue: rev });
    });

    app.get('/api/analytics/collection', (req, res) => {
        const data = db.prepare(`
        SELECT strftime('%Y-%m', billing_period_start) as month,
            SUM(CASE WHEN invoice_status='PAID' THEN total_amount ELSE 0 END) as collected,
            SUM(CASE WHEN invoice_status='PENDING' THEN total_amount ELSE 0 END) as pending,
            SUM(CASE WHEN invoice_status='OVERDUE' THEN total_amount ELSE 0 END) as overdue,
            SUM(total_amount) as total
        FROM invoices WHERE invoice_status!='CANCELLED'
        GROUP BY month ORDER BY month
    `).all();
        res.json({ collection: data });
    });

    // ============================================================================
    // MAINTENANCE
    // ============================================================================
    app.get('/api/maintenance', (req, res) => {
        const { priority, status, type } = req.query;
        let where = ['1=1'];
        const params = [];
        if (priority && priority !== 'All') { where.push("mr.priority=?"); params.push(priority); }
        if (status && status !== 'All') { where.push("mr.status=?"); params.push(status); }
        if (type && type !== 'All') { where.push("mr.request_type=?"); params.push(type); }

        const requests = db.prepare(`
        SELECT mr.*, m.meter_serial, m.utility_type, u.full_name
        FROM maintenance_requests mr JOIN meters m ON mr.meter_id=m.meter_id JOIN users u ON mr.user_id=u.user_id
        WHERE ${where.join(' AND ')}
        ORDER BY CASE mr.priority WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2 WHEN 'MEDIUM' THEN 3 ELSE 4 END, mr.created_date DESC
    `).all(...params);

        const stats = {
            open: db.prepare("SELECT COUNT(*) as c FROM maintenance_requests WHERE status='OPEN'").get().c,
            in_progress: db.prepare("SELECT COUNT(*) as c FROM maintenance_requests WHERE status='IN_PROGRESS'").get().c,
            resolved: db.prepare("SELECT COUNT(*) as c FROM maintenance_requests WHERE status='RESOLVED'").get().c,
            critical: db.prepare("SELECT COUNT(*) as c FROM maintenance_requests WHERE priority='CRITICAL' AND status IN ('OPEN','IN_PROGRESS')").get().c,
        };

        res.json({ requests, stats });
    });

    app.post('/api/maintenance', (req, res) => {
        const { meter_id, description, priority, request_type } = req.body;
        const meter = db.prepare('SELECT user_id FROM meters WHERE meter_id=?').get(meter_id);
        if (!meter) return res.status(404).json({ error: 'Meter not found' });
        const r = db.prepare(`INSERT INTO maintenance_requests (meter_id,user_id,request_type,description,priority) VALUES (?,?,?,?,?)`)
            .run(meter_id, meter.user_id, request_type, description, priority || 'MEDIUM');
        res.json({ success: true, requestId: r.lastInsertRowid });
    });

    app.patch('/api/maintenance/:id', (req, res) => {
        const { status } = req.body;
        const resolved = status === 'RESOLVED' ? ", resolved_date=datetime('now')" : '';
        db.prepare(`UPDATE maintenance_requests SET status=?${resolved} WHERE request_id=?`).run(status, req.params.id);
        res.json({ success: true });
    });

    // ============================================================================
    // DATABASE EXPLORER
    // ============================================================================
    app.get('/api/db/tables', (req, res) => {
        try {
            // Get all user tables (exclude sqlite internal tables)
            const tables = db.prepare("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' ORDER BY name").all();
            const result = tables.map(t => {
                const rowCount = db.prepare(`SELECT COUNT(*) as c FROM "${t.name}"`).get().c;
                const columns = db.prepare(`PRAGMA table_info("${t.name}")`).all();
                return { name: t.name, rowCount, columnCount: columns.length };
            });
            res.json({ tables: result });
        } catch (e) {
            res.status(500).json({ error: e.message });
        }
    });

    app.get('/api/db/table/:name', (req, res) => {
        try {
            const tableName = req.params.name;
            // Validate table name exists to prevent injection
            const exists = db.prepare("SELECT name FROM sqlite_master WHERE type='table' AND name=?").get(tableName);
            if (!exists) return res.status(404).json({ error: 'Table not found' });

            const columns = db.prepare(`PRAGMA table_info("${tableName}")`).all();
            const rowCount = db.prepare(`SELECT COUNT(*) as c FROM "${tableName}"`).get().c;
            const rows = db.prepare(`SELECT * FROM "${tableName}" LIMIT 50`).all();
            res.json({ table: tableName, columns, rowCount, rows });
        } catch (e) {
            res.status(500).json({ error: e.message });
        }
    });

    app.post('/api/db/query', (req, res) => {
        try {
            let { sql } = req.body;
            if (!sql || !sql.trim()) return res.status(400).json({ error: 'No SQL query provided' });
            sql = sql.trim();

            // Only allow SELECT statements
            const firstWord = sql.split(/\s+/)[0].toUpperCase();
            const blocked = ['INSERT', 'UPDATE', 'DELETE', 'DROP', 'ALTER', 'CREATE', 'REPLACE', 'TRUNCATE', 'ATTACH', 'DETACH'];
            if (blocked.includes(firstWord)) {
                return res.status(403).json({ error: `${firstWord} statements are not allowed. Only SELECT queries are permitted.` });
            }
            if (firstWord !== 'SELECT' && firstWord !== 'PRAGMA' && firstWord !== 'EXPLAIN' && firstWord !== 'WITH') {
                return res.status(403).json({ error: 'Only SELECT, PRAGMA, EXPLAIN, and WITH queries are allowed.' });
            }

            // Add LIMIT if not present (for safety)
            if (firstWord === 'SELECT' && !/\bLIMIT\b/i.test(sql)) {
                sql = sql.replace(/;?\s*$/, '') + ' LIMIT 200';
            }

            const startTime = Date.now();
            const stmt = db.prepare(sql);
            const rows = stmt.all();
            const elapsed = Date.now() - startTime;
            const columns = rows.length > 0 ? Object.keys(rows[0]) : [];

            res.json({ columns, rows, rowCount: rows.length, elapsed });
        } catch (e) {
            res.status(400).json({ error: e.message });
        }
    });

    // ============================================================================
    // AUDIT LOG
    // ============================================================================
    app.get('/api/audit', (req, res) => {
        const logs = db.prepare('SELECT * FROM audit_log ORDER BY changed_at DESC LIMIT 50').all();
        res.json({ logs });
    });

    // ============================================================================
    // SPA fallback
    // ============================================================================
    app.get('*', (req, res) => {
        res.sendFile(path.join(__dirname, '..', 'public', 'index.html'));
    });

    const PORT = process.env.PORT || 3000;
    app.listen(PORT, () => {
        console.log(`\n🏙️  Smart City Utility Management System`);
        console.log(`📍 Running at http://localhost:${PORT}`);
        console.log(`📊 Database ready with sample data\n`);
    });

} // end startServer

// Initialize DB then start server
initDB().then(() => startServer()).catch(err => {
    console.error('Failed to start:', err);
    process.exit(1);
});
