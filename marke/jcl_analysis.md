# JCL Analysis Report — PWTWVCDF

## 1. Program Overview

| Attribute | Value |
|---|---|
| **Job Name** | `PWTWVCDF` |
| **Description** | Update DB2 claim tables (ARTCCLM, ARTCLKP, ARTCTPK) with encounter claims for West Virginia (WV) |
| **Job Class** | `P` |
| **Message Class** | `J` |
| **User / Group** | `DP3BTCH` / `TS2GRP` |
| **Execution System** | MVS2 (required for DB2 access on ECPROD) |
| **Condition Code** | `COND=(8,LE)` — job steps bypass when prior return code ≤ 8 |
| **Account Info** | `(602320,WVT)` |
| **JCL Library (JOBLIB)** | `P.HMSY.LINKLIB` |

---

## 2. JCL Symbolic Parameters

| Symbol | SET Value | Purpose |
|---|---|---|
| `DIPOND` | `P` | Input dataset high-level qualifier (Production) |
| `DOPOND` | `P` | Output dataset high-level qualifier (Production) |
| `LPOND` | `P` | Library / control card dataset qualifier (Production) |
| `ACNTR` | `WVT` | Account/Center code for West Virginia |

---

## 3. Program Architecture — Step-by-Step Flow

```
DELT0000  (IDCAMS)          — Clean up / delete prior work files
    │
    ▼
ALLCT000  (IEFBR14)         — Allocate new DB2 update control file
    │
    ▼
EXEC0010  (SORT)            — Prepare current (+0) PCF/CASE generation; mark '@' sentinel
    │
    ▼
EXEC0015  (SORT)            — Merge current (+0) & previous (-1) PCF/CASE; keep NEW records only
    │
    ▼
EXEC0020  (SORT)            — Sort new PCF/CASE by HMS-CASE-KEY for DB2 performance
    │
    ▼
EXEC0030  (SORT, conditional)— Modify DB2 update control file (only on restart)
    │
    ▼
EXEC0040  (DB2BATCH/CASNCTDW)— Update DB2 claim tables: ARTCCLM, ARTCLKP, ARTCTPK
    │
    ▼
STEP0050  (IEBGENER)        — Backup DB2 update control file to GDG (+1)
```

---

## 4. Detailed Step Analysis

### 4.1 DELT0000 — File Cleanup (IDCAMS)

| Item | Detail |
|---|---|
| **Program** | `IDCAMS` |
| **Control Card** | `P.HMSY.CARD.CNTL(WWVCDF00)` |
| **Purpose** | Delete/scratch temporary and intermediate datasets from prior runs |

### 4.2 ALLCT000 — Allocate Control File (IEFBR14)

| Item | Detail |
|---|---|
| **Program** | `IEFBR14` (no-op; allocation only) |
| **Output Dataset** | `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTL` |
| **DCB** | `RECFM=FB, LRECL=38, BLKSIZE=27968` |
| **Disposition** | `(NEW,CATLG,DELETE)` |
| **Purpose** | Pre-allocate an empty DB2 update control file |

### 4.3 EXEC0010 — Prepare Current PCF/CASE File (SORT)

| Item | Detail |
|---|---|
| **Program** | `SORT` with `PARM='ABEND'` |
| **Input** | `P.HMS.TPL.WVT.IR.PCFCASE.CURR(+0)` — current GDG generation |
| **Output** | `P.HMS.TPL.WVT.IW.PCFCASE.CURR.PREP` |
| **LRECL** | 314 bytes |
| **Control Card** | `WWVCDFA6` |
| **Transformation** | Marks the last byte of each 314-byte record with `'@'` sentinel character to distinguish current-generation records during the merge step |

### 4.4 EXEC0015 — Merge & Extract New Records (SORT)

| Item | Detail |
|---|---|
| **Program** | `SORT` with `PARM='ABEND,EQUALS'` |
| **Input 1 (SORTIN01)** | `T.HMS.TPL.WVT.IR.PCFCASE.CURR.G2277V0T` — previous (-1) generation (hardcoded GDG absolute name) |
| **Input 2 (SORTIN02)** | `P.HMS.TPL.WVT.IW.PCFCASE.CURR.PREP` — prepared current generation |
| **Output** | `P.HMS.TPL.WVT.IW.PCFCASE.NEW` |
| **LRECL** | 314 bytes |
| **Control Card** | `WWVCDF15` |
| **Logic** | Performs a match-merge on key fields. Records present in the current generation but absent from the previous generation are written to output (delta / new records only). The `EQUALS` parameter preserves input order for duplicate keys. |

### 4.5 EXEC0020 — Sort New Records by HMS-CASE-KEY (SORT)

| Item | Detail |
|---|---|
| **Program** | `SORT` with `PARM='ABEND'` |
| **Input** | `P.HMS.TPL.WVT.IW.PCFCASE.NEW` |
| **Output** | `P.HMS.TPL.WVT.IR.PCFCASE.NEW.SRT` |
| **LRECL** | 314 bytes |
| **Control Card** | `WWVCDF13` |
| **Purpose** | Re-sort delta records by `HMS-CASE-KEY` to optimize sequential DB2 table access and reduce random I/O during the update step |
| **Sort Work Areas** | 15 × 2000 cylinders (`SORTWK01`–`SORTWK15`) |

### 4.6 EXEC0030 — Modify DB2 Control File (Conditional SORT)

| Item | Detail |
|---|---|
| **Program** | `SORT` with `PARM='ABEND'` |
| **Condition** | `COND=(0,LE,ALLCT000)` — **never executes** when the job runs from the beginning (ALLCT000 RC is always 0). Executes only on a restart scenario. |
| **Input/Output** | `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTL` (in-place update via SHR) |
| **Control Card** | `WWVCDF14` |
| **Purpose** | On restart, adjusts the DB2 control file so `EXEC0040` resumes from the last commit point rather than reprocessing all records |

### 4.7 EXEC0040 — DB2 Claim Table Update (DB2BATCH / CASNCTDW)

| Item | Detail |
|---|---|
| **Program** | `DB2BATCH` procedure invoking member `CASNCTDW` |
| **DB2 Subsystem** | `DB2P` (Production) |
| **Database** | `CTSPROD` |
| **Target Tables** | `ARTCCLM` (claims), `ARTCLKP` (claim lookups), `ARTCTPK` (claim type keys) |
| **Input (NCTCLMI)** | `P.HMS.TPL.WVT.IR.PCFCASE.NEW.SRT` |
| **Control File (DB2CNTLO)** | `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTL` — `DISP=(MOD,KEEP,KEEP)` to append commit-point tracking |
| **Restart Notes** | On abend with user completion code `3645`, restart from this step (`RESTART=EXEC0040.DB2BATCH`). Maximum 2 restarts before escalation. |
| **Recent Enhancement (07/2026)** | CUS0181509 — Populate `RX_WRITTEN_DT` field in `ARTCCLM` for WV contexts |

### 4.8 STEP0050 — Backup Control File (IEBGENER)

| Item | Detail |
|---|---|
| **Program** | `IEBGENER` (sequential copy) |
| **Input** | `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTL` |
| **Output** | `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTLB(+1)` — new GDG generation |
| **Purpose** | Preserve the DB2 control file for audit and restart recovery |

---

## 5. Transformation Logic Summary

| # | Transformation | Step | Description |
|---|---|---|---|
| 1 | Sentinel marking | EXEC0010 | Appends `'@'` to byte 314 of current-generation PCF/CASE records |
| 2 | Delta extraction | EXEC0015 | Match-merges current and previous generations; outputs only new/changed records |
| 3 | Key-based sort | EXEC0020 | Reorders delta records by `HMS-CASE-KEY` for optimal DB2 access |
| 4 | Control file adjustment | EXEC0030 | Restart-only: updates commit-point bookmark in the control file |
| 5 | DB2 INSERT/UPDATE | EXEC0040 | Applies encounter claim data from PCF/CASE to DB2 tables `ARTCCLM`, `ARTCLKP`, `ARTCTPK`; populates `RX_WRITTEN_DT` for WV |

---

## 6. Bypass / Conditional Execution

| Condition | Scope | Effect |
|---|---|---|
| `COND=(8,LE)` on JOB card | All steps | Any step returning RC > 8 causes subsequent steps to be bypassed |
| `COND=(0,LE,ALLCT000)` on EXEC0030 | EXEC0030 only | Step is bypassed when ALLCT000 completes with RC = 0 (normal run). Runs only during a restart when ALLCT000 is skipped |
| `PARM='ABEND'` on SORT steps | EXEC0010/0015/0020/0030 | SORT will abend (not bypass) if it encounters errors — ensures data integrity |

---

## 7. Dataset Inventory

| Dataset Name Pattern | Type | LRECL | Usage |
|---|---|---|---|
| `P.HMS.TPL.WVT.IR.PCFCASE.CURR(+0)` | GDG | 314 | Current PCF/CASE input |
| `T.HMS.TPL.WVT.IR.PCFCASE.CURR.G2277V0T` | GDG (absolute) | 314 | Previous PCF/CASE generation |
| `P.HMS.TPL.WVT.IW.PCFCASE.CURR.PREP` | Sequential | 314 | Prepared (sentinel-marked) current |
| `P.HMS.TPL.WVT.IW.PCFCASE.NEW` | Sequential | 314 | Delta / new records |
| `P.HMS.TPL.WVT.IR.PCFCASE.NEW.SRT` | Sequential | 314 | Sorted delta for DB2 load |
| `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTL` | Sequential | 38 | DB2 update control / commit tracker |
| `P.HMS.TPL.WVT.IR.WWVCDF40.DB2CNTLB(+1)` | GDG | 38 | Backup of control file |
| `P.HMSY.CARD.CNTL(WWVCDFxx)` | PDS members | — | SORT/IDCAMS control cards |

---

## 8. DB2 Objects Referenced

| Object | Type | Purpose |
|---|---|---|
| `ARTCCLM` | Table | Encounter claim records (target for insert/update) |
| `ARTCLKP` | Table | Claim lookup cross-reference |
| `ARTCTPK` | Table | Claim type/package keys |
| `ARTCASE` | Table | Case records (referenced in WV query — context filtering) |
| `ARTINDV` | Table | Individual/member records (joined with ARTCASE) |
| `CTSPROD` | Database | Production CTS database on ECPROD |
| `DB2P` | Subsystem | Production DB2 subsystem |

---

## 9. Modification History

| Date | Author | Change Description |
|---|---|---|
| 05/16/2016 | BJW | Initial implementation |
| 03/25/2020 | BJW | Added agency code support |
| 07/21/2026 | OFS5841 | CUS0181509 — Populate `ARTCCLM.RX_WRITTEN_DT` for WV contexts |

---

## 10. SQL Context — WV Case Query

The companion query (`QUERY FOR WV.sql`) selects from `ARTCASE` joined with `ARTINDV` for West Virginia encounter processing:

- **Context Codes**: `CTSCASWV`, `CTSESTWV`, `CTSCASCH-WV`
- **Client Code**: `645`
- **Filters**: `CASE_STATUS_CD = 'OPEN'`, `CASE_OPEN_DT = CURRENT DATE`, `DOS_FROM_DT >= CURRENT DATE`
- **Join**: `ARTCASE.INDV_ID = ARTINDV.INDV_ID` and matching `CLIENT_CD`

---

## 11. Risk & Operational Notes

1. **MVS2 Affinity**: Job must run on MVS2 to access ECPROD DB2 tables.
2. **GDG Dependency**: First run requires `PCFCASE.CURR(-1)` to exist (created by job `PWTWVCAM`).
3. **Restart Safety**: EXEC0040 supports commit-point restart for DB2 abend code 3645. Maximum 2 restarts before developer escalation.
4. **EXEC0030 is restart-only**: Under normal execution it is always bypassed.
5. **Data Volume**: Sort work areas total 30,000 cylinders indicating very large input volumes.
