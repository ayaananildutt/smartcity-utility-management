// ============================================================================
// SMART CITY UTILITY MANAGEMENT SYSTEM - Enhanced Frontend Application
// ============================================================================

let currentPage = 'dashboard';

// ============ NAVIGATION ============
document.querySelectorAll('.nav-item').forEach(item => {
    item.addEventListener('click', (e) => {
        e.preventDefault();
        navigateTo(item.dataset.page);
    });
});

function navigateTo(page) {
    currentPage = page;
    document.querySelectorAll('.nav-item').forEach(n => n.classList.remove('active'));
    document.querySelector(`[data-page="${page}"]`)?.classList.add('active');
    const main = document.getElementById('main-content');
    main.innerHTML = '<div class="loading"><div class="spinner"></div></div>';
    switch (page) {
        case 'dashboard': loadDashboard(); break;
        case 'users': loadUsers(); break;
        case 'meters': loadMeters(); break;
        case 'billing': loadBilling(); break;
        case 'payments': loadPayments(); break;
        case 'analytics': loadAnalytics(); break;
        case 'maintenance': loadMaintenance(); break;
        case 'audit': loadAudit(); break;
        case 'database': loadDatabase(); break;
        case 'query': loadQueryEditor(); break;
    }
}

// ============ UTILITIES ============
async function api(url) { const r = await fetch(url); return r.json(); }
async function apiPost(url, data) { const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) }); return r.json(); }
async function apiPatch(url, data) { const r = await fetch(url, { method: 'PATCH', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data) }); return r.json(); }

function $(v) { return '$' + parseFloat(v || 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
function badge(text, type) { return `<span class="badge badge-${type}">${text}</span>`; }
function statusBadge(s) {
    const m = {
        ACTIVE: 'green', PAID: 'green', OPERATIONAL: 'green', RESOLVED: 'green',
        PENDING: 'yellow', IN_PROGRESS: 'yellow', OPEN: 'blue', SUSPENDED: 'yellow',
        OVERDUE: 'red', FAULTY: 'red', CRITICAL: 'red', CANCELLED: 'gray', CLOSED: 'red', DECOMMISSIONED: 'gray',
        RESIDENTIAL: 'blue', COMMERCIAL: 'purple', INDUSTRIAL: 'orange',
        HIGH: 'orange', MEDIUM: 'blue', LOW: 'gray',
        INSERT: 'green', UPDATE: 'blue', DELETE: 'red',
        CREDIT_CARD: 'purple', BANK_TRANSFER: 'blue', CASH: 'green', CHECK: 'orange'
    };
    return badge(s?.replace('_', ' ') || '—', m[s] || 'gray');
}
function utilIcon(t) { return t === 'WATER' ? '💧' : t === 'ELECTRICITY' ? '⚡' : t === 'GAS' ? '🔥' : '📡'; }
function fmtDate(d) { if (!d) return '—'; try { return new Date(d).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' }); } catch (e) { return d; } }
function fmtDateTime(d) { if (!d) return '—'; try { const dt = new Date(d); return dt.toLocaleDateString('en-US', { month: 'short', day: 'numeric' }) + ' ' + dt.toLocaleTimeString('en-US', { hour: '2-digit', minute: '2-digit' }); } catch (e) { return d; } }
function showToast(msg, type = 'success') {
    const c = document.getElementById('toast-container');
    const t = document.createElement('div'); t.className = `toast toast-${type}`; t.textContent = msg;
    c.appendChild(t); setTimeout(() => t.remove(), 3000);
}
function openModal(title, html) {
    document.getElementById('modal-title').textContent = title;
    document.getElementById('modal-body').innerHTML = html;
    document.getElementById('modal-overlay').classList.add('active');
}
function closeModal() { document.getElementById('modal-overlay').classList.remove('active'); }

function exportToCsv(filename, data) {
    if (!data || !data.length) return showToast('No data to export', 'error');
    const cols = Object.keys(data[0]);
    const csv = [
        cols.join(','),
        ...data.map(row => cols.map(c => `"${String(row[c] || '').replace(/"/g, '""')}"`).join(','))
    ].join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
    const link = document.createElement('a');
    link.href = URL.createObjectURL(blob);
    link.download = filename;
    link.click();
    showToast(`Exported ${filename} successfully!`);
}

// ============ BAR CHART HELPER ============
function renderBarChart(id, data, maxVal) {
    const c = document.getElementById(id); if (!c || !data.length) return;
    if (!maxVal) maxVal = Math.max(...data.map(d => d.value), 1);
    let html = '<div class="chart-bar-group">';
    data.forEach(d => {
        const w = Math.max(2, (d.value / maxVal) * 100);
        html += `<div class="chart-bar-row"><span class="chart-bar-label">${d.label}</span>
            <div class="chart-bar" style="width:${w}%;background:${d.color || 'var(--blue)'}"><span>${d.display || d.value.toFixed(0)}</span></div></div>`;
    });
    html += '</div>' + (data[0]?.legendHtml || '');
    c.innerHTML = html;
}

// Stacked bar chart
function renderStackedBars(id, data) {
    const c = document.getElementById(id); if (!c || !data.length) return;
    const maxVal = Math.max(...data.map(d => d.segments.reduce((s, seg) => s + seg.value, 0)), 1);
    let html = '<div class="chart-bar-group">';
    data.forEach(d => {
        html += `<div class="chart-bar-row"><span class="chart-bar-label">${d.label}</span><div style="display:flex;flex:1;height:22px;border-radius:4px;overflow:hidden">`;
        d.segments.forEach(seg => {
            const w = (seg.value / maxVal) * 100;
            if (w > 0) html += `<div style="width:${w}%;background:${seg.color};position:relative;min-width:1px" title="${seg.name}: ${seg.display || seg.value.toFixed(0)}"></div>`;
        });
        html += `</div></div>`;
    });
    html += '</div><div class="chart-legend"><span class="chart-legend-item"><span class="legend-dot" style="background:#22C55E"></span>Paid</span><span class="chart-legend-item"><span class="legend-dot" style="background:#EAB308"></span>Pending</span><span class="chart-legend-item"><span class="legend-dot" style="background:#EF4444"></span>Overdue</span></div>';
    c.innerHTML = html;
}

// ============================================================================
// DASHBOARD
// ============================================================================
async function loadDashboard() {
    const d = await api('/api/dashboard');
    const main = document.getElementById('main-content');
    // Calculate status distributions
    const paidCount = d.recentInvoices.filter(i => i.invoice_status === 'PAID').length;
    const pendingCount = d.recentInvoices.filter(i => i.invoice_status === 'PENDING').length;
    const overdueCount = d.recentInvoices.filter(i => i.invoice_status === 'OVERDUE').length;

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Dashboard</h1><div class="page-actions"><span style="color:var(--text-secondary);font-size:13px">Last updated: ${new Date().toLocaleTimeString()}</span></div></div>
        <div class="kpi-grid">
            <div class="kpi-card blue"><div class="kpi-icon">👥</div><div class="kpi-label">Total Users</div><div class="kpi-value">${d.users}</div><div class="kpi-sub">Across 4 city zones</div></div>
            <div class="kpi-card teal"><div class="kpi-icon">📡</div><div class="kpi-label">Active Meters</div><div class="kpi-value">${d.meters}</div><div class="kpi-sub">Water · Electricity · Gas</div></div>
            <div class="kpi-card purple"><div class="kpi-icon">💰</div><div class="kpi-label">Total Revenue</div><div class="kpi-value">${$(d.revenue)}</div><div class="kpi-sub">6-month billing period</div></div>
            <div class="kpi-card orange"><div class="kpi-icon">📋</div><div class="kpi-label">Pending Invoices</div><div class="kpi-value">${d.pending}</div><div class="kpi-sub">${d.overdue} overdue</div></div>
        </div>
        <div class="grid-2">
            <div class="card"><div class="card-header"><span class="card-title">💰 Revenue by Zone</span></div><div class="card-body"><div id="chart-zone"></div></div></div>
            <div class="card"><div class="card-header"><span class="card-title">⚡ Revenue by Utility Type</span></div><div class="card-body"><div id="chart-utility"></div></div></div>
        </div>
        <div class="grid-2">
            <div class="card">
                <div class="card-header"><span class="card-title">📋 Recent Invoices</span><button class="btn btn-sm btn-secondary" onclick="navigateTo('billing')">View All →</button></div>
                <div class="table-wrapper"><table>
                    <tr><th>ID</th><th>Customer</th><th>Meter</th><th>Amount</th><th>Status</th><th>Date</th></tr>
                    ${d.recentInvoices.map(i => `<tr><td>#${i.invoice_id}</td><td>${i.full_name}</td><td>${utilIcon(i.utility_type || '')} <code>${i.meter_serial}</code></td><td style="font-weight:600">${$(i.total_amount)}</td><td>${statusBadge(i.invoice_status)}</td><td>${fmtDate(i.generated_date)}</td></tr>`).join('')}
                    ${!d.recentInvoices.length ? '<tr><td colspan="6" style="text-align:center;padding:24px;color:var(--text-secondary)">No invoices yet</td></tr>' : ''}
                </table></div>
            </div>
            <div class="card">
                <div class="card-header"><span class="card-title">🚨 Active Alerts</span><button class="btn btn-sm btn-secondary" onclick="navigateTo('maintenance')">View All →</button></div>
                <div class="card-body">
                    ${d.alerts.length ? d.alerts.map(a => `<div class="alert-item">
                        <div class="alert-icon ${a.priority.toLowerCase()}">${a.priority === 'CRITICAL' ? '🔴' : '🟠'}</div>
                        <div class="alert-text"><div class="alert-title">${a.request_type}</div>
                        <div class="alert-meta"><code>${a.meter_serial}</code> · ${statusBadge(a.priority)} · ${fmtDate(a.created_date)}</div>
                        <div class="alert-meta" style="margin-top:2px">${a.description ? a.description.substring(0, 80) + '...' : ''}</div></div>
                    </div>`).join('') : '<div class="empty-state"><div class="empty-state-icon">✅</div><div class="empty-state-text">No active alerts</div></div>'}
                </div>
            </div>
        </div>
    `;
    const colors = ['#3B82F6', '#14B8A6', '#8B5CF6', '#F97316'];
    renderBarChart('chart-zone', d.revenueByZone.map((z, i) => ({ label: z.city_zone, value: z.revenue || 0, color: colors[i % 4], display: $(z.revenue) })));
    // Revenue by utility
    const utilRev = {};
    d.revenueByUtility.forEach(r => { utilRev[r.utility_type] = (utilRev[r.utility_type] || 0) + r.revenue; });
    const utilColors = { ELECTRICITY: '#3B82F6', WATER: '#14B8A6', GAS: '#F97316' };
    renderBarChart('chart-utility', Object.entries(utilRev).map(([k, v]) => ({ label: `${utilIcon(k)} ${k}`, value: v, color: utilColors[k], display: $(v) })));
}

// ============================================================================
// USERS
// ============================================================================
async function loadUsers(page = 1) {
    const p = new URLSearchParams({ page, limit: 10 });
    ['search', 'zone', 'account_type', 'status'].forEach(k => { const v = document.getElementById('user-' + k.replace('account_type', 'acctype'))?.value; if (v) p.set(k, v); });
    const d = await api(`/api/users?${p}`);
    const main = document.getElementById('main-content');

    // Store data globally for export
    window.currentExportData = d.users;

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">User Management</h1>
            <div class="page-actions"><button class="btn btn-secondary" onclick="exportToCsv('users_export.csv', window.currentExportData)">📥 Export CSV</button></div></div>
        <div class="filter-bar">
            <input class="filter-input" id="user-search" placeholder="Search by name or email..." value="${p.get('search') || ''}" onkeyup="if(event.key==='Enter')loadUsers()">
            <select class="filter-select" id="user-zone" onchange="loadUsers()"><option>All</option>${zones.map(z => `<option ${p.get('zone') === z ? 'selected' : ''}>${z}</option>`).join('')}</select>
            <select class="filter-select" id="user-acctype" onchange="loadUsers()"><option>All</option>${['RESIDENTIAL', 'COMMERCIAL', 'INDUSTRIAL'].map(t => `<option ${p.get('account_type') === t ? 'selected' : ''}>${t}</option>`).join('')}</select>
            <select class="filter-select" id="user-status" onchange="loadUsers()"><option>All</option>${['ACTIVE', 'SUSPENDED', 'CLOSED'].map(s => `<option ${p.get('status') === s ? 'selected' : ''}>${s}</option>`).join('')}</select>
            <button class="btn btn-primary btn-sm" onclick="loadUsers()">🔍 Search</button>
        </div>
        <div class="card"><div class="table-wrapper"><table>
            <tr><th>ID</th><th>Full Name</th><th>Email</th><th>Type</th><th>Zone</th><th>Registered</th><th>Balance</th><th>Status</th><th>Actions</th></tr>
            ${d.users.map(u => `<tr>
                <td>#${u.user_id}</td><td style="font-weight:500">${u.full_name}</td><td style="font-size:12px">${u.email}</td>
                <td>${statusBadge(u.account_type)}</td><td>${u.city_zone}</td><td>${fmtDate(u.registration_date)}</td>
                <td style="font-weight:600;color:${u.outstanding_balance > 100 ? 'var(--red)' : u.outstanding_balance > 0 ? 'var(--orange)' : 'var(--green)'}">${$(u.outstanding_balance)}</td>
                <td>${statusBadge(u.status)}</td>
                <td><button class="btn btn-sm btn-secondary" onclick="viewUser(${u.user_id})">👁 View</button></td>
            </tr>`).join('')}
        </table></div>
        <div class="pagination"><div class="pagination-info">Showing ${(d.page - 1) * 10 + 1}–${Math.min(d.page * 10, d.total)} of ${d.total} users</div>
            <div class="pagination-btns">${Array.from({ length: Math.min(d.pages, 7) }, (_, i) => `<button class="page-btn ${d.page === i + 1 ? 'active' : ''}" onclick="loadUsers(${i + 1})">${i + 1}</button>`).join('')}</div>
        </div></div>
    `;
}
const zones = ['North Zone', 'South Zone', 'East Zone', 'West Zone'];

async function viewUser(id) {
    const d = await api(`/api/users/${id}`);
    const u = d.user;
    openModal(u.full_name, `
        <div style="display:grid;grid-template-columns:1fr 1fr;gap:12px;margin-bottom:16px">
            <div><label style="font-size:11px;color:var(--text-secondary)">Email</label><div style="font-weight:500;font-size:13px">${u.email}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Phone</label><div style="font-weight:500;font-size:13px">${u.phone || 'N/A'}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Zone</label><div>${u.city_zone}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Type</label><div>${statusBadge(u.account_type)}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Balance</label><div style="font-weight:700;font-size:16px;color:${u.outstanding_balance > 0 ? 'var(--red)' : 'var(--green)'}">${$(u.outstanding_balance)}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Status</label><div>${statusBadge(u.status)}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Registered</label><div style="font-size:13px">${fmtDate(u.registration_date)}</div></div>
            <div><label style="font-size:11px;color:var(--text-secondary)">Address</label><div style="font-size:13px">${u.address || 'N/A'}</div></div>
        </div>
        <h4 style="margin:16px 0 8px;font-size:14px">📡 Meters (${d.meters.length})</h4>
        ${d.meters.map(m => `<div style="display:flex;justify-content:space-between;align-items:center;padding:8px 0;border-bottom:1px solid var(--border);font-size:13px">
            <span>${utilIcon(m.utility_type)} <code>${m.meter_serial}</code> <span style="color:var(--text-secondary);font-size:11px">${m.manufacturer} ${m.model}</span></span>
            ${statusBadge(m.meter_status)}
        </div>`).join('')}
        <h4 style="margin:16px 0 8px;font-size:14px">📋 Recent Invoices (${d.invoices.length})</h4>
        ${d.invoices.length ? d.invoices.map(inv => `<div style="display:flex;justify-content:space-between;align-items:center;padding:6px 0;border-bottom:1px solid var(--border);font-size:12px">
            <span>#${inv.invoice_id} · ${fmtDate(inv.billing_period_start)}</span>
            <span>${$(inv.total_amount)} ${statusBadge(inv.invoice_status)}</span>
        </div>`).join('') : '<div style="font-size:13px;color:var(--text-secondary)">No invoices</div>'}
    `);
}

// ============================================================================
// METERS
// ============================================================================
async function loadMeters() {
    // Read current filter values before re-rendering
    const curSearch = document.getElementById('meter-search')?.value || '';
    const curUtility = document.getElementById('meter-utility')?.value || 'All';
    const curStatus = document.getElementById('meter-status')?.value || 'All';

    // Build query string with filter params
    const p = new URLSearchParams();
    if (curSearch) p.set('search', curSearch);
    if (curUtility && curUtility !== 'All') p.set('utility_type', curUtility);
    if (curStatus && curStatus !== 'All') p.set('status', curStatus);

    const [meters, stats] = await Promise.all([api(`/api/meters?${p}`), api('/api/meters/stats')]);
    const main = document.getElementById('main-content');

    // Store data globally for export
    window.currentExportData = meters.meters;

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Meter Monitoring</h1>
            <div class="page-actions"><button class="btn btn-secondary" onclick="exportToCsv('meters_export.csv', window.currentExportData)">📥 Export</button></div></div>
        <div class="grid-3">
            <div class="kpi-card green"><div class="kpi-icon">✅</div><div class="kpi-label">Operational</div><div class="kpi-value">${stats.operational}</div><div class="kpi-sub">Sending data normally</div></div>
            <div class="kpi-card red"><div class="kpi-icon">⚠️</div><div class="kpi-label">Faulty</div><div class="kpi-value">${stats.faulty}</div><div class="kpi-sub">Needs maintenance</div></div>
            <div class="kpi-card"><div class="kpi-icon">🚫</div><div class="kpi-label">Decommissioned</div><div class="kpi-value">${stats.decommissioned}</div><div class="kpi-sub">Retired from service</div></div>
        </div>
        <div class="filter-bar">
            <input class="filter-input" id="meter-search" placeholder="Search by serial number..." value="${curSearch}" onkeyup="if(event.key==='Enter')loadMeters()">
            <select class="filter-select" id="meter-utility" onchange="loadMeters()"><option>All</option><option ${curUtility === 'WATER' ? 'selected' : ''}>WATER</option><option ${curUtility === 'ELECTRICITY' ? 'selected' : ''}>ELECTRICITY</option><option ${curUtility === 'GAS' ? 'selected' : ''}>GAS</option></select>
            <select class="filter-select" id="meter-status" onchange="loadMeters()"><option>All</option><option ${curStatus === 'OPERATIONAL' ? 'selected' : ''}>OPERATIONAL</option><option ${curStatus === 'FAULTY' ? 'selected' : ''}>FAULTY</option><option ${curStatus === 'DECOMMISSIONED' ? 'selected' : ''}>DECOMMISSIONED</option></select>
            <button class="btn btn-primary btn-sm" onclick="loadMeters()">🔍 Filter</button>
        </div>
        <div class="meter-grid">
            ${meters.meters.slice(0, 30).map(m => {
        const health = m.meter_status === 'OPERATIONAL' ? 70 + (m.meter_id * 7 % 30) : m.meter_status === 'FAULTY' ? 10 + (m.meter_id % 15) : 0;
        const hColor = health >= 70 ? 'var(--green)' : health >= 40 ? 'var(--yellow)' : 'var(--red)';
        return `<div class="meter-card">
                    <div class="meter-card-header"><span class="meter-serial">${utilIcon(m.utility_type)} ${m.meter_serial}</span>${statusBadge(m.meter_status)}</div>
                    <div class="meter-detail"><span>Owner</span><span class="val">${m.full_name}</span></div>
                    <div class="meter-detail"><span>Zone</span><span class="val">${m.city_zone}</span></div>
                    <div class="meter-detail"><span>Manufacturer</span><span class="val">${m.manufacturer || '—'} ${m.model || ''}</span></div>
                    <div class="meter-detail"><span>Installed</span><span class="val">${fmtDate(m.installation_date)}</span></div>
                    <div class="meter-detail"><span>Last Reading</span><span class="val">${m.last_reading_value ? m.last_reading_value.toLocaleString('en-US', { maximumFractionDigits: 1 }) : '—'}</span></div>
                    <div class="meter-detail"><span>Anomalies</span><span class="val" style="color:${m.anomaly_count > 0 ? 'var(--red)' : 'var(--green)'}">
                        ${m.anomaly_count > 0 ? '⚠️ ' + m.anomaly_count : '✅ 0'}</span></div>
                    <div class="meter-detail"><span>Open Requests</span><span class="val">${m.open_requests > 0 ? '🔧 ' + m.open_requests : '—'}</span></div>
                    <div class="health-bar"><div class="health-fill" style="width:${health}%;background:${hColor}"></div></div>
                    <div style="display:flex;justify-content:space-between;align-items:center;margin-top:8px">
                        <span style="font-size:11px;color:var(--text-secondary)">Health: ${health}%</span>
                        <span style="font-size:11px;color:var(--text-secondary)">${fmtDate(m.last_reading_date)}</span>
                    </div>
                </div>`;
    }).join('')}
        </div>
    `;
}

// ============================================================================
// BILLING
// ============================================================================
async function loadBilling(page = 1) {
    // Read current filter values before re-rendering
    const curStatus = document.getElementById('inv-status')?.value || 'All';
    const curUtility = document.getElementById('inv-utility')?.value || 'All';

    // Build query string with filter params
    const p = new URLSearchParams({ page, limit: 10 });
    if (curStatus && curStatus !== 'All') p.set('status', curStatus);
    if (curUtility && curUtility !== 'All') p.set('utility_type', curUtility);

    const [stats, inv] = await Promise.all([api('/api/invoices/stats'), api(`/api/invoices?${p}`)]);
    const main = document.getElementById('main-content');
    const collRate = stats.billed > 0 ? ((stats.collected / stats.billed) * 100).toFixed(1) : '0';
    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Billing & Invoices</h1>
            <div class="page-actions"><button class="btn btn-primary" onclick="showGenerateBill()">⚡ Generate Bills</button></div></div>
        <div class="kpi-grid">
            <div class="kpi-card blue"><div class="kpi-icon">💰</div><div class="kpi-label">Total Billed</div><div class="kpi-value">${$(stats.billed)}</div><div class="kpi-sub">6-month period</div></div>
            <div class="kpi-card green"><div class="kpi-icon">✅</div><div class="kpi-label">Collected</div><div class="kpi-value">${$(stats.collected)}</div><div class="kpi-sub">${collRate}% collection rate</div></div>
            <div class="kpi-card orange"><div class="kpi-icon">⏳</div><div class="kpi-label">Pending</div><div class="kpi-value">${$(stats.pending)}</div><div class="kpi-sub">Awaiting payment</div></div>
            <div class="kpi-card red"><div class="kpi-icon">🚨</div><div class="kpi-label">Overdue</div><div class="kpi-value">${$(stats.overdue)}</div><div class="kpi-sub">Past due date</div></div>
        </div>
        <div class="card"><div class="card-header"><span class="card-title">Invoices</span>
            <div style="display:flex;gap:8px">
                <select class="filter-select" id="inv-status" onchange="loadBilling()" style="padding:6px 10px"><option>All</option><option ${curStatus === 'PENDING' ? 'selected' : ''}>PENDING</option><option ${curStatus === 'PAID' ? 'selected' : ''}>PAID</option><option ${curStatus === 'OVERDUE' ? 'selected' : ''}>OVERDUE</option><option ${curStatus === 'CANCELLED' ? 'selected' : ''}>CANCELLED</option></select>
                <select class="filter-select" id="inv-utility" onchange="loadBilling()" style="padding:6px 10px"><option>All</option><option ${curUtility === 'WATER' ? 'selected' : ''}>WATER</option><option ${curUtility === 'ELECTRICITY' ? 'selected' : ''}>ELECTRICITY</option><option ${curUtility === 'GAS' ? 'selected' : ''}>GAS</option></select>
            </div></div>
            <div class="table-wrapper"><table>
                <tr><th>ID</th><th>Customer</th><th>Meter</th><th>Utility</th><th>Period</th><th>Usage</th><th>Base</th><th>Tax</th><th>Total</th><th>Status</th><th>Actions</th></tr>
                ${inv.invoices.map(i => `<tr>
                    <td>#${i.invoice_id}</td><td style="font-weight:500">${i.full_name}</td>
                    <td><code style="font-size:11px">${i.meter_serial}</code></td>
                    <td>${utilIcon(i.utility_type)} ${i.utility_type}</td>
                    <td style="font-size:12px">${fmtDate(i.billing_period_start)} – ${fmtDate(i.billing_period_end)}</td>
                    <td>${i.consumption_total.toLocaleString('en-US', { maximumFractionDigits: 1 })}</td>
                    <td>${$(i.base_amount)}</td><td>${$(i.tax_amount)}</td>
                    <td style="font-weight:700">${$(i.total_amount)}</td>
                    <td>${statusBadge(i.invoice_status)}</td>
                    <td>${['PENDING', 'OVERDUE'].includes(i.invoice_status) ? `<button class="btn btn-sm btn-primary" onclick="payInvoice(${i.invoice_id},${i.total_amount})">Pay</button>` : '<span style="color:var(--text-light)">—</span>'}</td>
                </tr>`).join('')}
                ${!inv.invoices.length ? '<tr><td colspan="11" style="text-align:center;padding:24px;color:var(--text-secondary)">No invoices found</td></tr>' : ''}
            </table></div>
            <div class="pagination"><div class="pagination-info">Showing ${(inv.page - 1) * 10 + 1}–${Math.min(inv.page * 10, inv.total)} of ${inv.total} invoices</div>
                <div class="pagination-btns">${Array.from({ length: Math.min(inv.pages || 1, 7) }, (_, i) => `<button class="page-btn ${inv.page === i + 1 ? 'active' : ''}" onclick="loadBilling(${i + 1})">${i + 1}</button>`).join('')}</div>
            </div>
        </div>
    `;
}

function showGenerateBill() {
    openModal('Generate Monthly Bill', `
        <div class="form-group"><label>Meter ID</label><input type="number" id="gen-meter" value="1" min="1"></div>
        <div class="form-group"><label>Billing Month</label><input type="month" id="gen-month" value="${new Date(Date.now() - 60 * 86400000).toISOString().slice(0, 7)}"></div>
        <div class="form-actions"><button class="btn btn-secondary" onclick="closeModal()">Cancel</button>
            <button class="btn btn-primary" onclick="generateBill()">⚡ Generate</button></div>
    `);
}
async function generateBill() {
    const r = await apiPost('/api/invoices/generate', { meter_id: +document.getElementById('gen-meter').value, billing_month: document.getElementById('gen-month').value + '-15' });
    closeModal();
    if (r.success) { showToast(`Invoice #${r.invoiceId} generated! Total: ${$(r.totalAmount)}`); loadBilling(); }
    else showToast(r.error || 'Failed', 'error');
}
async function payInvoice(invId, amount) {
    openModal('Process Payment', `
        <div class="form-group"><label>Invoice #${invId}</label><div style="font-size:20px;font-weight:700;color:var(--blue)">${$(amount)}</div></div>
        <div class="form-group"><label>Amount</label><input type="number" id="pay-amount" step="0.01" value="${amount}"></div>
        <div class="form-group"><label>Payment Method</label>
            <select id="pay-method"><option value="CREDIT_CARD">💳 Credit Card</option><option value="BANK_TRANSFER">🏦 Bank Transfer</option><option value="CASH">💵 Cash</option><option value="CHECK">📝 Check</option></select></div>
        <div class="form-actions"><button class="btn btn-secondary" onclick="closeModal()">Cancel</button>
            <button class="btn btn-primary" onclick="submitPayment(${invId})">💳 Process Payment</button></div>
    `);
}
async function submitPayment(invId) {
    const r = await apiPost('/api/payments', { invoice_id: invId, amount: +document.getElementById('pay-amount').value, method: document.getElementById('pay-method').value, transaction_ref: 'TXN-' + Date.now() });
    closeModal();
    if (r.success) { showToast('Payment processed successfully!'); loadBilling(); }
    else showToast(r.error || 'Failed', 'error');
}

// ============================================================================
// PAYMENTS
// ============================================================================
async function loadPayments() {
    const d = await api('/api/payments');
    const main = document.getElementById('main-content');
    // Compute stats
    const total = d.payments.reduce((s, p) => s + p.amount_paid, 0);
    const methods = {};
    d.payments.forEach(p => { methods[p.payment_method] = (methods[p.payment_method] || 0) + 1; });

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Payment History</h1></div>
        <div class="kpi-grid">
            <div class="kpi-card green"><div class="kpi-icon">💰</div><div class="kpi-label">Total Payments</div><div class="kpi-value">${d.payments.length}</div><div class="kpi-sub">Transactions recorded</div></div>
            <div class="kpi-card blue"><div class="kpi-icon">💵</div><div class="kpi-label">Total Amount</div><div class="kpi-value">${$(total)}</div><div class="kpi-sub">All-time collected</div></div>
            <div class="kpi-card purple"><div class="kpi-icon">💳</div><div class="kpi-label">Credit Card</div><div class="kpi-value">${methods['CREDIT_CARD'] || 0}</div><div class="kpi-sub">transactions</div></div>
            <div class="kpi-card teal"><div class="kpi-icon">🏦</div><div class="kpi-label">Bank Transfer</div><div class="kpi-value">${methods['BANK_TRANSFER'] || 0}</div><div class="kpi-sub">transactions</div></div>
        </div>
        <div class="grid-2">
            <div class="card"><div class="card-header"><span class="card-title">Payment Methods Distribution</span></div><div class="card-body"><div id="chart-pay-methods"></div></div></div>
            <div class="card"><div class="card-header"><span class="card-title">Recent Large Payments</span></div>
                <div class="table-wrapper"><table><tr><th>Customer</th><th>Amount</th><th>Method</th><th>Date</th></tr>
                    ${d.payments.sort((a, b) => b.amount_paid - a.amount_paid).slice(0, 6).map(p => `<tr><td>${p.full_name}</td><td style="font-weight:700">${$(p.amount_paid)}</td><td>${statusBadge(p.payment_method)}</td><td>${fmtDate(p.payment_date)}</td></tr>`).join('')}
                </table></div>
            </div>
        </div>
        <div class="card"><div class="card-header"><span class="card-title">All Transactions</span></div>
            <div class="table-wrapper"><table><tr><th>ID</th><th>Invoice</th><th>Customer</th><th>Amount</th><th>Method</th><th>Reference</th><th>Date</th></tr>
                ${d.payments.sort((a, b) => (b.payment_date || '').localeCompare(a.payment_date || '')).map(p => `<tr>
                    <td>#${p.payment_id}</td><td>#${p.invoice_id}</td><td>${p.full_name}</td>
                    <td style="font-weight:600;color:var(--green)">${$(p.amount_paid)}</td>
                    <td>${statusBadge(p.payment_method)}</td>
                    <td><code style="font-size:11px">${p.transaction_ref || '—'}</code></td>
                    <td>${fmtDate(p.payment_date)}</td>
                </tr>`).join('')}
            </table></div>
        </div>
    `;
    const mColors = { CREDIT_CARD: '#8B5CF6', BANK_TRANSFER: '#3B82F6', CASH: '#22C55E', CHECK: '#F97316' };
    renderBarChart('chart-pay-methods', Object.entries(methods).map(([k, v]) => ({ label: k.replace('_', ' '), value: v, color: mColors[k] || '#64748B', display: String(v) })));
}

// ============================================================================
// ANALYTICS
// ============================================================================
async function loadAnalytics() {
    const [consumption, revenue, collection, anomalies] = await Promise.all([
        api('/api/analytics/consumption'), api('/api/analytics/revenue'), api('/api/analytics/collection'), api('/api/analytics/anomalies')
    ]);
    const main = document.getElementById('main-content');
    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Consumption Analytics</h1></div>
        <div class="grid-2">
            <div class="card"><div class="card-header"><span class="card-title">📊 Consumption by Zone</span></div><div class="card-body"><div id="chart-cz"></div></div></div>
            <div class="card"><div class="card-header"><span class="card-title">💰 Revenue by Zone</span></div><div class="card-body"><div id="chart-rz"></div></div></div>
        </div>
        <div class="grid-2">
            <div class="card"><div class="card-header"><span class="card-title">🏆 Top 10 Consumers</span></div>
                <div class="table-wrapper"><table><tr><th>#</th><th>User</th><th>Zone</th><th>Utility</th><th>Total Usage</th></tr>
                    ${consumption.topConsumers.map((c, i) => `<tr>
                        <td style="font-weight:700;color:${i < 3 ? 'var(--orange)' : 'var(--text-secondary)'}">${i < 3 ? '🏅' : '  '} ${i + 1}</td>
                        <td style="font-weight:500">${c.full_name}</td><td>${c.city_zone}</td>
                        <td>${utilIcon(c.utility_type)} ${c.utility_type}</td>
                        <td style="font-weight:600">${c.total_consumption.toLocaleString('en-US', { maximumFractionDigits: 0 })}</td>
                    </tr>`).join('')}
                </table></div>
            </div>
            <div class="card"><div class="card-header"><span class="card-title">📈 Collection Efficiency</span></div><div class="card-body"><div id="chart-coll"></div></div></div>
        </div>
        <div class="grid-2">
            <div class="card"><div class="card-header"><span class="card-title">⚠️ Anomaly Detections</span></div>
                <div class="table-wrapper"><table><tr><th>Meter</th><th>User</th><th>Utility</th><th>Zone</th><th>Reading</th><th>Date</th><th>Flag</th></tr>
                    ${anomalies.anomalies.length ? anomalies.anomalies.map(a => `<tr>
                        <td><code>${a.meter_serial}</code></td><td>${a.full_name}</td>
                        <td>${utilIcon(a.utility_type)} ${a.utility_type}</td><td>${a.city_zone}</td>
                        <td style="font-weight:600;color:var(--red)">${a.consumption_value.toLocaleString('en-US', { maximumFractionDigits: 1 })}</td>
                        <td>${fmtDate(a.reading_date)}</td><td>${statusBadge('CRITICAL')}</td>
                    </tr>`).join('') : '<tr><td colspan="7" style="text-align:center;padding:20px;color:var(--text-secondary)">No anomalies detected ✅</td></tr>'}
                </table></div>
            </div>
            <div class="card"><div class="card-header"><span class="card-title">⚡ Consumption by Utility Type</span></div><div class="card-body"><div id="chart-cu"></div></div></div>
        </div>
    `;
    const colors = ['#3B82F6', '#14B8A6', '#8B5CF6', '#F97316'];
    const cz = {}; consumption.byZone.forEach(r => { cz[r.city_zone] = (cz[r.city_zone] || 0) + r.total; });
    renderBarChart('chart-cz', Object.entries(cz).map(([k, v], i) => ({ label: k, value: v, color: colors[i % 4], display: v.toLocaleString('en-US', { maximumFractionDigits: 0 }) })));
    const rz = {}; revenue.revenue.forEach(r => { rz[r.city_zone] = (rz[r.city_zone] || 0) + r.revenue; });
    renderBarChart('chart-rz', Object.entries(rz).map(([k, v], i) => ({ label: k, value: v, color: colors[i % 4], display: $(v) })));
    const cu = {}; consumption.byZone.forEach(r => { cu[r.utility_type] = (cu[r.utility_type] || 0) + r.total; });
    const uc = { ELECTRICITY: '#3B82F6', WATER: '#14B8A6', GAS: '#F97316' };
    renderBarChart('chart-cu', Object.entries(cu).map(([k, v]) => ({ label: `${utilIcon(k)} ${k}`, value: v, color: uc[k], display: v.toLocaleString('en-US', { maximumFractionDigits: 0 }) })));
    // Collection
    if (collection.collection.length) {
        renderStackedBars('chart-coll', collection.collection.map(c => ({
            label: c.month, segments: [
                { name: 'Paid', value: c.collected || 0, color: '#22C55E', display: $(c.collected) },
                { name: 'Pending', value: c.pending || 0, color: '#EAB308', display: $(c.pending) },
                { name: 'Overdue', value: c.overdue || 0, color: '#EF4444', display: $(c.overdue) }
            ]
        })));
    }
}

// ============================================================================
// MAINTENANCE
// ============================================================================
async function loadMaintenance() {
    const d = await api('/api/maintenance');
    const main = document.getElementById('main-content');
    const byStatus = { OPEN: [], IN_PROGRESS: [], RESOLVED: [], CANCELLED: [] };
    d.requests.forEach(r => { if (byStatus[r.status]) byStatus[r.status].push(r); });

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Maintenance Requests</h1>
            <div class="page-actions"><button class="btn btn-primary" onclick="showNewRequest()">+ Create Request</button></div></div>
        <div class="kpi-grid">
            <div class="kpi-card blue"><div class="kpi-icon">📋</div><div class="kpi-label">Open</div><div class="kpi-value">${d.stats.open}</div><div class="kpi-sub">Awaiting assignment</div></div>
            <div class="kpi-card orange"><div class="kpi-icon">🔄</div><div class="kpi-label">In Progress</div><div class="kpi-value">${d.stats.in_progress}</div><div class="kpi-sub">Being worked on</div></div>
            <div class="kpi-card green"><div class="kpi-icon">✅</div><div class="kpi-label">Resolved</div><div class="kpi-value">${d.stats.resolved}</div><div class="kpi-sub">Successfully closed</div></div>
            <div class="kpi-card red"><div class="kpi-icon">🚨</div><div class="kpi-label">Critical</div><div class="kpi-value">${d.stats.critical}</div><div class="kpi-sub">Needs immediate attention</div></div>
        </div>
        <div class="kanban-board">
            ${['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CANCELLED'].map(status => `
                <div class="kanban-col">
                    <div class="kanban-col-header ${status === 'OPEN' ? 'open-h' : status === 'IN_PROGRESS' ? 'progress-h' : status === 'RESOLVED' ? 'resolved-h' : 'cancelled-h'}">
                        ${status.replace('_', ' ')} (${(byStatus[status] || []).length})
                    </div>
                    ${(byStatus[status] || []).map(r => `
                        <div class="kanban-card priority-${r.priority}">
                            <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:4px">
                                <span style="font-size:11px;color:var(--text-secondary)">#MR-${r.request_id}</span>${statusBadge(r.priority)}
                            </div>
                            <div class="kanban-card-title">${r.request_type}</div>
                            <div class="kanban-card-meta">${utilIcon(r.utility_type)} <code>${r.meter_serial}</code></div>
                            <div class="kanban-card-meta" style="font-size:11px;margin-top:4px">${(r.description || '').substring(0, 70)}${r.description?.length > 70 ? '...' : ''}</div>
                            <div class="kanban-card-footer">
                                <span style="font-size:11px;color:var(--text-secondary)">👤 ${r.assigned_technician || 'Unassigned'}</span>
                                <select onchange="updateStatus(${r.request_id},this.value)" style="font-size:11px">
                                    ${['OPEN', 'IN_PROGRESS', 'RESOLVED', 'CANCELLED'].map(s => `<option ${s === r.status ? 'selected' : ''}>${s}</option>`).join('')}
                                </select>
                            </div>
                            <div style="font-size:10px;color:var(--text-light);margin-top:6px">${fmtDateTime(r.created_date)}</div>
                        </div>
                    `).join('')}
                </div>
            `).join('')}
        </div>
    `;
}
function showNewRequest() {
    openModal('Create Maintenance Request', `
        <div class="form-group"><label>Meter ID</label><input type="number" id="req-meter" value="1" min="1"></div>
        <div class="form-group"><label>Request Type</label>
            <select id="req-type"><option>Meter Repair</option><option>Calibration Check</option><option>Meter Replacement</option><option>Leak Investigation</option><option>Anomaly Investigation</option><option>Firmware Update</option><option>Battery Replacement</option><option>Sensor Cleaning</option></select></div>
        <div class="form-group"><label>Priority</label>
            <select id="req-priority"><option>LOW</option><option selected>MEDIUM</option><option>HIGH</option><option>CRITICAL</option></select></div>
        <div class="form-group"><label>Description</label><textarea id="req-desc" rows="3" placeholder="Describe the issue..."></textarea></div>
        <div class="form-actions"><button class="btn btn-secondary" onclick="closeModal()">Cancel</button>
            <button class="btn btn-primary" onclick="submitReq()">Create</button></div>
    `);
}
async function submitReq() {
    const r = await apiPost('/api/maintenance', { meter_id: +document.getElementById('req-meter').value, request_type: document.getElementById('req-type').value, priority: document.getElementById('req-priority').value, description: document.getElementById('req-desc').value });
    closeModal(); if (r.success) { showToast('Request created!'); loadMaintenance(); } else showToast(r.error || 'Failed', 'error');
}
async function updateStatus(id, status) { await apiPatch(`/api/maintenance/${id}`, { status }); showToast(`#MR-${id} → ${status}`); loadMaintenance(); }

// ============================================================================
// AUDIT LOG
// ============================================================================
async function loadAudit() {
    const d = await api('/api/audit');
    const main = document.getElementById('main-content');
    // Group by table
    const tables = {};
    d.logs.forEach(l => { tables[l.table_name] = (tables[l.table_name] || 0) + 1; });
    const ops = {};
    d.logs.forEach(l => { ops[l.operation_type] = (ops[l.operation_type] || 0) + 1; });

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Audit Log</h1>
            <div class="page-actions"><span style="color:var(--text-secondary);font-size:13px">📜 System-wide activity tracking</span></div></div>
        <div class="kpi-grid">
            <div class="kpi-card blue"><div class="kpi-icon">📝</div><div class="kpi-label">Total Events</div><div class="kpi-value">${d.logs.length}</div><div class="kpi-sub">Audit trail entries</div></div>
            <div class="kpi-card green"><div class="kpi-icon">➕</div><div class="kpi-label">Inserts</div><div class="kpi-value">${ops['INSERT'] || 0}</div><div class="kpi-sub">New records created</div></div>
            <div class="kpi-card orange"><div class="kpi-icon">✏️</div><div class="kpi-label">Updates</div><div class="kpi-value">${ops['UPDATE'] || 0}</div><div class="kpi-sub">Records modified</div></div>
            <div class="kpi-card red"><div class="kpi-icon">🗑️</div><div class="kpi-label">Deletes</div><div class="kpi-value">${ops['DELETE'] || 0}</div><div class="kpi-sub">Records removed</div></div>
        </div>
        <div class="grid-2">
            <div class="card"><div class="card-header"><span class="card-title">Events by Table</span></div><div class="card-body"><div id="chart-audit-tables"></div></div></div>
            <div class="card"><div class="card-header"><span class="card-title">Events by Operation</span></div><div class="card-body"><div id="chart-audit-ops"></div></div></div>
        </div>
        <div class="card"><div class="card-header"><span class="card-title">Event Log</span></div>
            <div class="table-wrapper"><table>
                <tr><th>ID</th><th>Timestamp</th><th>Table</th><th>Operation</th><th>Record</th><th>Changed By</th><th>Old Values</th><th>New Values</th></tr>
                ${d.logs.map(l => `<tr>
                    <td>#${l.audit_id}</td>
                    <td style="font-size:12px">${fmtDateTime(l.changed_at)}</td>
                    <td><code style="font-size:12px">${l.table_name}</code></td>
                    <td>${statusBadge(l.operation_type)}</td>
                    <td>#${l.record_id}</td>
                    <td>${badge(l.changed_by || 'system', 'blue')}</td>
                    <td style="font-size:11px;max-width:150px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--text-secondary)">${l.old_values || '—'}</td>
                    <td style="font-size:11px;max-width:150px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap">${l.new_values || '—'}</td>
                </tr>`).join('')}
            </table></div>
        </div>
    `;
    const tColors = { 'users': '#3B82F6', 'meters': '#14B8A6', 'invoices': '#8B5CF6', 'payments': '#22C55E', 'readings': '#F97316', 'maintenance_requests': '#EF4444', 'bill_rates': '#EAB308' };
    renderBarChart('chart-audit-tables', Object.entries(tables).map(([k, v]) => ({ label: k, value: v, color: tColors[k] || '#64748B', display: String(v) })));
    renderBarChart('chart-audit-ops', Object.entries(ops).map(([k, v]) => ({ label: k, value: v, color: { INSERT: '#22C55E', UPDATE: '#3B82F6', DELETE: '#EF4444' }[k] || '#64748B', display: String(v) })));
}

// ============================================================================
// DATABASE EXPLORER
// ============================================================================
async function loadDatabase() {
    const d = await api('/api/db/tables');
    const main = document.getElementById('main-content');
    const totalRows = d.tables.reduce((s, t) => s + t.rowCount, 0);
    const totalCols = d.tables.reduce((s, t) => s + t.columnCount, 0);

    const tableIcons = {
        users: '👥', meters: '📡', readings: '📊', bill_rates: '💲',
        invoices: '📋', payments: '💳', audit_log: '📜', maintenance_requests: '🔧'
    };
    const tableColors = {
        users: 'blue', meters: 'teal', readings: 'purple', bill_rates: 'orange',
        invoices: 'green', payments: 'blue', audit_log: 'orange', maintenance_requests: 'red'
    };

    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">Database Explorer</h1>
            <div class="page-actions"><span style="color:var(--text-secondary);font-size:13px">🗄️ SQLite Database · ${d.tables.length} tables</span></div></div>
        <div class="kpi-grid">
            <div class="kpi-card blue"><div class="kpi-icon">🗄️</div><div class="kpi-label">Tables</div><div class="kpi-value">${d.tables.length}</div><div class="kpi-sub">Database objects</div></div>
            <div class="kpi-card purple"><div class="kpi-icon">📊</div><div class="kpi-label">Total Rows</div><div class="kpi-value">${totalRows.toLocaleString()}</div><div class="kpi-sub">Across all tables</div></div>
            <div class="kpi-card teal"><div class="kpi-icon">📐</div><div class="kpi-label">Total Columns</div><div class="kpi-value">${totalCols}</div><div class="kpi-sub">All table columns</div></div>
            <div class="kpi-card orange"><div class="kpi-icon">⌨️</div><div class="kpi-label">SQL Query</div><div class="kpi-value">→</div><div class="kpi-sub" style="cursor:pointer" onclick="navigateTo('query')">Run custom queries</div></div>
        </div>
        <div class="db-table-grid">
            ${d.tables.map(t => {
        const icon = tableIcons[t.name] || '📁';
        const color = tableColors[t.name] || 'blue';
        return `<div class="db-table-card" onclick="viewTable('${t.name}')">
                    <div class="db-table-card-icon ${color}">${icon}</div>
                    <div class="db-table-card-name">${t.name}</div>
                    <div class="db-table-card-stats">
                        <span><strong>${t.rowCount.toLocaleString()}</strong> rows</span>
                        <span><strong>${t.columnCount}</strong> columns</span>
                    </div>
                    <div class="db-table-card-action">Click to explore →</div>
                </div>`;
    }).join('')}
        </div>
    `;
}

async function viewTable(name) {
    const d = await api(`/api/db/table/${name}`);
    const colTable = d.columns.map(c => `<tr>
        <td style="font-weight:600">${c.name}</td>
        <td><code style="font-size:11px;background:var(--bg-secondary);padding:2px 8px;border-radius:4px">${c.type || 'TEXT'}</code></td>
        <td>${c.notnull ? badge('NOT NULL', 'orange') : badge('NULLABLE', 'gray')}</td>
        <td>${c.pk ? badge('PRIMARY KEY', 'blue') : '—'}</td>
        <td style="font-size:11px;color:var(--text-secondary)">${c.dflt_value || '—'}</td>
    </tr>`).join('');

    const dataCols = d.columns.map(c => c.name);
    const dataRows = d.rows.slice(0, 20).map(row => `<tr>${dataCols.map(c => {
        const val = row[c];
        const display = val === null ? '<span style="color:var(--text-light);font-style:italic">NULL</span>' : String(val).length > 40 ? String(val).substring(0, 40) + '…' : val;
        return `<td style="font-size:12px">${display}</td>`;
    }).join('')}</tr>`).join('');

    openModal(`🗄️ ${name}`, `
        <div style="margin-bottom:12px;display:flex;gap:12px;align-items:center">
            <span style="font-size:13px;color:var(--text-secondary)">${d.rowCount.toLocaleString()} total rows · ${d.columns.length} columns</span>
            <button class="btn btn-sm btn-primary" onclick="navigateTo('query');closeModal();setTimeout(()=>{const ta=document.getElementById('query-input');if(ta){ta.value='SELECT * FROM ${name} LIMIT 50';runQuery();}},400)">⌨️ Query this table</button>
        </div>
        <h4 style="margin:8px 0 6px;font-size:13px;color:var(--text-secondary)">📐 Column Definitions</h4>
        <div class="table-wrapper" style="margin-bottom:16px"><table>
            <tr><th>Column</th><th>Type</th><th>Nullable</th><th>Key</th><th>Default</th></tr>
            ${colTable}
        </table></div>
        <h4 style="margin:8px 0 6px;font-size:13px;color:var(--text-secondary)">📊 Sample Data (first ${Math.min(d.rows.length, 20)} rows)</h4>
        <div class="table-wrapper"><table>
            <tr>${dataCols.map(c => `<th>${c}</th>`).join('')}</tr>
            ${dataRows || '<tr><td colspan="99" style="text-align:center;padding:20px;color:var(--text-secondary)">No data in this table</td></tr>'}
        </table></div>
    `);
}

// ============================================================================
// SQL QUERY EDITOR
// ============================================================================
async function loadQueryEditor() {
    const main = document.getElementById('main-content');
    main.innerHTML = `
        <div class="page-header"><h1 class="page-title">SQL Query Editor</h1>
            <div class="page-actions"><span style="color:var(--text-secondary);font-size:13px">⌨️ Execute read-only SQL queries</span></div></div>
        <div class="card">
            <div class="card-header"><span class="card-title">✍️ Write Query</span>
                <div style="display:flex;gap:8px">
                    <button class="btn btn-sm btn-secondary" onclick="document.getElementById('query-input').value=''">🗑️ Clear</button>
                    <button class="btn btn-sm btn-primary" onclick="runQuery()" id="run-query-btn">▶ Run Query</button>
                </div>
            </div>
            <div class="card-body" style="padding:0">
                <textarea id="query-input" class="query-editor" spellcheck="false" placeholder="-- Write your SQL query here...&#10;-- Only SELECT queries are allowed&#10;&#10;SELECT * FROM users LIMIT 10;"></textarea>
            </div>
        </div>
        <div class="card">
            <div class="card-header"><span class="card-title">💡 Example Queries</span></div>
            <div class="card-body example-queries">
                <button class="example-query-btn" onclick="setQuery('SELECT * FROM users LIMIT 20')">👥 All Users</button>
                <button class="example-query-btn" onclick="setQuery('SELECT u.full_name, u.city_zone, u.account_type, u.outstanding_balance FROM users u WHERE u.outstanding_balance > 100 ORDER BY u.outstanding_balance DESC')">💰 High Balance Users</button>
                <button class="example-query-btn" onclick="setQuery('SELECT m.meter_serial, m.utility_type, m.meter_status, u.full_name, u.city_zone FROM meters m JOIN users u ON m.user_id = u.user_id')">📡 Meters + Owners</button>
                <button class="example-query-btn" onclick="setQuery('SELECT u.city_zone, m.utility_type, COUNT(*) as meter_count, SUM(CASE WHEN m.meter_status = \\&quot;FAULTY\\&quot; THEN 1 ELSE 0 END) as faulty_count FROM meters m JOIN users u ON m.user_id = u.user_id GROUP BY u.city_zone, m.utility_type')">📊 Meters by Zone</button>
                <button class="example-query-btn" onclick="setQuery('SELECT i.invoice_id, u.full_name, m.meter_serial, m.utility_type, i.total_amount, i.invoice_status FROM invoices i JOIN users u ON i.user_id = u.user_id JOIN meters m ON i.meter_id = m.meter_id WHERE i.invoice_status = \\&quot;OVERDUE\\&quot; ORDER BY i.total_amount DESC')">🚨 Overdue Invoices</button>
                <button class="example-query-btn" onclick="setQuery('SELECT p.payment_id, u.full_name, p.amount_paid, p.payment_method, p.payment_date FROM payments p JOIN users u ON p.user_id = u.user_id ORDER BY p.payment_date DESC LIMIT 25')">💵 Recent Payments</button>
                <button class="example-query-btn" onclick="setQuery('SELECT r.meter_id, m.meter_serial, m.utility_type, COUNT(*) as anomaly_count FROM readings r JOIN meters m ON r.meter_id = m.meter_id WHERE r.quality_flag = \\&quot;ANOMALY\\&quot; GROUP BY r.meter_id ORDER BY anomaly_count DESC')">⚠️ Anomaly Counts</button>
                <button class="example-query-btn" onclick="setQuery('SELECT name, sql FROM sqlite_master WHERE type = \\&quot;table\\&quot; ORDER BY name')">🏗️ Table Schemas</button>
            </div>
        </div>
        <div id="query-results"></div>
    `;
    // Enable Ctrl+Enter to run
    document.getElementById('query-input').addEventListener('keydown', (e) => {
        if ((e.ctrlKey || e.metaKey) && e.key === 'Enter') { e.preventDefault(); runQuery(); }
        // Tab inserts spaces
        if (e.key === 'Tab') { e.preventDefault(); const ta = e.target; const s = ta.selectionStart; ta.value = ta.value.substring(0, s) + '    ' + ta.value.substring(ta.selectionEnd); ta.selectionStart = ta.selectionEnd = s + 4; }
    });
}

function setQuery(sql) {
    const ta = document.getElementById('query-input');
    if (ta) { ta.value = sql.replace(/\\&quot;/g, '"'); ta.focus(); }
}

async function runQuery() {
    const sql = document.getElementById('query-input')?.value;
    if (!sql?.trim()) { showToast('Please enter a SQL query', 'error'); return; }
    const resultsDiv = document.getElementById('query-results');
    const btn = document.getElementById('run-query-btn');
    if (btn) { btn.disabled = true; btn.textContent = '⏳ Running...'; }
    resultsDiv.innerHTML = '<div class="loading"><div class="spinner"></div></div>';

    try {
        const r = await fetch('/api/db/query', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ sql }) });
        const d = await r.json();

        if (d.error) {
            resultsDiv.innerHTML = `<div class="card"><div class="query-error">
                <div class="query-error-title">❌ Query Error</div>
                <div class="query-error-msg">${d.error}</div>
            </div></div>`;
            return;
        }

        window.queryResultData = d.rows;
        resultsDiv.innerHTML = `
            <div class="card">
                <div class="card-header">
                    <span class="card-title">📊 Results</span>
                    <div class="query-stats">
                        <span>${badge(d.rowCount + ' rows', 'blue')}</span>
                        <span>${badge(d.elapsed + 'ms', 'green')}</span>
                        <span>${badge(d.columns.length + ' columns', 'purple')}</span>
                        ${d.rows.length ? `<button class="btn btn-sm btn-secondary" onclick="exportToCsv('query_results.csv', window.queryResultData)">📥 Export CSV</button>` : ''}
                    </div>
                </div>
                ${d.rows.length ? `<div class="table-wrapper query-results-table"><table>
                    <tr>${d.columns.map(c => `<th>${c}</th>`).join('')}</tr>
                    ${d.rows.map(row => `<tr>${d.columns.map(c => {
            const val = row[c];
            const display = val === null ? '<span style="color:var(--text-light);font-style:italic">NULL</span>' : String(val).length > 60 ? String(val).substring(0, 60) + '…' : val;
            return `<td style="font-size:12px">${display}</td>`;
        }).join('')}</tr>`).join('')}
                </table></div>` : '<div class="empty-state"><div class="empty-state-icon">📭</div><div class="empty-state-text">Query returned no results</div></div>'}
            </div>
        `;
    } catch (e) {
        resultsDiv.innerHTML = `<div class="card"><div class="query-error">
            <div class="query-error-title">❌ Network Error</div>
            <div class="query-error-msg">${e.message}</div>
        </div></div>`;
    } finally {
        if (btn) { btn.disabled = false; btn.textContent = '▶ Run Query'; }
    }
}

// ============ INIT ============
navigateTo('dashboard');
