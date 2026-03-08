# 🏙️ Smart City Utility Management System

A **production-ready Oracle Database project** that tracks real-time utility consumption from IoT smart meters, calculates bills using dynamic tiered pricing, manages maintenance requests, and provides analytics for city infrastructure management.

## 📋 Technology Stack

- **Oracle Database 19c** or later
- **PL/SQL** for business logic
- **SQL*Plus / SQL Developer** for execution
- Oracle Advanced Security features (VPD)
- Partitioning & indexing strategies

---

## 📁 Project Structure

```
DBMS/
├── README.md                              # This file
├── schema/
│   ├── 01_create_tables.sql               # All 8 tables with constraints
│   ├── 02_add_constraints.sql             # Additional validation constraints
│   └── 03_create_indexes.sql              # B-Tree, Bitmap, Function-based indexes
├── procedures/
│   ├── 01_generate_monthly_bill.sql       # Tiered billing engine
│   ├── 02_process_payment.sql             # Payment processing
│   └── 03_anomaly_alert.sql               # Real-time anomaly alerting
├── triggers/
│   ├── 01_trg_update_balance.sql          # Balance update on payment
│   ├── 02_trg_audit_invoices.sql          # Invoice audit trail
│   ├── 03_trg_check_billing_overlap.sql   # Prevent overlapping bills
│   ├── 04_trg_audit_users.sql             # User changes audit
│   └── 05_trg_meter_status_check.sql      # Validate meter status on reading
├── views/
│   ├── 01_consumption_analysis.sql        # Consumption analysis view
│   ├── 02_revenue_analytics.sql           # Revenue breakdown query
│   ├── 03_anomaly_detection.sql           # Z-score anomaly detection
│   └── 04_materialized_views.sql          # Materialized views + scheduler
├── security/
│   ├── 01_vpd_policies.sql                # Virtual Private Database policies
│   └── 02_roles_and_grants.sql            # Role-based access control
├── tests/
│   ├── 01_sample_data.sql                 # Sample data generation
│   └── 02_test_scenarios.sql              # Validation test cases
└── docs/
    └── schema_design_notes.md             # Schema design documentation
```

---

## 🚀 Deployment Order

Run the SQL files in this sequence on your Oracle environment:

| Step | File | Description |
|------|------|-------------|
| 1 | `schema/01_create_tables.sql` | Create all 8 tables |
| 2 | `schema/02_add_constraints.sql` | Add validation constraints |
| 3 | `schema/03_create_indexes.sql` | Create all indexes |
| 4 | `tests/01_sample_data.sql` | Populate sample data |
| 5 | `procedures/*.sql` | Create stored procedures |
| 6 | `triggers/*.sql` | Create triggers |
| 7 | `views/*.sql` | Create views & materialized views |
| 8 | `security/*.sql` | Apply security policies |
| 9 | `tests/02_test_scenarios.sql` | Run test scenarios |

---

## 📦 Implementation Progress

### Phase 1: Foundation
- [x] Create all tables with proper constraints
- [x] Implement primary and foreign keys
- [x] Add check constraints and unique constraints
- [x] Create all indexes (B-Tree and Bitmap)
- [x] Set up table partitioning on READINGS
- [x] Implement audit log infrastructure

### Phase 2: Business Logic
- [ ] Create generate_monthly_bill procedure
- [ ] Implement all triggers (balance update, audit, overlap check)
- [ ] Create analytical views and queries
- [ ] Build materialized views for reporting

### Phase 3: Security & Optimization
- [ ] Implement Virtual Private Database policies
- [ ] Create roles and grant privileges

### Phase 4: Testing & Documentation
- [ ] Generate comprehensive test data
- [ ] Execute all test scenarios
- [ ] Document schema design

---

## 🎯 Success Criteria

| Area | Weight | Description |
|------|--------|-------------|
| Schema Design | 25% | Proper normalization, constraints, relationships |
| PL/SQL Complexity | 25% | Sophisticated procedures, triggers, error handling |
| Query Optimization | 20% | Indexes, partitioning, execution plans |
| Security | 15% | VPD policies and role-based access control |
| Advanced Features | 15% | Analytical queries, materialized views, automation |
