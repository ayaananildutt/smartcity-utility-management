# Schema Design Documentation

## Entity-Relationship Overview

```mermaid
erDiagram
    USERS ||--o{ METERS : "owns"
    USERS ||--o{ INVOICES : "billed_to"
    USERS ||--o{ PAYMENTS : "makes"
    USERS ||--o{ MAINTENANCE_REQUESTS : "submits"
    METERS ||--o{ READINGS : "produces"
    METERS ||--o{ INVOICES : "generates"
    METERS ||--o{ MAINTENANCE_REQUESTS : "requires"
    INVOICES ||--o{ PAYMENTS : "paid_by"
    BILL_RATES }o--|| INVOICES : "applied_to"
```

## Table Summary

| Table | Purpose | Rows (est.) | Partitioned | Key Constraints |
|-------|---------|-------------|-------------|-----------------|
| USERS | Account holders | 100+ | No | Email/SSN unique, balance >= 0 |
| METERS | IoT devices | 233+ | No | Serial unique, FK to USERS |
| READINGS | Time-series data | 42,000+ | **Yes** (monthly) | Composite PK, FK to METERS |
| BILL_RATES | Tiered pricing | 22 | No | Tier ordering, date ranges |
| INVOICES | Generated bills | Variable | No | Period non-overlap, amount check |
| PAYMENTS | Transactions | Variable | No | FK to INVOICES & USERS |
| AUDIT_LOG | Change tracking | Auto-grow | No | Trigger-populated |
| MAINTENANCE_REQUESTS | Service tickets | 20+ | No | FK to METERS & USERS |

## Normalization

All tables are in **3rd Normal Form (3NF)**:
- **1NF**: All columns contain atomic values, no repeating groups
- **2NF**: No partial dependencies (all non-key attributes depend on the full primary key)
- **3NF**: No transitive dependencies (non-key attributes don't depend on other non-key attributes)

## Partitioning Strategy

The `READINGS` table uses **interval range partitioning** on `reading_date`:
- New partitions are auto-created monthly
- Enables partition pruning for date-range queries
- LOCAL indexes align with partition boundaries for performance

## Index Strategy

| Type | Count | Use Case |
|------|-------|----------|
| B-Tree | 15+ | Equality/range searches, FK lookups |
| Bitmap | 6 | Low-cardinality analytical filters |
| Function-based | 3 | Date truncation, case-insensitive search |
| Composite | 3+ | Multi-column covering indexes |

## Security Model

- **VPD (Row-Level Security)**: Users see only their own invoices, payments, and meters
- **RBAC**: 3 roles (customer, admin, analyst) with least-privilege grants
