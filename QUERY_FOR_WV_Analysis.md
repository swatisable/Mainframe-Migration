# Analysis: QUERY FOR WV.sql

## Overview

This SQL query retrieves **open case records for West Virginia (WV)** by joining two mainframe tables — `ARTCASE` (cases) and `ARTINDV` (individuals). It is part of a mainframe-based case management system (client code `645`).

## Tables Used

| Table    | Alias | Description                  |
|----------|-------|------------------------------|
| ARTCASE  | A     | Case records                 |
| ARTINDV  | I     | Individual/person records    |

## Join Condition

The tables are joined on:

- `A.INDV_ID = I.INDV_ID` — links a case to an individual
- `A.CLIENT_CD = I.CLIENT_CD` — ensures both records belong to the same client
- Both filtered to `CLIENT_CD = '645'`

## Filter Criteria

| Column              | Condition                                                  | Purpose                                      |
|---------------------|------------------------------------------------------------|----------------------------------------------|
| `A.CONTEXT_CD`      | `IN ('CTSCASWV', 'CTSESTWV', 'CTSCASCH-WV')`             | Filters to WV-specific case contexts         |
| `A.CLIENT_CD`       | `= '645'`                                                 | Restricts to client 645                      |
| `A.CASE_STATUS_CD`  | `= 'OPEN'`                                                | Only open cases                              |
| `A.CASE_OPEN_DT`    | `= CURRENT-DATE`                                          | Cases opened today                           |
| `A.DOS_FROM_DT`     | `>= CURRENT-DATE`                                         | Date of service on or after today            |

## Issues Found

### 1. Syntax Error — Extra Semicolons (Critical)

```sql
AND SUBSTR(A.CASE_STATUS_CD,1,4) = 'OPEN' ;;;;;
AND  A.CASE_OPEN_DT   = CURRENT-DATE
AND  A.DOS_FROM_DT   >= CURRENT-DATE
```

Line 12 ends with `;;;;;` which **terminates the SQL statement prematurely**. The conditions on lines 13–14 (`CASE_OPEN_DT` and `DOS_FROM_DT`) will **never be executed** as part of this query.

**Fix:** Remove the semicolons from line 12.

### 2. Redundant Condition

The `SUBSTR(A.CASE_STATUS_CD,1,4) = 'OPEN'` check on line 12 is **redundant** because line 11 already requires `A.CASE_STATUS_CD = 'OPEN'` (exact match). The `SUBSTR` check adds no additional filtering value.

**Recommendation:** Remove the `SUBSTR` condition entirely.

### 3. Implicit Join (Legacy Style)

The query uses a **comma-separated implicit join** (ANSI-89 style) rather than explicit `JOIN ... ON` syntax (ANSI-92). While functionally equivalent, explicit joins are preferred for clarity and maintainability.

## Corrected Query

```sql
SELECT *
FROM   ARTCASE A
JOIN   ARTINDV I
  ON   A.INDV_ID   = I.INDV_ID
 AND   A.CLIENT_CD = I.CLIENT_CD
WHERE  A.CONTEXT_CD IN ('CTSCASWV', 'CTSESTWV', 'CTSCASCH-WV')
  AND  A.CLIENT_CD      = '645'
  AND  I.CLIENT_CD      = '645'
  AND  A.CASE_STATUS_CD = 'OPEN'
  AND  A.CASE_OPEN_DT   = CURRENT_DATE
  AND  A.DOS_FROM_DT   >= CURRENT_DATE;
```

### Changes Made

1. Removed the extra semicolons on the `SUBSTR` line.
2. Removed the redundant `SUBSTR` condition.
3. Converted to explicit `JOIN` syntax.
4. Changed `CURRENT-DATE` to `CURRENT_DATE` (standard SQL; use `CURRENT-DATE` if targeting DB2 specifically).

## Migration Notes

- The tables `ARTCASE` and `ARTINDV` appear to be **mainframe/DB2** tables. Migration to a modern RDBMS (e.g., PostgreSQL, SQL Server) may require adjusting date functions (`CURRENT-DATE` → `CURRENT_DATE` or `GETDATE()`).
- The `SELECT *` should be replaced with explicit column names for production use.
- Context codes (`CTSCASWV`, `CTSESTWV`, `CTSCASCH-WV`) suggest a naming convention that encodes state and case type — consider normalizing these into a lookup table during migration.
