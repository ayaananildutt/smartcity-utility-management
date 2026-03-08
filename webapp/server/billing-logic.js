// Tiered billing engine — mirrors the Oracle generate_monthly_bill procedure
function generateMonthlyBill(db, meterId, billingDate) {
    const billingMonth = new Date(billingDate);
    const start = new Date(billingMonth.getFullYear(), billingMonth.getMonth(), 1);
    const end = new Date(billingMonth.getFullYear(), billingMonth.getMonth() + 1, 0);
    const nextMonthEnd = new Date(end); nextMonthEnd.setDate(nextMonthEnd.getDate() + 45);

    const startStr = start.toISOString().split('T')[0];
    const endStr = end.toISOString().split('T')[0];
    const dueStr = nextMonthEnd.toISOString().split('T')[0];

    const meter = db.prepare(`
        SELECT m.user_id, m.utility_type, u.account_type
        FROM meters m JOIN users u ON m.user_id = u.user_id
        WHERE m.meter_id = ? AND m.meter_status = 'OPERATIONAL'
    `).get(meterId);
    if (!meter) throw new Error(`Meter ${meterId} not found or not operational`);

    // Check for existing invoice
    const existing = db.prepare(`
        SELECT COUNT(*) as c FROM invoices
        WHERE meter_id = ? AND billing_period_start = ? AND invoice_status != 'CANCELLED'
    `).get(meterId, startStr);
    if (existing.c > 0) throw new Error('Invoice already exists for this period');

    const currentReading = db.prepare(`
        SELECT SUM(consumption_value) as val FROM readings
        WHERE meter_id = ? AND reading_date >= ? AND reading_date < ?
    `).get(meterId, start.toISOString(), new Date(start.getFullYear(), start.getMonth() + 1, 1).toISOString());

    if (!currentReading || !currentReading.val) throw new Error('No readings found for this period');

    const consumption = currentReading.val;
    const rates = db.prepare(`
        SELECT tier_level, min_consumption, max_consumption, rate_per_unit, tax_percentage
        FROM bill_rates
        WHERE utility_type = ? AND account_type = ? AND effective_from <= ? AND (effective_to IS NULL OR effective_to >= ?)
        ORDER BY tier_level
    `).all(meter.utility_type, meter.account_type, endStr, startStr);

    if (rates.length === 0) throw new Error('No rate schedule found');

    let baseAmount = 0, taxAmount = 0, remaining = consumption;
    for (const rate of rates) {
        if (remaining <= 0) break;
        const tierRange = rate.max_consumption ? rate.max_consumption - rate.min_consumption : remaining;
        const tierConsumption = Math.min(remaining, tierRange);
        baseAmount += tierConsumption * rate.rate_per_unit;
        taxAmount += tierConsumption * rate.rate_per_unit * rate.tax_percentage / 100;
        remaining -= tierConsumption;
    }
    baseAmount = Math.round(baseAmount * 100) / 100;
    taxAmount = Math.round(taxAmount * 100) / 100;
    const totalAmount = Math.round((baseAmount + taxAmount) * 100) / 100;

    const result = db.prepare(`
        INSERT INTO invoices (user_id, meter_id, billing_period_start, billing_period_end,
            consumption_total, base_amount, tax_amount, total_amount, due_date)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).run(meter.user_id, meterId, startStr, endStr, Math.round(consumption * 1000) / 1000, baseAmount, taxAmount, totalAmount, dueStr);

    db.prepare(`UPDATE users SET outstanding_balance = outstanding_balance + ?, updated_at = datetime('now') WHERE user_id = ?`).run(totalAmount, meter.user_id);

    // Audit
    db.prepare(`INSERT INTO audit_log (table_name, operation_type, record_id, new_values) VALUES ('invoices','INSERT',?,?)`).run(result.lastInsertRowid, `total=${totalAmount},meter=${meterId}`);

    return { invoiceId: result.lastInsertRowid, consumption, baseAmount, taxAmount, totalAmount };
}

module.exports = generateMonthlyBill;
