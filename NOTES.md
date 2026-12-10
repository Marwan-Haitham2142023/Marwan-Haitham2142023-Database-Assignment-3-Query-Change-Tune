# NOTES.md - Database Assignment 3 (LmsTrainingLab)

Written answers and measurements for Tasks 1-13. Every result below was produced by running the
`.sql` files in `SQL/` in order (1, 2, 3, ... 13) against a fresh restore of the supplied backup.

## Environment and test method

| Item | Value |
|---|---|
| SQL Server | SQL Server 2025, build 17.0.1165.4 (Developer/Express edition on `DESKTOP-83FH8IM\SQL2025`) |
| Test database | `LmsTrainingLab_Clean`, restored from `LmsTrainingLab_for_team_20261125_1712.bak` |
| Compatibility level | 150 |
| Database collation | `SQL_Latin1_General_CP1_CI_AS` (case-insensitive) |
| Restore size | about 10.1 GB data + 2.0 GB log |

The original `LmsTrainingLab` database was left untouched. The backup was restored into a separate
`LmsTrainingLab_Clean` database, and the whole sequence 1 to 13 was run there after a clean restore.
Task 8 rebuilds its own demo table, so it is repeatable. Task 11.5 drops that demo table at the end,
which is why the screenshots for Tasks 8 and 9 were taken before Task 11 ran.

Rule check: no answer uses `JOIN`. Task 6 is the exception by design: the query itself is supplied
by the assignment and contains `INNER JOIN`; I did not rewrite it because the task is to read its
plan. Task 5 uses one table per query, with no subqueries. Task 4 and Task 8 use subqueries and a
recursive number generator but no `JOIN` keyword. To prove the row-generator in Task 8 performs no
join, it uses a recursive CTE.

All plan screenshots are in `Screenshots/`:

- `Task 6 - Actual Plan.png`
- `Task 7 - Before Scan.png`
- `Task 7 - After Seek.png`
- `Task 8 - Spill Warning.png`
- `Task 8 - No Spill After Statistics.png`
- `Task 9 - Hash Match.png`
- `Task 9 - Stream Aggregate.png`
- `Task 9 - Distinct On Unique Key.png`

The numbers in this file come from a run where the Invoices table had 700,001 rows, `finance.Payments`
had 406,052 rows, `identity.Users` had 420,003 rows and `operations.AuditLogs` had 12,058,000 rows.
Times vary by a few milliseconds between runs; the logical reads and row counts are stable.

---

## Task 1 - The Finance Meeting

### Approach

The manager wants a list for this meeting only, so nothing may change `finance.Invoices`. The answer
builds a session temp table, `#LateInvoices`, with `SELECT ... INTO`. It disappears when the session
ends and holds no data of its own in the database.

The student number lives in `[identity].StudentProfiles`, and a `JOIN` is forbidden, so it is fetched
with a correlated scalar subquery:

```sql
(SELECT sp.StudentNumber
 FROM [identity].StudentProfiles AS sp
 WHERE sp.Id = i.StudentId) AS StudentNumber
```

An invoice is late when both conditions are true:

```sql
WHERE i.DueAtUtc < SYSUTCDATETIME()      -- past its due date
  AND i.PaidAmount < i.TotalAmount;      -- still not fully paid
```

`Remaining = TotalAmount - PaidAmount`. `DaysLate = DATEDIFF(DAY, DueAtUtc, SYSUTCDATETIME())`.

### Priority rule (1.2)

The first matching `WHEN` wins, so the order of the branches is the rule:

1. **Urgent:** more than 60 days late **or** the student still owes more than 10,000.
2. **Medium:** more than 30 days late.
3. **Low:** everything else.

Assumption: one month is treated as 30 days, so "more than two months" is `> 60` days and "more than
one month" is `> 30` days. `DueAtUtc` is never NULL for the rows returned because `NULL < ...` is
unknown and is filtered out.

### Ordering (1.3)

`ORDER BY` cannot sort the words Urgent, Medium, Low alphabetically: that would give Low first. A
second `CASE` maps the priority to 1, 2, 3, then `Remaining DESC` puts the largest debt at the top of
each group. `InvoiceNumber` is the final tie-breaker so the output is stable.

### Result

| Priority | Invoices | Total remaining |
|---|---:|---:|
| Urgent | 376,888 | 966,445,705.00 |
| Medium | 8,678 | 21,522,860.00 |
| Low | 18,265 | 35,652,015.00 |
| **Total** | **403,831** | **1,023,620,580.00** |

The urgent group is large because the "owes more than 10,000" branch is independent of how late the
invoice is; many recent invoices already cross that amount.

---

## Task 2 - A New Department

Every insert is guarded with `IF NOT EXISTS`, so re-running the script does not create duplicates.
The ids below are the ones the clean database assigned.

| # | Object | Key values | Id |
|---|---|---|---|
| 2.1 | `academic.Departments` | `Code = 'DSAI'`, name "Data Science & Artificial Intelligence", `IsActive = 1` | 1056 |
| 2.2 | `academic.Courses` | `DSAI-101`, "Introduction to Data Analysis", 3 credits, `PassingScore = 60`, price 1250 | 207 |
| 2.3 | `delivery.AcademicTerms` | `SUM-2027`, 2027-06-15 to 2027-08-31, registration 2027-05-01 to 2027-06-10, `Status = 1` (planned) | 13 |
| 2.4 | `communication.Announcements` | title "Summer 2027 Registration", `Status = 2` (published), expires 2027-06-10 | 9941 |
| 2.5 | `[identity].Roles` | `Code = 'TA'`, "Teaching Assistant", `IsSystem = 0`, `IsDeleted = 0` | 6 |

Notes:

- The course's `DepartmentId` is read back from `academic.Departments` by code, so no id is typed by
  hand and the script still works on another copy of the database.
- "Announcement to all students" is a whole-institute announcement. `communication.Announcements` has
  no audience column; a NULL `SectionId` is the whole-institute row. Because `Status = 2` means
  published, `PublishedAtUtc` must be set or the check constraint `CK_Announcements_PublishedAt`
  rejects the row, so `SYSUTCDATETIME()` is used.
- The announcement author is the first active academic administrator (`RoleId` for
  `ACADEMIC_ADMIN`), with a fallback to the lowest user id.
- No initials were needed: DSAI and DSAI-101 did not exist in the clean backup.

---

## Task 3 - Invoice Numbers

### 3.1 The numbering object

`finance.InvoiceNumberSeq` is a database `SEQUENCE`:

```sql
CREATE SEQUENCE finance.InvoiceNumberSeq
    AS INT
    START WITH 1
    INCREMENT BY 1
    MINVALUE 1
    NO MAXVALUE
    NO CYCLE
    CACHE 50;
```

A sequence belongs to the database, not to a table. Any application can call
`NEXT VALUE FOR finance.InvoiceNumberSeq`, and the counter keeps increasing independently of any
single table, even across sessions. An `IDENTITY` column would belong to one table and would also
leave gaps; a GUID would be unreadable and random. `CACHE 50` keeps 50 numbers in memory per session
for speed; a crash can skip the cached numbers, which is acceptable because the promise is *unique and
increasing*, not *gap-free*.

### 3.2 The invoice

`LAB-INV-` + year + `-` + the sequence value padded to six digits, for example
`LAB-INV-2026-000001`. The invoice is for an existing student (id 1), in the term that contains today
(term 5), for 4,500 EGP, due in 30 days, `PaidAmount = 0`, `Status = 1` (issued/unpaid).

### 3.3 Number taken in a cancelled transaction

The script takes a number inside `BEGIN TRANSACTION`, rolls the transaction back, then takes the next
number. The observed result was:

| Taken then rolled back | Next number given | Gap |
|---:|---:|---:|
| 2 | 3 | 1 |

`ROLLBACK` does not return a sequence value. This is deliberate: rolling the counter back would let
two sessions receive the same number, and would make callers wait for each other. The next caller gets
the following value, so a cancelled transaction leaves a gap.

---

## Task 4 - Next Summer's Timetable

### Choosing the source term

"Most recent term" means the latest term that has already started and that actually has sections:

```sql
SELECT TOP (1) t.Id
FROM delivery.AcademicTerms AS t
WHERE t.Id <> @NewTermId
  AND t.StartDate <= CAST(SYSUTCDATETIME() AS DATE)
  AND EXISTS (SELECT 1 FROM delivery.Sections AS s WHERE s.TermId = t.Id)
ORDER BY t.StartDate DESC;
```

In December 2026 this is Fall 2026 (term 5). The guard `IF NOT EXISTS (... TermId = @NewTermId)` makes
a second run safe.

### Copying the sections

One `INSERT ... SELECT` copies all 1,274 sections of the source term. `Id` and `RowVersion` are
generated by the database and are not copied. The new rows get `Status = 1` (planned) and a fresh
`CreatedAtUtc`.

### Copying the meeting times

A section without its class times is not a usable timetable, so the script also copies
`delivery.SectionMeetingSlots`. The new sections have new ids, so a small temp map,
`#SectionMap (OldSectionId, NewSectionId)`, is built with a subquery that matches the new row by
`CourseId + SectionCode` inside the new term. The slot copy then uses that map:

```sql
INSERT INTO delivery.SectionMeetingSlots (SectionId, DayCode, StartTime, EndTime)
SELECT (SELECT m.NewSectionId FROM #SectionMap AS m
        WHERE m.OldSectionId = ms.SectionId),
       ms.DayCode, ms.StartTime, ms.EndTime
FROM delivery.SectionMeetingSlots AS ms
WHERE ms.SectionId IN (SELECT OldSectionId FROM #SectionMap);
```

There is no `JOIN`; the mapping and the slot lookup are scalar subqueries. A second guard prevents a
re-run from duplicating the slots.

### Result

| Object | Rows copied |
|---|---:|
| `delivery.Sections` into SUM-2027 | 1,274 |
| `delivery.SectionMeetingSlots` for those sections | 2,620 |

The final `SELECT` lists the new sections with course code and title, then a one-line proof shows
`1274` sections and `2620` meeting slots.

---

## Task 5 - Management Reports

No `JOIN` and no subquery. Every query reads exactly one table.

| # | What the query does | Result / note |
|---|---|---|
| 5.1 | Course code, title, credits with readable aliases; heaviest first, title alphabetical inside a credit value | 203 courses (197 active) |
| 5.2 | Five random students with `ORDER BY NEWID()` | 5 rows, different each run |
| 5.3 | Trimmed-email check with `DATALENGTH` instead of `=` | 0 rows: every email in this backup is already clean |
| 5.4 | Lowercase rule checked with a binary collation | 0 rows: all emails are lowercase |
| 5.5 | No `@`, nothing before `@`, or no dot after `@` | 0 rows: no clearly invalid address |
| 5.6 | Distinct domain after `@`, alphabetically | 10 providers |
| 5.7 | Last login newest first; never-logged-in users last | `CASE WHEN LastLoginAtUtc IS NULL THEN 1 ELSE 0 END` is the first sort key |
| 5.8 | Payments in October 2026, including late on 31 October | 14,548 rows; half-open range `>= 2026-10-01 AND < 2026-11-01` |
| 5.9 | Payments between 00:00 and 05:00 Cairo time | 389,241 rows; `AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time'` |
| 5.10 | Attendance sessions on a Friday | 10,749 rows; `DATEDIFF(DAY, '2000-01-07', SessionDate) % 7 = 0` |
| 5.11 | Egyptian mobiles: 010/011/012/015, local `01...`, `+20...`, `0020...` | 386,601 rows |
| 5.12 | Mask phone: first 3 and last 2 visible, middle replaced by `*` | Handles short numbers and NULL safely |
| 5.13 | Running number after the last dash as `INT` | `TRY_CAST`; non-numeric tails such as `NB1000725` become NULL |
| 5.14 | Lesson length as `1 h 25 min`, or `Not set` | `EstimatedMinutes / 60` and `% 60` |
| 5.15 | Announcements containing a percentage | 0 rows in this backup; `[%]` makes `%` a literal |
| 5.16 | Five largest invoices, ties with the fifth included | 119,421 rows, because that many invoices share the fifth amount |
| 5.17 | Top 10 percent of payments by amount, ties included | 83,596 rows; `WITH TIES` expands past the 10 percent line |
| 5.18 | All sections except Hall A, including NULL locations | 11,218 rows; `Location IS NULL OR Location <> N'Hall A'` |
| 5.19 | Every invoice that still owes money: paid state, overdue, percent paid | 419,153 rows; no zero-total invoice is in the result, and `NULLIF(TotalAmount, 0)` is still there as a guard |
| 5.20 | Admin paging, 20 per page, page 3, newest first | 20 rows; `OFFSET 40 ROWS FETCH NEXT 20 ROWS ONLY` |
| 5.21 | Audit keyset paging after a known id | 50 rows; `WHERE Id > @LastSeenId ORDER BY Id` |
| 5.22 | Fix the dashboard's "latest 10 payments" query | The original has `TOP (10)` with no `ORDER BY`, so the rows are arbitrary; the fix orders by `PaidAtUtc DESC, Id DESC` |
| 5.23 | Ten longest published lesson titles that the app will cut | 0 rows: the longest published title in this backup is 30 characters, so nothing is cut |
| 5.24 | Overdue unpaid invoices grouped by due month, currency and payment state | 96 groups; the 12 newest months are shown |

### Why the interesting answers work

- **5.3:** SQL Server's `=` and `<>` ignore trailing spaces for `varchar`/`nvarchar` comparison, so
  `Email <> LTRIM(RTRIM(Email))` calls `'a@x.com '` equal to `'a@x.com'`. `DATALENGTH` compares the
  stored bytes, so the trailing space is visible. The query also catches leading spaces. This copy has
  no such rows; the query is still the correct test.
- **5.4:** The database collation is case-insensitive, so `Email <> LOWER(Email)` is always false.
  Comparing both sides under `Latin1_General_BIN2` makes case significant.
- **5.6:** `LIKE` can only test a pattern; it cannot return the part after `@`. `SUBSTRING` with
  `CHARINDEX('@', Email) + 1` cuts the domain, and `LOWER`/`LTRIM`/`RTRIM` normalise it.
- **5.7:** NULL sorts before every value in SQL Server, so the explicit `CASE` key is what forces
  never-logged-in users to the end instead of the top.
- **5.9:** The stored `PaidAtUtc` is UTC. The first `AT TIME ZONE 'UTC'` labels it, the second converts
  it to Cairo time, including the historical daylight-saving rules.
- **5.10:** `DATEFIRST` and language change what `DATENAME(WEEKDAY, ...)` returns. Counting days from a
  known Friday (2000-01-07) and taking modulo 7 is independent of both.
- **5.13:** `RIGHT(InvoiceNumber, CHARINDEX('-', REVERSE(InvoiceNumber)) - 1)` cuts after the *last*
  dash when a dash exists. `TRY_CAST` protects non-numeric tails; they become NULL instead of raising
  an error. The `CASE` checks for a dash before doing the `RIGHT`, because `CHARINDEX` returns 0 when
  there is no dash.
- **5.16 / 5.17:** Both use `WITH TIES`, and both return far more rows than the headline number because
  this data has many equal amounts. That is the literal request ("if other invoices have the same
  amount as the fifth one, they must appear too"). If the CFO wanted exactly five rows, the answer
  would drop `WITH TIES`; the script keeps it because the task asks for ties.
- **5.19:** `PaidAmount < TotalAmount` selects the invoices that still owe; a zero-total invoice has
  `0 < 0` false, so it is not in the report. `NULLIF(TotalAmount, 0)` makes the percentage safe even
  if such a row ever appears.
- **5.21:** `OFFSET` has to read and discard every earlier row, so page 10,000 gets slower and slower.
  Keyset paging seeks straight to `Id > @LastSeenId`, so every page costs the same.
- **5.23:** This is a data fact, not a query bug. I checked the maximum published title length: 30
  characters. With the required `> 40` filter the result is correctly empty. The grouping is still
  needed for a database where duplicate long titles exist: grouping by the trimmed uppercase title
  makes each title appear once, and `MAX(EstimatedMinutes)` is a documented choice for the kind when
  the same title exists more than once.
- **5.24:** `CONVERT(CHAR(7), DueAtUtc, 23)` gives `YYYY-MM`. Grouping by that expression, currency and
  payment state gives one row per combination; `TOP (12)` with `ORDER BY DueMonth DESC` keeps the
  newest months.

---

## Task 6 - Reading the Plan

### What I expected before running it

Before running the query I wrote down this expected shape:

1. Clustered Index Scan on `finance.Invoices`, because there is no index on `DueAtUtc` and the
   `PaidAmount < TotalAmount` predicate compares two columns.
2. Compute Scalar for `Remaining` and `Urgency`.
3. Sort by `Remaining DESC`, then Top (15) to keep the first 15.
4. Nested Loops into `StudentProfiles` by primary key, about 15 seeks.
5. Gather Streams and a final Top.

I expected the Sort to estimate 15 rows and to need very little memory, and I did **not** expect a
warning.

### Actual plan

![Task 6 actual plan](Screenshots/Task%206%20-%20Actual%20Plan.png)

Read right to left:

| Operator | Estimated rows | Actual rows | Cost | Key properties |
|---|---:|---:|---:|---|
| Clustered Index Scan (`Invoices.PK_Invoices`) | 205,796 | 403,831 | 81% | Predicate `PaidAmount < TotalAmount AND DueAtUtc < SYSUTCDATETIME()`; 11,007 logical reads; 11 threads; unordered |
| Compute Scalar | 205,796 | 403,831 | ~0% | Defines `Remaining` and `Urgency`; `AvgRowSize` 71 |
| Sort (Top N Sort) | 15 | 133 | 18% | `ORDER BY Remaining DESC`; memory grant 37,360 KB total (3,640 KB per thread); **warning**; spills |
| Nested Loops (Inner Join) | 15 | 133 | ~0% | 10 executions, one per producer thread; outer rows joined by `StudentId` |
| Clustered Index Seek (`StudentProfiles.PK_StudentProfiles`) | 1 per execution | 133 total | 1% | 133 executions; 399 logical reads; seek predicate `Id = StudentId` |
| Parallelism (Gather Streams) | 15 | 15 | ~0% | Merges the 10 thread streams into one |
| Top | 15 | 15 | ~0% | `TOP (15)` |
| Compute Scalar | 15 | 15 | ~0% | Final projection |
| SELECT | 15 | 15 | 0% | Statement cost 9.613; degree of parallelism 11 threads |

Warning text, copied from the actual plan XML:

```text
<Warnings>
  <SpillToTempDb SpillLevel="1" SpilledThreadCount="10"></SpillToTempDb>
  <SortSpillDetails GrantedMemoryKb="36400" UsedMemoryKb="36400"
                    WritesToTempDb="2665" ReadsFromTempDb="2665"></SortSpillDetails>
</Warnings>
```

`SET STATISTICS IO` and `TIME` for the run shown:

| Table | Scan count | Logical reads | Physical reads | Read-ahead reads |
|---|---:|---:|---:|---:|
| `finance.Invoices` | 11 | 11,007 | 0 | 0 (warm cache; first cold run had about 10,400) |
| `identity.StudentProfiles` | 0 | 399 | 41 | 0 |
| `Worktable` (the Sort spill) | 0 | 0 | 0 | 2,665 pages written and read |

CPU time was 690 ms and elapsed time 156 ms. CPU is larger than elapsed because 10 threads worked in
parallel. The statement estimate is 15 rows because of `TOP (15)`; the interesting estimates are on
the Scan and the Sort.

### Explaining every number and property

- **EstimateRows** is the optimizer's guess at compile time. It is 205,796 on the Scan, not 403,831,
  because SQL Server has no multi-column statistic for `PaidAmount < TotalAmount`. It applies a
  selectivity guess to the table cardinality. The Sort estimate is 15 because of `TOP (15)`.
- **ActualRows** is the runtime row count summed over all threads. The Scan returned 403,831 rows:
  about 58% of the 700,001 invoices are overdue and still owe money.
- **EstimateIO / EstimateCPU** are the cost-model inputs for the operator (pages and CPU seconds).
  **EstimatedTotalSubtreeCost** is the cumulative cost; 9.613 for the whole statement, 7.795 for the
  Scan subtree, 9.532 for the Sort subtree. Costs are unitless; percentages compare operators within
  this plan.
- **AvgRowSize** is the estimated bytes per row (62 for the Scan, 53 for the Sort, 26 for the Seek).
  It drives the memory grant.
- **Parallel / DegreeOfParallelism:** the Scan ran on 11 thread counters (10 producers plus the
  coordinator) because the table is large. The `Gather Streams` operator is where the parallel rows
  become one serial stream again.
- **EstimateRebinds / EstimateRewinds** estimate how many times the inner side is re-executed. The
  Seek shows 1 estimated row per execution and 133 actual executions.
- **ActualExecutions** is how many times the operator actually ran. The Nested Loops ran 10 times (one
  per producer thread); the Seek ran 133 times.
- **ActualElapsedms / ActualCPUms** are per-operator runtime. The Scan spent about 0.10 s and 197 ms
  CPU; the Sort spent about 0.15 s and 674 ms CPU across its threads.
- **ActualLogicalReads / ActualScans / ActualEndOfScans** are the runtime I/O counters. The Scan read
  11,007 pages; the Seek read 399 pages for 133 lookups.
- **MemoryGrantInfo:** `GrantedMemoryKb = 36,400`, `MaxUsedMemory = 36,400` (the plan XML reports
  `GrantedMemoryKb` rounded; the total grant is 37,360 KB including the coordinator). `GrantWaitTime`
  was 0-3 ms across runs. Each of the 10 sort threads received 3,640 KB.
- **Predicate / Seek Predicate / Output List / Ordered** describe what each operator filters, seeks,
  returns and whether it preserves order. The Scan is not ordered; the Sort produces `Remaining DESC`;
  the Seek uses the primary-key seek predicate `Id = StudentId`.
- **The warning:** `SpillToTempDb` with `SpillLevel=1` means the Sort wrote one level of sorted runs to
  tempdb and merged them. `SpilledThreadCount=10` says every producer thread spilled.
  `WritesToTempDb=2665` / `ReadsFromTempDb=2665` are 8 KB pages, about 21 MB each way.

### Where my guess was wrong

1. I expected the Sort to keep 15 rows and therefore to need almost no memory. It is a **Top N Sort
   per thread**: each of the 10 threads keeps its own top 15, so 133 rows reach the Nested Loops, not
   15. The Sort still had to process all 403,831 input rows, and it spilled.
2. I expected about 15 seek executions. The Seek ran **133** times, once per row that survived the
   per-thread sort.
3. I expected no tempdb work. The actual plan has a Sort warning and 2,665 pages written/read. The
   estimate for the Scan was low (205,796 vs 403,831), and the parallel sort split a 37 MB grant into
   3.6 MB per thread; with 10 threads each handling about 40,000 rows, that was not enough.

The Sort happens **before** the join. SQL Server reduces the invoices to the per-thread top rows first,
then does 133 primary-key seeks instead of 403,831. That is a good decision: the join does not change
`Remaining` order because each invoice has exactly one student.

### Missing index

The plan suggests an index on `finance.Invoices (DueAtUtc) INCLUDE (InvoiceNumber, StudentId,
TotalAmount, PaidAmount)` with estimated impact about 65%. I did not create it: Task 7 supplies a
fixed set of production indexes, and if most invoices are overdue a seek on `DueAtUtc` would still
read most of the table. The suggestion is recorded here, but changing the index set would change the
baseline Task 7 asks me to compare against.

---

## Task 7 - Make It Faster

The production index script was run once before measuring:

```sql
CREATE INDEX IX_Users_Email        ON identity.Users (Email)        INCLUDE (FirstName, LastName);
CREATE INDEX IX_Users_LastName     ON identity.Users (LastName)     INCLUDE (FirstName, Email);
CREATE INDEX IX_Users_CreatedAtUtc ON identity.Users (CreatedAtUtc) INCLUDE (Email);
CREATE INDEX IX_Payments_PaidAtUtc ON finance.Payments (PaidAtUtc)  INCLUDE (InvoiceId, Amount);
CREATE INDEX IX_Invoices_Number    ON finance.Invoices (InvoiceNumber);
```

The common cause in 7.1-7.6 and 7.8 is a **non-sargable predicate**: a function, arithmetic or a
formatting conversion is applied to the column, so SQL Server cannot use the index order and scans.
The fix is always to keep the column alone on one side of the comparison.

| # | Slow predicate | Rewrite | Rows | Logical reads before | after |
|---|---|---|---:|---:|---:|
| 7.1 | `YEAR(CreatedAtUtc) = 2026 AND MONTH(CreatedAtUtc) = 3` | `CreatedAtUtc >= '2026-03-01' AND CreatedAtUtc < '2026-04-01'` | 6,928 | 4,623 | 77 |
| 7.2 | `DATEDIFF(DAY, PaidAtUtc, SYSUTCDATETIME()) <= 30` | `PaidAtUtc >= DATEADD(DAY, -30, CAST(SYSUTCDATETIME() AS DATE))` | 12,204 | 1,871 | 60 |
| 7.3 | `LEFT(LastName, 3) = N'Abd'` | `LastName LIKE N'Abd%'` | 14,780 | 5,684 | 204 |
| 7.4 | `Id + 1 = 50001` | `Id = 50000` | 1 | 130,937 | 4 |
| 7.5 | `InvoiceNumber = N'LAB-INV-2026-000001'` | `InvoiceNumber = 'LAB-INV-2026-000001'` | 1 | 3,428 | 6 |
| 7.6 | `UPPER(Email) = UPPER(@Email)` | `Email = @Email` | 1 | 4,626 | 3 |
| 7.7 | `(@LastName IS NULL OR LastName = @LastName)` | same predicate plus `OPTION (RECOMPILE)` | 14,782 | 5,684 | 189 |
| 7.8 | `CONVERT(CHAR(7), PaidAtUtc, 126) = '2026-10'` | `PaidAtUtc >= '2026-10-01' AND PaidAtUtc < '2026-11-01'` | 14,548 | 1,871 | 71 |

The plan change is easiest to see in 7.4. The original predicate gives a nonclustered Index Scan
(99% of the cost) plus a Key Lookup for every row. The rewrite is one Clustered Index Seek.

![Task 7 before](Screenshots/Task%207%20-%20Before%20Scan.png)

![Task 7 after](Screenshots/Task%207%20-%20After%20Seek.png)

### Why each rewrite is correct

- **7.1:** The range is the same set of rows as the `YEAR`/`MONTH` test. The half-open upper bound
  `< '2026-04-01'` includes every time on 31 March and excludes 1 April.
- **7.2:** `DATEDIFF(DAY, ...)` counts *day boundaries*, not 24-hour periods. "Within 30 days" therefore
  starts at midnight 30 days ago. `DATEADD(DAY, -30, CAST(SYSUTCDATETIME() AS DATE))` is exactly that
  moment. Both versions returned 12,204 rows.
- **7.3:** `LIKE N'Abd%'` is a range seek on `IX_Users_LastName`; `LEFT()` forced a scan of all 420,003
  users to test 14,780 matches.
- **7.4:** Moving the arithmetic to the constant turns a scan of the 12,058,000-row audit table into a
  single-key seek: 130,937 logical reads became 4.
- **7.5:** `InvoiceNumber` is `varchar(30)` and the `N'...'` literal is `nvarchar`, which has a higher
  data type precedence. SQL Server converts the **column** to `nvarchar` and shows a
  `CONVERT_IMPLICIT` warning on the SELECT. A non-Unicode literal lets `IX_Invoices_Number` seek.
- **7.6:** The database collation is `SQL_Latin1_General_CP1_CI_AS` (case-insensitive), so `UPPER()` on
  both sides is unnecessary. Removing it lets `IX_Users_Email` seek. The variable is still
  `nvarchar(320)`, but SQL Server can convert the *value* to the column's `varchar` type instead of
  converting the column.
- **7.7:** The `OR` form must produce one cached plan that is valid whether the parameter is NULL or a
  value. That prevents a clean seek. `OPTION (RECOMPILE)` compiles for the actual value: for a
  non-NULL name the plan seeks on `IX_Users_LastName`; for NULL it scans and returns everything. The
  rewrite keeps the same semantics, including the NULL case.
- **7.8:** Formatting the column as `CHAR(7)` makes SQL Server evaluate `CONVERT` for every row and
  compare strings; the date index cannot be used for that expression. The range uses the raw
  `PaidAtUtc` column and seeks. Both versions return 14,548 rows, and the fast version reads 71 pages
  instead of 1,871.

A leading wildcard such as `LIKE '%son'` is the same class of problem: the index is ordered from the
left, so a pattern that starts with `%` cannot seek.

---

## Task 8 - When the Estimate Is Wrong

### Building the trap

`dbo.SpillDemo` is created with `Id INT IDENTITY` (primary key), `Category VARCHAR(20)` and
`Amount DECIMAL(18,2)`.

1. Insert 1,000 seed rows, all with `Amount = 1`.
2. Create a statistic on `Amount` with `FULLSCAN` while every value is 1.
3. Turn automatic statistics updates off for the table.
4. Insert 3,000,000 more rows, all with `Amount = 2`, using a recursive number generator (no join).
5. The histogram still describes a table whose only value is 1.

The check after the insert confirms `3,001,000` rows and `3,000,000` matching `Amount = 2`.

### The bad plan

```sql
SELECT Id, Category, Amount
INTO #SortedSpill
FROM dbo.SpillDemo
WHERE Amount = 2
ORDER BY Category
OFFSET 100 ROWS FETCH NEXT 3000000 ROWS ONLY
OPTION (MAXDOP 1);
```

![Task 8 spill warning](Screenshots/Task%208%20-%20Spill%20Warning.png)

The plan is a Clustered Index Scan, a Compute Scalar, a **Sort (Top N Sort)**, a Top and a Table
Insert. The Sort estimates **1,000 rows** and receives **3,000,000**: a 3,000x underestimate.
The statement estimate is 900 because `OFFSET 100` is subtracted from the 1,000.

Warning text from the actual plan:

```text
<Warnings>
  <SpillToTempDb SpillLevel="2" SpilledThreadCount="1"></SpillToTempDb>
  <SortSpillDetails GrantedMemoryKb="1024" UsedMemoryKb="1024"
                    WritesToTempDb="29454" ReadsFromTempDb="29454"></SortSpillDetails>
</Warnings>
```

| Item | Bad plan |
|---|---:|
| Sort estimated rows | 1,000 |
| Sort actual rows | 3,000,000 |
| Memory grant | 1,024 KB (the minimum) |
| Spill level | 2 |
| Tempdb pages written / read | 29,454 / 29,454 (about 230 MB each way) |
| CPU time / elapsed time | 6,299 ms / 6,336 ms |

### Why the estimate was wrong

The histogram was built from 1,000 rows whose only value is `Amount = 1`. It has a single step. When
the query asks for `Amount = 2`, the optimizer has never seen that value. For an equality predicate on
a value outside the histogram, SQL Server falls back to a small average-frequency estimate: roughly
one row per histogram step, i.e. about 1,000 rows. The real table has 3,000,000 rows with that value.
This is a **stale-statistics** problem, not a bad query and not a bad index.

### What the spill level means

A `Sort` needs a memory grant large enough to hold its input (or at least the Top N working set).
When it runs out, it writes sorted runs to tempdb:

- **Level 1** means the input was written as sorted runs and those runs were merged once.
- **Level 2** means the merge itself ran out of memory and spilled again, so there is an extra write
  and read pass. Level 2 is worse than level 1: more tempdb traffic and more CPU.

`SpilledThreadCount=1` is expected because `MAXDOP 1` forced a serial plan.

### Why a spill is slow

The sort must write about 230 MB to tempdb and read it back, in addition to reading the table (16,830
logical reads) and writing the result. Tempdb I/O is real I/O even on a fast SSD, and the work is
serial here. Under concurrency the damage is larger: every spilled sort competes for the same tempdb
and for memory grants, and a query waiting for a grant delays everyone behind it. The danger is not
only the elapsed time of one run; it is the memory and tempdb pressure the plan creates.

`MAXDOP 1` is used only to make the demo repeatable. A parallel sort divides the grant per thread, and
skew between threads can spill even when the total estimate is reasonable.

### The fix

```sql
UPDATE STATISTICS dbo.SpillDemo WITH FULLSCAN;
EXEC sp_autostats 'dbo.SpillDemo', 'ON';
```

The same query now estimates **3,000,000 rows**, gets a **304,680 KB** grant and uses at most
**200,696 KB**. There is no `SpillToTempDb` warning.

![Task 8 fixed plan](Screenshots/Task%208%20-%20No%20Spill%20After%20Statistics.png)

| Item | Fixed plan |
|---|---:|
| Sort estimated rows | 3,000,000 |
| Sort actual rows | 3,000,000 |
| Memory grant | 304,680 KB |
| Max used memory | 200,696 KB |
| Spill level | none |
| CPU time / elapsed time | 5,611 ms / 5,611 ms |

The fixed run was faster here (5.6 s vs 6.3 s) because it did no tempdb writes. Wall-clock times move
with cache state and machine load, so the reliable evidence is the estimate, the grant and the absence
of the warning, not a single stopwatch reading.

Lesson: `sp_autostats OFF` stops *updates*, but SQL Server can still create missing column statistics.
The script creates the `Amount` statistic explicitly before the big insert, then freezes it, so the
demo does not depend on whether an automatic statistic happens to appear.

---

## Task 9 - One of Each

`dbo.SpillDemo` from Task 8 has 3,001,000 rows, 51 distinct categories and a primary key on `Id`.
`MAXDOP 1` keeps each plan on one thread so the aggregate operator is easy to see.

### 9.1 DISTINCT on a column with no index: Hash Match

```sql
SELECT DISTINCT Category
FROM dbo.SpillDemo
OPTION (MAXDOP 1);
```

![Task 9 hash match](Screenshots/Task%209%20-%20Hash%20Match.png)

The plan is a Clustered Index Scan feeding a **Hash Match (Aggregate)**. The scan reads 3,001,000 rows
and 16,830 pages. The Hash Match is 56% of the cost; the scan is 44%. It returns 51 rows.

How it works: the operator builds a hash table keyed by `Category`. For each input row it computes the
hash, looks in the bucket, and emits the row only the first time that key is seen; later duplicates are
discarded. It needs no sorted input, but it needs memory for the hash table. It is the natural choice
when the input is large and unsorted: one pass, no sort.

### 9.2 The cheaper operator: Stream Aggregate

SQL Server has a cheaper duplicate remover: **Stream Aggregate**. It only compares the current row with
the previous one, so it emits a row when the value changes. It needs no hash table and almost no
memory, but its input **must already be sorted** on the grouping column.

That is what the index supplies:

```sql
CREATE INDEX IX_SpillDemo_Category ON dbo.SpillDemo (Category);
```

![Task 9 stream aggregate](Screenshots/Task%209%20-%20Stream%20Aggregate.png)

The optimizer switches to an **Index Scan on `IX_SpillDemo_Category`** feeding a **Stream Aggregate**.
The scan is ordered by `Category`; the aggregate is 15% of the cost and the scan 85%. It returns the
same 51 rows, but reads 7,067 pages instead of 16,830 and runs in about 0.46 s instead of 0.72 s.

Why it did not use Stream Aggregate before: without an index on `Category`, the only way to get sorted
input would be an explicit Sort. Sort plus Stream Aggregate costs more than a single Hash Match for
this data, so the optimizer chose the hash. Adding the index removes the sort and makes the stream
plan cheaper. The data needs a **sorted access path on the grouping column** (an index, or a query
that already produces that order); the operator itself cannot sort.

### 9.3 DISTINCT on a column that is already unique

```sql
SELECT DISTINCT Id
FROM dbo.SpillDemo
OPTION (MAXDOP 1);
```

![Task 9 distinct on unique key](Screenshots/Task%209%20-%20Distinct%20On%20Unique%20Key.png)

The plan is only an **Index Scan**. There is no aggregate and no sort. `Id` is the primary key, so the
optimizer knows every row is already different; duplicate removal would be provably useless and is
eliminated. The scan uses the narrow nonclustered index on `Category`, because that index contains
`Id` as the clustered key and is smaller than the clustered table: 7,067 logical reads for 3,001,000
rows.

The lesson: `DISTINCT` is not an operator; it is a request. The optimizer removes it when uniqueness
is guaranteed by a key.

---

## Task 10 - The CTO's Question

**"When should we use numbers and when should we use GUIDs for ids?"**

### Numbers (`INT` / `BIGINT` identity or sequence)

Advantages:

- Small: 4 bytes for `INT`, 8 for `BIGINT`, versus 16 for `UNIQUEIDENTIFIER`. Smaller rows mean
  smaller clustered indexes, smaller nonclustered indexes, less I/O and smaller backups.
- Monotonic. A new key goes at the end of the clustered index, so inserts append to the last page.
  Random keys insert into the middle of the index, causing page splits, fragmentation and write
  amplification.
- Easy to read, sort, debug, put in a URL and show in a report.
- Efficient for joins and range scans because the key order matches creation order.

Disadvantages:

- The database must generate the value, so a disconnected client cannot create the final id without a
  round trip.
- The value exposes volume (`invoice 1, 2, 3...`) and is easy to guess, which can be an authorization
  problem if an id is used directly in a URL.

### GUIDs (`UNIQUEIDENTIFIER`)

Advantages:

- Can be generated anywhere: offline clients, multiple application servers, imports, mobile apps.
  No central sequence and no round trip.
- Globally unique, so databases or tenants can be merged without key clashes.
- Hard to guess, which helps when an identifier is public.

Disadvantages:

- 16 bytes; all indexes and foreign keys that carry it get wider.
- `NEWID()` is random. As a clustered key it inserts into random pages, causing page splits,
  fragmentation and a lot of extra I/O. `NEWSEQUENTIALID()` reduces that, but it is still 16 bytes and
  only works as a column default; it does not guarantee global order after a restart or across
  servers.
- Hard to read, type and debug.
- A GUID primary key is often copied into several indexes, so the size cost is paid many times.

### Recommendation for this LMS

Keep `INT`/`BIGINT` identity keys for internal tables: `Users`, `Courses`, `Sections`, `Invoices`,
`Payments` and the rest. They are high-volume, database-generated and benefit from narrow, monotonic
keys.

If the business needs a public identifier that cannot be guessed, do not replace the clustered primary
key with `NEWID()`. Add a separate `UNIQUEIDENTIFIER` column with `NEWSEQUENTIALID()` and a unique
index, or expose an unguessable slug/number, while the internal joins keep using the integer key. Use
a GUID primary key when the key genuinely must be created by many disconnected writers, or when
merging databases is a first-class requirement, and even then prefer sequential GUIDs.

---

## Task 11 - End of Semester Changes

### 11.1 Raise every DSAI pass mark to 65

```sql
UPDATE academic.Courses
SET PassingScore = 65
WHERE DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'DSAI')
  AND PassingScore <> 65;
```

At this point DSAI has one course, `DSAI-101` (id 207). Its pass mark changed from 60 to 65; the guard
`PassingScore <> 65` means a second run changes nothing. The `SELECT` afterwards shows the course at
65.00.

### 11.2 Give finished enrollments their letter grade

```sql
UPDATE delivery.Enrollments
SET FinalGrade =
        CASE
            WHEN FinalScore >= 90 THEN 'A'
            WHEN FinalScore >= 80 THEN 'B'
            WHEN FinalScore >= 70 THEN 'C'
            WHEN FinalScore >= 60 THEN 'D'
            ELSE 'F'
        END
WHERE FinalScore IS NOT NULL
  AND EnrollmentStatusId IN
      (SELECT Id FROM ref.EnrollmentStatuses WHERE IsFinal = 1);
```

"Finished" is defined by the reference table, not by a hard-coded list: `ref.EnrollmentStatuses`
marks `COMPLETED`, `DROPPED`, `WITHDRAWN` and `FAILED` with `IsFinal = 1`. The update touched
**453,577** rows. The result was:

| Grade | Enrollments |
|---|---:|
| A | 69,080 |
| B | 76,675 |
| C | 91,795 |
| D | 96,653 |
| F | 119,374 |

Important detail: the table contains about 1.07 million rows with a `FinalScore` whose status is still
`ENROLLED` (not final). Those rows must not receive a grade yet, and the `IsFinal` filter is what
excludes them. The first count query in the script uses the same filter, so the report and the update
agree.

### 11.3 Remove the Teaching Assistant role

`[identity].Roles` is referenced by `[identity].UserRoles`, so a hard `DELETE` would either fail or
destroy history. The role is **soft-deleted**:

```sql
UPDATE [identity].Roles
SET IsDeleted = 1
WHERE Code = 'TA';
```

The TA role (id 6) now has `IsDeleted = 1`. New code that filters on `IsDeleted = 0` no longer offers
it, while existing user-role rows and audit history still resolve.

### 11.4 Nightly payment staging table

`finance.PaymentStaging` holds one row per incoming payment: `InvoiceId`, `PaymentMethodId`, `Amount`,
`CurrencyCode`, `ExternalReference`, `PaidAtUtc`, `CreatedByUserId`, `CreatedAtUtc`, `Kind`, `Status`,
plus `StagingId` (identity) and `LoadedAtUtc` (default `SYSUTCDATETIME()`). It intentionally has no
foreign keys: a staging table must accept a file even when a referenced row is temporarily missing,
and the load process validates and rejects bad rows separately.

Three payments are loaded with `INSERT ... SELECT TOP (3)` from existing invoices. The count after the
load is 3. The table is then emptied with:

```sql
TRUNCATE TABLE finance.PaymentStaging;
```

`TRUNCATE` is the fastest way to empty a table: it deallocates the pages and logs the page
deallocation, instead of logging a delete for every row. It is allowed here because nothing references
the staging table. The count afterwards is 0.

### 11.5 Clean up the practice tables

`DROP TABLE IF EXISTS` removes `dbo.SpillDemo` and the session temp tables used by Tasks 1, 8 and 9.
The final check returns `removed` for `dbo.SpillDemo`. This is why Task 11 must run after Tasks 8 and
9, and why the Task 8/9 screenshots were captured first.

---

## Task 12 - The Auditors Are Coming

### 12.1 Pass-mark history written by the same UPDATE

The history table is:

```sql
academic.CoursePassingScoreHistory
(
    HistoryId       BIGINT IDENTITY PRIMARY KEY,
    CourseId        INT           NOT NULL,
    OldPassingScore DECIMAL(5,2)  NULL,
    NewPassingScore DECIMAL(5,2)  NOT NULL,
    ChangedAtUtc    DATETIME2(6)  NOT NULL,
    ChangedByUserId BIGINT        NULL
)
```

The change and the history are one statement, using `OUTPUT ... INTO`:

```sql
UPDATE academic.Courses
SET PassingScore = 65
OUTPUT inserted.Id,
       deleted.PassingScore,
       inserted.PassingScore,
       SYSUTCDATETIME(),
       @ChangedByUserId
INTO academic.CoursePassingScoreHistory
    (CourseId, OldPassingScore, NewPassingScore, ChangedAtUtc, ChangedByUserId)
WHERE DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'CS')
  AND PassingScore <> 65;
```

`deleted.PassingScore` is the old value, `inserted.PassingScore` is the new value. Because both are
read from the same UPDATE, there is no window in which the course is changed but the history is not.

I chose the **CS** department because Task 11.1 already set DSAI to 65; choosing CS changes real rows.
The result was **20 courses** changed from 60.00 to 65.00. The history rows 1-20 show the course id,
old 60.00, new 65.00, the UTC timestamp and `ChangedByUserId = 2`. User 2 is the academic
administrator (`academic.office@northbridge.edu`). A real application would pass the signed-in user's
id; a script has no session user, so the script uses the academic administrator explicitly. The
`PassingScore <> 65` guard means a second run records nothing, which is correct: there was no change.

### 12.2 Archive expired announcements and delete them in one statement

The archive table mirrors the source columns and adds `ArchivedAtUtc`. `Title` is `NVARCHAR(200)` to
match the source, and the nullable columns stay nullable so the archive accepts every source row.
`Id` is the primary key, so the same announcement cannot be archived twice.

```sql
DELETE FROM communication.Announcements
OUTPUT deleted.Id,
       deleted.SectionId,
       deleted.Title,
       deleted.Body,
       deleted.PublishedAtUtc,
       deleted.ExpiresAtUtc,
       deleted.CreatedByUserId,
       deleted.CreatedAtUtc,
       deleted.UpdatedAtUtc,
       deleted.Status
INTO communication.AnnouncementsArchive
    (Id, SectionId, Title, Body, PublishedAtUtc, ExpiresAtUtc,
     CreatedByUserId, CreatedAtUtc, UpdatedAtUtc, Status)
WHERE ExpiresAtUtc IS NOT NULL
  AND ExpiresAtUtc < DATEADD(MONTH, -6, SYSUTCDATETIME());
```

`DELETE ... OUTPUT ... INTO` is a single statement: the deleted rows are written to the archive in the
same execution. The run archived **3,330** announcements and left **0** expired rows in
`communication.Announcements`. A second run archives nothing because the rows are already gone.

The six-month boundary uses `DATEADD(MONTH, -6, SYSUTCDATETIME())`, so it moves with the current date
instead of being hard-coded. `ExpiresAtUtc IS NOT NULL` is explicit because `NULL < ...` is unknown.

---

## Task 13 - The Nightly Website Sync

### Objects

`web.CourseCatalog` is the website's own copy:

```sql
web.CourseCatalog
(
    CourseId       INT PRIMARY KEY,
    Code           VARCHAR(30),
    Title          NVARCHAR(200),
    CreditHours    DECIMAL(4,2),
    IsVisible      BIT,
    LastSyncedAtUtc DATETIME2(6)
)
```

`web.SyncCourseCatalog` contains one `MERGE` statement. The procedure wrapper exists only so the test
and the nightly job can execute the same statement repeatedly; the sync itself is the single `MERGE`.

### The MERGE

```sql
MERGE web.CourseCatalog AS tgt
USING
(
    SELECT Id, Code, Title, CreditHours
    FROM academic.Courses
    WHERE IsActive = 1
) AS src
    ON tgt.CourseId = src.Id
WHEN MATCHED AND
     (tgt.Code <> src.Code
      OR tgt.Title <> src.Title
      OR tgt.CreditHours <> src.CreditHours
      OR tgt.IsVisible = 0)
    THEN UPDATE SET
             Code = src.Code,
             Title = src.Title,
             CreditHours = src.CreditHours,
             IsVisible = 1,
             LastSyncedAtUtc = SYSUTCDATETIME()
WHEN NOT MATCHED BY TARGET
    THEN INSERT (CourseId, Code, Title, CreditHours, IsVisible, LastSyncedAtUtc)
         VALUES (src.Id, src.Code, src.Title, src.CreditHours, 1, SYSUTCDATETIME())
WHEN NOT MATCHED BY SOURCE AND tgt.IsVisible = 1
    THEN UPDATE SET
             IsVisible = 0,
             LastSyncedAtUtc = SYSUTCDATETIME()
OUTPUT $action, inserted.CourseId, inserted.Code, inserted.Title, inserted.IsVisible
INTO @Changes (Action, CourseId, Code, Title, IsVisible);
```

The three branches map exactly to the business rules:

- **New active course:** in the source but not the target -> `INSERT` with `IsVisible = 1`.
- **Changed course:** matched and the code, title or credits differ -> `UPDATE` the three values.
  `OR tgt.IsVisible = 0` also re-publishes a course that was previously hidden and is active again.
- **No longer active:** in the target but not the active source -> set `IsVisible = 0`. It is **never
  deleted**, so old links and analytics history keep working.
- **Already correct:** no branch matches, so a third run changes nothing.

The `OUTPUT` writes one row per affected row into `@Changes`; the procedure then selects that table so
each run prints exactly what it changed. `LastSyncedAtUtc` is touched only when a row really changes.

### Test results

| Run | What was changed first | What the sync did |
|---|---|---|
| 1 | none (catalog empty) | 197 `INSERT` rows; catalog 197 rows, 197 visible, 0 hidden |
| 2 | course 7 renamed, course 8 deactivated | `UPDATE 7 CS107 Operating Systems (Renamed) 1` and `UPDATE 8 CS108 Computer Networks 0` |
| 3 | nothing | no rows returned; catalog still 197 rows, 197 visible |

The test changes and the sync runs 2 and 3 happen inside one transaction that is rolled back, so the
test leaves the catalog and the courses exactly as they were. The final count after the rollback is
197 rows and 197 visible.

Why a procedure: the assignment asks for **one statement**, and the `MERGE` is that one statement. The
procedure does not add a second sync; it only gives the nightly job a named, re-runnable entry point.

---

## Summary of submission contents

- `SQL/Task 1` ... `SQL/Task 13` - one `.sql` file per task, task numbers above each answer.
- `Screenshots/` - eight actual-plan screenshots for Tasks 6, 7, 8 and 9.
- `NOTES.md` - this file.

All thirteen scripts were run in order on a clean restore; the final run had no errors. Task 12.1 and
Task 12.2 are intentionally one-shot data changes: on a second run they correctly change/archive
nothing. Task 13 is safe to run any number of times, and the third run proved it changes nothing.
