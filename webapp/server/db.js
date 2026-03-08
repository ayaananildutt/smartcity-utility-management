const initSqlJs = require('sql.js');
const fs = require('fs');
const path = require('path');

const DB_PATH = path.join(__dirname, '..', 'smartcity.db');
let db = null;

async function initDB() {
    const SQL = await initSqlJs();
    if (fs.existsSync(DB_PATH)) {
        const buf = fs.readFileSync(DB_PATH);
        db = new SQL.Database(buf);
    } else {
        db = new SQL.Database();
    }

    db.run(`
CREATE TABLE IF NOT EXISTS users (
    user_id INTEGER PRIMARY KEY AUTOINCREMENT,
    full_name TEXT NOT NULL, email TEXT UNIQUE NOT NULL, ssn TEXT UNIQUE NOT NULL,
    phone TEXT, address TEXT, city_zone TEXT NOT NULL,
    account_type TEXT CHECK (account_type IN ('RESIDENTIAL','COMMERCIAL','INDUSTRIAL')),
    outstanding_balance REAL DEFAULT 0,
    registration_date TEXT DEFAULT (date('now')),
    status TEXT DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE','SUSPENDED','CLOSED')),
    created_at TEXT DEFAULT (datetime('now')), updated_at TEXT DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS meters (
    meter_id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL, meter_serial TEXT UNIQUE NOT NULL,
    utility_type TEXT NOT NULL CHECK (utility_type IN ('WATER','GAS','ELECTRICITY')),
    installation_date TEXT NOT NULL, last_maintenance_date TEXT,
    meter_status TEXT DEFAULT 'OPERATIONAL' CHECK (meter_status IN ('OPERATIONAL','FAULTY','DECOMMISSIONED')),
    location_lat REAL, location_long REAL, manufacturer TEXT, model TEXT,
    FOREIGN KEY (user_id) REFERENCES users(user_id) ON DELETE CASCADE
);
CREATE TABLE IF NOT EXISTS readings (
    reading_id INTEGER PRIMARY KEY AUTOINCREMENT,
    meter_id INTEGER NOT NULL, reading_date TEXT NOT NULL,
    consumption_value REAL NOT NULL CHECK (consumption_value >= 0),
    unit_of_measure TEXT NOT NULL,
    reading_type TEXT DEFAULT 'AUTOMATED' CHECK (reading_type IN ('AUTOMATED','MANUAL','ESTIMATED')),
    temperature REAL,
    quality_flag TEXT DEFAULT 'VALID' CHECK (quality_flag IN ('VALID','ANOMALY','CORRECTED')),
    FOREIGN KEY (meter_id) REFERENCES meters(meter_id)
);
CREATE TABLE IF NOT EXISTS bill_rates (
    rate_id INTEGER PRIMARY KEY AUTOINCREMENT,
    utility_type TEXT NOT NULL, account_type TEXT,
    tier_level INTEGER NOT NULL, min_consumption REAL NOT NULL,
    max_consumption REAL, rate_per_unit REAL NOT NULL,
    effective_from TEXT NOT NULL, effective_to TEXT, tax_percentage REAL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS invoices (
    invoice_id INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL, meter_id INTEGER NOT NULL,
    billing_period_start TEXT NOT NULL, billing_period_end TEXT NOT NULL,
    consumption_total REAL NOT NULL, base_amount REAL NOT NULL,
    tax_amount REAL NOT NULL, total_amount REAL NOT NULL,
    invoice_status TEXT DEFAULT 'PENDING' CHECK (invoice_status IN ('PENDING','PAID','OVERDUE','CANCELLED')),
    generated_date TEXT DEFAULT (datetime('now')), due_date TEXT NOT NULL, payment_date TEXT,
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (meter_id) REFERENCES meters(meter_id)
);
CREATE TABLE IF NOT EXISTS payments (
    payment_id INTEGER PRIMARY KEY AUTOINCREMENT,
    invoice_id INTEGER NOT NULL, user_id INTEGER NOT NULL,
    amount_paid REAL NOT NULL CHECK (amount_paid > 0),
    payment_date TEXT DEFAULT (datetime('now')),
    payment_method TEXT, transaction_ref TEXT,
    FOREIGN KEY (invoice_id) REFERENCES invoices(invoice_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id)
);
CREATE TABLE IF NOT EXISTS audit_log (
    audit_id INTEGER PRIMARY KEY AUTOINCREMENT,
    table_name TEXT NOT NULL, operation_type TEXT, record_id INTEGER,
    old_values TEXT, new_values TEXT, changed_by TEXT DEFAULT 'admin',
    changed_at TEXT DEFAULT (datetime('now'))
);
CREATE TABLE IF NOT EXISTS maintenance_requests (
    request_id INTEGER PRIMARY KEY AUTOINCREMENT,
    meter_id INTEGER NOT NULL, user_id INTEGER NOT NULL,
    request_type TEXT NOT NULL, description TEXT,
    priority TEXT DEFAULT 'MEDIUM' CHECK (priority IN ('LOW','MEDIUM','HIGH','CRITICAL')),
    status TEXT DEFAULT 'OPEN' CHECK (status IN ('OPEN','IN_PROGRESS','RESOLVED','CANCELLED')),
    created_date TEXT DEFAULT (datetime('now')), resolved_date TEXT,
    assigned_technician TEXT,
    FOREIGN KEY (meter_id) REFERENCES meters(meter_id),
    FOREIGN KEY (user_id) REFERENCES users(user_id)
);
    `);

    try {
        db.run(`CREATE INDEX IF NOT EXISTS idx_meters_user ON meters(user_id)`);
        db.run(`CREATE INDEX IF NOT EXISTS idx_readings_meter ON readings(meter_id, reading_date)`);
        db.run(`CREATE INDEX IF NOT EXISTS idx_invoices_user ON invoices(user_id)`);
        db.run(`CREATE INDEX IF NOT EXISTS idx_payments_invoice ON payments(invoice_id)`);
    } catch (e) { }

    const count = db.exec("SELECT COUNT(*) as c FROM users")[0]?.values[0][0] || 0;
    if (count === 0) seedData();

    // Auto-update past-due pending invoices to overdue on startup to maintain data consistency
    db.run(`UPDATE invoices SET invoice_status='OVERDUE' WHERE invoice_status='PENDING' AND due_date < date('now')`);
    // Recalculate balances
    db.run("UPDATE users SET outstanding_balance = COALESCE((SELECT SUM(total_amount) FROM invoices WHERE invoices.user_id = users.user_id AND invoice_status IN ('PENDING','OVERDUE')), 0)");

    save();
    return db;
}

function save() {
    const data = db.export();
    fs.writeFileSync(DB_PATH, Buffer.from(data));
}

function seedData() {
    console.log('🌱 Seeding comprehensive database...');

    // ========== USERS (100) with diverse statuses ==========
    const firstNames = ['James', 'Maria', 'Robert', 'Sarah', 'Michael', 'Jennifer', 'David', 'Lisa', 'Thomas', 'Emily',
        'Daniel', 'Jessica', 'Andrew', 'Amanda', 'Joshua', 'Stephanie', 'Christopher', 'Nicole', 'Matthew', 'Ashley',
        'Anthony', 'Elizabeth', 'Mark', 'Megan', 'Steven', 'Lauren'];
    const lastNames = ['Anderson', 'Garcia', 'Johnson', 'Williams', 'Brown', 'Davis', 'Miller', 'Wilson', 'Moore', 'Taylor',
        'Martinez', 'Robinson', 'Clark', 'Rodriguez', 'Lewis', 'Lee', 'Walker', 'Hall', 'Allen', 'Young'];
    const streets = ['Main Street', 'Oak Avenue', 'Park Drive', 'Elm Boulevard', 'Cedar Lane', 'Maple Court', 'Pine Road',
        'Birch Way', 'Walnut Circle', 'Cherry Terrace'];
    const zones = ['North Zone', 'South Zone', 'East Zone', 'West Zone'];
    const cities = ['Downtown', 'Riverside', 'Greenfield', 'Hillcrest', 'Sunnydale', 'Westport', 'Eastbury', 'Northgate'];

    for (let i = 1; i <= 100; i++) {
        const fn = firstNames[i % firstNames.length];
        const ln = lastNames[i % lastNames.length];
        const name = `${fn} ${ln}`;
        const email = `${fn.toLowerCase()}.${ln.toLowerCase()}${i}@smartcity.com`;
        const ssn = `${String((i * 7 + 100) % 900 + 100)}-${String((i * 3) % 90 + 10)}-${String((i * 13 + 1000) % 9000 + 1000)}`;
        const zone = zones[i % 4];
        const city = cities[i % 8];
        const accType = i <= 65 ? 'RESIDENTIAL' : (i <= 88 ? 'COMMERCIAL' : 'INDUSTRIAL');
        // Diverse statuses: 85 active, 10 suspended, 5 closed
        const status = i > 95 ? 'CLOSED' : (i > 85 ? 'SUSPENDED' : 'ACTIVE');
        const regDate = new Date(2022, (i * 3) % 12, (i % 28) + 1).toISOString().split('T')[0];
        const balance = status === 'CLOSED' ? 0 : Math.round((Math.random() * 500) * 100) / 100;

        db.run("INSERT INTO users (full_name,email,ssn,phone,address,city_zone,account_type,status,registration_date,outstanding_balance) VALUES (?,?,?,?,?,?,?,?,?,?)",
            [name, email, ssn, `+1-555-${String(100 + i).padStart(3, '0')}-${String(1000 + i * 7).slice(0, 4)}`,
                `${i * 10 + 100} ${streets[i % 10]}, ${city}`, zone, accType, status, regDate, balance]);
    }

    // ========== METERS (233) with diverse statuses ==========
    const waterMfrs = [['Siemens', 'HydroFlow-3000'], ['Honeywell', 'AquaSense-2500'], ['Itron', 'WaterPulse-X1'], ['Sensus', 'StreamMax-400']];
    const elecMfrs = [['Landis+Gyr', 'PowerGrid-X100'], ['Schneider', 'VoltMaster-PRO'], ['ABB', 'ElectraSense-E7'], ['GE', 'SmartWatt-500']];
    const gasMfrs = [['Elster', 'GasTrack-200'], ['Sensus', 'FlameGuard-300'], ['Itron', 'ThermoFlow-G5']];

    for (let i = 1; i <= 100; i++) {
        const baseDate = new Date(2021, (i * 2) % 12, (i % 28) + 1);
        const ds = baseDate.toISOString().split('T')[0];
        const lat = 40.7128 + (i % 50) * 0.002 - 0.05;
        const lng = -74.006 + (i % 50) * 0.002 - 0.05;

        // Water meter for everyone
        const wm = waterMfrs[i % waterMfrs.length];
        const wStatus = i === 15 || i === 42 ? 'FAULTY' : (i === 88 ? 'DECOMMISSIONED' : 'OPERATIONAL');
        db.run("INSERT INTO meters (user_id,meter_serial,utility_type,installation_date,manufacturer,model,location_lat,location_long,meter_status) VALUES (?,?,?,?,?,?,?,?,?)",
            [i, `WTR-${String(i).padStart(6, '0')}`, 'WATER', ds, wm[0], wm[1], lat, lng, wStatus]);

        // Electricity meter for everyone
        const em = elecMfrs[i % elecMfrs.length];
        const eStatus = i === 23 || i === 67 ? 'FAULTY' : (i === 95 ? 'DECOMMISSIONED' : 'OPERATIONAL');
        db.run("INSERT INTO meters (user_id,meter_serial,utility_type,installation_date,manufacturer,model,location_lat,location_long,meter_status) VALUES (?,?,?,?,?,?,?,?,?)",
            [i, `ELEC-${String(i).padStart(6, '0')}`, 'ELECTRICITY', ds, em[0], em[1], lat + 0.001, lng + 0.001, eStatus]);

        // Gas meter for every 3rd user
        if (i % 3 === 0) {
            const gm = gasMfrs[i % gasMfrs.length];
            const gStatus = i === 66 ? 'FAULTY' : 'OPERATIONAL';
            db.run("INSERT INTO meters (user_id,meter_serial,utility_type,installation_date,manufacturer,model,location_lat,location_long,meter_status) VALUES (?,?,?,?,?,?,?,?,?)",
                [i, `GAS-${String(i).padStart(6, '0')}`, 'GAS', ds, gm[0], gm[1], lat - 0.001, lng - 0.001, gStatus]);
        }
    }

    // ========== BILL RATES (20 tiers) ==========
    const ef = '2025-01-01';
    const rates = [
        ['ELECTRICITY', 'RESIDENTIAL', 1, 0, 100, 0.12, ef, 8], ['ELECTRICITY', 'RESIDENTIAL', 2, 100, 300, 0.18, ef, 8], ['ELECTRICITY', 'RESIDENTIAL', 3, 300, null, 0.25, ef, 8],
        ['ELECTRICITY', 'COMMERCIAL', 1, 0, 500, 0.15, ef, 10], ['ELECTRICITY', 'COMMERCIAL', 2, 500, null, 0.22, ef, 10],
        ['ELECTRICITY', 'INDUSTRIAL', 1, 0, 1000, 0.10, ef, 12], ['ELECTRICITY', 'INDUSTRIAL', 2, 1000, null, 0.16, ef, 12],
        ['WATER', 'RESIDENTIAL', 1, 0, 50, 0.02, ef, 5], ['WATER', 'RESIDENTIAL', 2, 50, 150, 0.03, ef, 5], ['WATER', 'RESIDENTIAL', 3, 150, null, 0.045, ef, 5],
        ['WATER', 'COMMERCIAL', 1, 0, 200, 0.025, ef, 7], ['WATER', 'COMMERCIAL', 2, 200, null, 0.04, ef, 7],
        ['WATER', 'INDUSTRIAL', 1, 0, 500, 0.015, ef, 8], ['WATER', 'INDUSTRIAL', 2, 500, null, 0.03, ef, 8],
        ['GAS', 'RESIDENTIAL', 1, 0, 100, 0.08, ef, 6], ['GAS', 'RESIDENTIAL', 2, 100, null, 0.12, ef, 6],
        ['GAS', 'COMMERCIAL', 1, 0, 300, 0.07, ef, 8], ['GAS', 'COMMERCIAL', 2, 300, null, 0.11, ef, 8],
        ['GAS', 'INDUSTRIAL', 1, 0, 800, 0.05, ef, 10], ['GAS', 'INDUSTRIAL', 2, 800, null, 0.09, ef, 10],
    ];
    rates.forEach(r => db.run("INSERT INTO bill_rates (utility_type,account_type,tier_level,min_consumption,max_consumption,rate_per_unit,effective_from,tax_percentage) VALUES (?,?,?,?,?,?,?,?)", r));

    // ========== READINGS (180 days, with anomalies) ==========
    console.log('  📊 Generating 180 days of readings...');
    const allMeters = db.exec("SELECT meter_id, utility_type, user_id FROM meters WHERE meter_status='OPERATIONAL' ORDER BY meter_id");
    if (allMeters.length > 0) {
        allMeters[0].values.forEach(([meterId, utilType, userId]) => {
            let cumulative = 0;
            for (let d = 0; d < 180; d++) {
                const rd = new Date(); rd.setDate(rd.getDate() - 180 + d); rd.setHours(8, 0, 0, 0);
                const seed = (meterId * 31 + d * 17) % 100;
                let daily;
                // More realistic consumption patterns with seasonal variation and account type differences
                const seasonFactor = 1 + 0.3 * Math.sin(Math.PI * (d - 30) / 180); // summer peak
                if (utilType === 'ELECTRICITY') {
                    daily = (userId <= 65 ? 8 : userId <= 88 ? 35 : 120) * seasonFactor + seed / 8;
                } else if (utilType === 'WATER') {
                    daily = (userId <= 65 ? 3 : userId <= 88 ? 18 : 65) * seasonFactor + seed / 12;
                } else {
                    daily = (userId <= 65 ? 4 : userId <= 88 ? 20 : 80) * (2 - seasonFactor) + seed / 10; // gas: winter peak
                }
                cumulative += daily;
                const temp = 55 + 25 * Math.sin(Math.PI * d / 180) + (seed % 10) - 5;
                const unit = utilType === 'ELECTRICITY' ? 'kWh' : utilType === 'WATER' ? 'GAL' : 'THM';

                // Flag some readings as anomalies (spikes)
                let flag = 'VALID';
                if ((meterId * 7 + d) % 200 === 0) {
                    daily *= 3.5; // spike
                    flag = 'ANOMALY';
                }
                const readType = d % 30 === 0 ? 'MANUAL' : (d % 45 === 0 ? 'ESTIMATED' : 'AUTOMATED');

                // Store actual daily consumption instead of cumulative meter value
                db.run("INSERT INTO readings (meter_id,reading_date,consumption_value,unit_of_measure,reading_type,temperature,quality_flag) VALUES (?,?,?,?,?,?,?)",
                    [meterId, rd.toISOString(), Math.round(daily * 1000) / 1000, unit, readType, Math.round(temp * 100) / 100, flag]);
            }
        });
    }

    // ========== INVOICES (6 months of billing for ALL meters) ==========
    console.log('  💰 Generating invoices for all meters...');
    let invoiceCount = 0;
    for (let monthOffset = 5; monthOffset >= 0; monthOffset--) {
        const now = new Date();
        const billingMonth = new Date(now.getFullYear(), now.getMonth() - monthOffset - 1, 1);
        const start = billingMonth;
        const end = new Date(billingMonth.getFullYear(), billingMonth.getMonth() + 1, 0);
        const startStr = start.toISOString().split('T')[0];
        const endStr = end.toISOString().split('T')[0];
        const dueDate = new Date(end); dueDate.setDate(dueDate.getDate() + 30);
        const dueDateStr = dueDate.toISOString().split('T')[0];
        const genDate = new Date(end); genDate.setDate(genDate.getDate() + 1);

        const opMeters = db.exec(`SELECT m.meter_id, m.utility_type, m.user_id, u.account_type FROM meters m JOIN users u ON m.user_id=u.user_id WHERE m.meter_status='OPERATIONAL' AND u.status='ACTIVE'`);
        if (!opMeters.length) continue;

        // Sample subset for each month (50 meters/month to keep it manageable but diverse)
        const metersToProcess = opMeters[0].values.filter((_, idx) => idx % (monthOffset + 1 === 1 ? 2 : 4) === 0);
        metersToProcess.forEach(([meterId, utilType, userId, accType]) => {
            try {
                // Calculate consumption by summing daily readings matching the billing period
                const consumptionResp = db.exec(`SELECT SUM(consumption_value) as v FROM readings WHERE meter_id=${meterId} AND reading_date>='${start.toISOString()}' AND reading_date<'${new Date(start.getFullYear(), start.getMonth() + 1, 1).toISOString()}'`);
                const consumption = consumptionResp[0]?.values[0][0] || 0;
                if (consumption <= 0) return;

                // Apply tiered pricing
                const ratesR = db.exec(`SELECT tier_level,min_consumption,max_consumption,rate_per_unit,tax_percentage FROM bill_rates WHERE utility_type='${utilType}' AND account_type='${accType}' AND effective_from<='${endStr}' ORDER BY tier_level`);
                if (!ratesR.length) return;
                let base = 0, tax = 0, rem = consumption;
                ratesR[0].values.forEach(([_, minC, maxC, rate, taxPct]) => {
                    if (rem <= 0) return;
                    const range = maxC ? maxC - minC : rem;
                    const tc = Math.min(rem, range);
                    base += tc * rate;
                    tax += tc * rate * taxPct / 100;
                    rem -= tc;
                });
                base = Math.round(base * 100) / 100;
                tax = Math.round(tax * 100) / 100;
                const total = Math.round((base + tax) * 100) / 100;
                if (total <= 0) return;

                // Diverse, realistic statuses based on actual due dates
                const isPastDue = new Date() > dueDate;
                let invStatus;

                if (isPastDue) {
                    // Overdue invoices exist naturally in the past - 85% paid, 15% overdue
                    invStatus = (Math.random() < 0.85 || monthOffset >= 4) ? 'PAID' : 'OVERDUE';
                } else {
                    // Pending invoices for the current month - some already paid
                    invStatus = (Math.random() < 0.4) ? 'PAID' : 'PENDING';
                }

                // Keep 1% randomly cancelled
                if (Math.random() < 0.01) invStatus = 'CANCELLED';

                let payDate = null;
                if (invStatus === 'PAID') {
                    // Generate a payment date realistically between generation and ~the next couple weeks (before overdue)
                    const offsetDays = Math.floor(Math.random() * 20);
                    payDate = new Date(genDate.getTime() + offsetDays * 86400000).toISOString().split('T')[0];
                }

                db.run("INSERT INTO invoices (user_id,meter_id,billing_period_start,billing_period_end,consumption_total,base_amount,tax_amount,total_amount,invoice_status,due_date,generated_date,payment_date) VALUES (?,?,?,?,?,?,?,?,?,?,?,?)",
                    [userId, meterId, startStr, endStr, Math.round(consumption * 100), base, tax, total, invStatus, dueDateStr, genDate.toISOString(), payDate]);
                invoiceCount++;
            } catch (e) { /* skip errors */ }
        });
    }
    console.log(`  📋 Generated ${invoiceCount} invoices`);

    // ========== PAYMENTS for PAID invoices ==========
    console.log('  💳 Generating payments...');
    const paidInvoices = db.exec("SELECT invoice_id, user_id, total_amount, payment_date FROM invoices WHERE invoice_status='PAID'");
    if (paidInvoices.length) {
        const methods = ['CREDIT_CARD', 'BANK_TRANSFER', 'CASH', 'CHECK'];
        paidInvoices[0].values.forEach(([invId, userId, amount, payDate], idx) => {
            const method = methods[idx % methods.length];
            const txnRef = `TXN-${String(invId).padStart(6, '0')}-${2025 + Math.floor(idx / 1000)}`;
            db.run("INSERT INTO payments (invoice_id,user_id,amount_paid,payment_method,transaction_ref,payment_date) VALUES (?,?,?,?,?,?)",
                [invId, userId, amount, method, txnRef, payDate || new Date().toISOString()]);
        });
    }
    const payCount = db.exec("SELECT COUNT(*) FROM payments")[0]?.values[0][0] || 0;
    console.log(`  ✅ Generated ${payCount} payments`);

    // ========== MAINTENANCE REQUESTS (30 diverse requests) ==========
    const reqTypes = ['Meter Repair', 'Calibration Check', 'Meter Replacement', 'Leak Investigation',
        'Anomaly Investigation', 'Firmware Update', 'Battery Replacement', 'Sensor Cleaning'];
    const priorities = ['CRITICAL', 'HIGH', 'MEDIUM', 'LOW'];
    const statuses = ['OPEN', 'OPEN', 'OPEN', 'IN_PROGRESS', 'IN_PROGRESS', 'IN_PROGRESS', 'IN_PROGRESS',
        'RESOLVED', 'RESOLVED', 'RESOLVED', 'RESOLVED', 'RESOLVED', 'CANCELLED'];
    const techs = ['John Martinez', 'Maria Chen', 'Alex Thompson', 'Sarah Kim', 'David Patel', 'Lisa Wong'];
    const descriptions = [
        'Meter showing intermittent readings. Customer reported inconsistent billing.',
        'Scheduled quarterly calibration check due. Last calibration was 95 days ago.',
        'Meter damaged by weather event. Physical housing cracked. Needs replacement.',
        'Suspected water leak detected from abnormally high consumption readings.',
        'Z-score of 4.2 detected in latest readings. Immediate investigation required.',
        'Firmware version outdated (v2.1). Needs update to v3.5 for security patch.',
        'Battery level below 15%. Expected failure within 30 days if not replaced.',
        'Sensor accuracy degraded. Readings deviating by 8% from manual verification.',
        'Customer complaint: meter reading does not match internal sub-meter readings.',
        'Routine inspection found corrosion near connection points. Preventive maintenance needed.',
    ];

    for (let i = 0; i < 30; i++) {
        const mid = (i * 7 + 3) % 200 + 1;
        const uid = db.exec(`SELECT user_id FROM meters WHERE meter_id=${mid}`);
        if (!uid.length || !uid[0].values.length) continue;
        const status = statuses[i % statuses.length];
        const createdDate = new Date(); createdDate.setDate(createdDate.getDate() - (i * 3 + 1));
        const resolvedDate = status === 'RESOLVED' ? new Date(createdDate.getTime() + (2 + i % 5) * 86400000).toISOString() : null;

        db.run("INSERT INTO maintenance_requests (meter_id,user_id,request_type,description,priority,status,assigned_technician,created_date,resolved_date) VALUES (?,?,?,?,?,?,?,?,?)",
            [mid, uid[0].values[0][0], reqTypes[i % reqTypes.length], descriptions[i % descriptions.length],
                priorities[i % priorities.length], status, techs[i % techs.length],
                createdDate.toISOString(), resolvedDate]);
    }

    // ========== AUDIT LOG entries ==========
    const auditEntries = [
        ['users', 'INSERT', 1, null, 'full_name=James Anderson, type=RESIDENTIAL', 'system'],
        ['users', 'UPDATE', 5, 'status=ACTIVE', 'status=SUSPENDED', 'admin'],
        ['invoices', 'INSERT', 1, null, 'total=$91.91, meter=ELEC-000001', 'billing_system'],
        ['invoices', 'UPDATE', 1, 'status=PENDING', 'status=PAID', 'payment_processor'],
        ['meters', 'UPDATE', 15, 'status=OPERATIONAL', 'status=FAULTY', 'maintenance_tech'],
        ['payments', 'INSERT', 1, null, 'amount=$91.91, method=CREDIT_CARD', 'payment_gateway'],
        ['users', 'UPDATE', 10, 'balance=$0.00', 'balance=$145.20', 'billing_system'],
        ['maintenance_requests', 'INSERT', 1, null, 'type=Meter Repair, priority=CRITICAL', 'alert_system'],
        ['meters', 'UPDATE', 42, 'status=OPERATIONAL', 'status=FAULTY', 'anomaly_detector'],
        ['invoices', 'UPDATE', 5, 'status=PENDING', 'status=OVERDUE', 'scheduler_job'],
        ['users', 'DELETE', 99, 'full_name=Test User, status=CLOSED', null, 'admin'],
        ['bill_rates', 'UPDATE', 1, 'rate=0.10', 'rate=0.12', 'rate_admin'],
        ['readings', 'UPDATE', 100, 'flag=VALID', 'flag=ANOMALY', 'anomaly_detector'],
        ['maintenance_requests', 'UPDATE', 5, 'status=OPEN', 'status=IN_PROGRESS', 'tech_maria'],
        ['invoices', 'INSERT', 50, null, 'total=$203.40, meter=ELEC-000025', 'billing_system'],
    ];
    auditEntries.forEach(([table, op, recId, oldV, newV, by], idx) => {
        const dt = new Date(); dt.setDate(dt.getDate() - (auditEntries.length - idx));
        db.run("INSERT INTO audit_log (table_name,operation_type,record_id,old_values,new_values,changed_by,changed_at) VALUES (?,?,?,?,?,?,?)",
            [table, op, recId, oldV, newV, by, dt.toISOString()]);
    });

    // Update balances
    db.run("UPDATE users SET outstanding_balance = COALESCE((SELECT SUM(total_amount) FROM invoices WHERE invoices.user_id = users.user_id AND invoice_status IN ('PENDING','OVERDUE')), 0)");

    const totalUsers = db.exec("SELECT COUNT(*) FROM users")[0].values[0][0];
    const totalMeters = db.exec("SELECT COUNT(*) FROM meters")[0].values[0][0];
    const totalReadings = db.exec("SELECT COUNT(*) FROM readings")[0].values[0][0];
    const totalInvoices = db.exec("SELECT COUNT(*) FROM invoices")[0].values[0][0];
    const totalPayments = db.exec("SELECT COUNT(*) FROM payments")[0].values[0][0];
    console.log(`\n✅ Database seeded:`);
    console.log(`   👥 ${totalUsers} users (85 active, 10 suspended, 5 closed)`);
    console.log(`   📡 ${totalMeters} meters (5 faulty, 2 decommissioned)`);
    console.log(`   📊 ${totalReadings} readings (with anomaly flags)`);
    console.log(`   📋 ${totalInvoices} invoices (paid/pending/overdue/cancelled)`);
    console.log(`   💳 ${totalPayments} payments (credit card/bank/cash/check)\n`);
}

// Compatibility wrapper for sql.js → better-sqlite3-like API
function getDB() {
    return {
        prepare: (sql) => ({
            get: (...params) => {
                const r = db.exec(sql, params);
                if (!r.length || !r[0].values.length) return undefined;
                const obj = {}; r[0].columns.forEach((c, i) => obj[c] = r[0].values[0][i]);
                return obj;
            },
            all: (...params) => {
                const r = db.exec(sql, params);
                if (!r.length) return [];
                return r[0].values.map(row => {
                    const obj = {}; r[0].columns.forEach((c, i) => obj[c] = row[i]);
                    return obj;
                });
            },
            run: (...params) => {
                db.run(sql, params);
                save();
                const id = db.exec("SELECT last_insert_rowid() as id")[0]?.values[0][0];
                return { lastInsertRowid: id, changes: db.getRowsModified() };
            }
        }),
        exec: (sql) => { db.run(sql); save(); }
    };
}

module.exports = { initDB, getDB, save };
