-- 7.1  Problem: YEAR()/MONTH() are applied to the column, so SQL Server must read every row.
SELECT Id, Email
FROM [identity].Users
WHERE CreatedAtUtc >= '2026-03-01'
  AND CreatedAtUtc <  '2026-04-01';

-- 7.2  Problem: DATEDIFF on the column. DATEDIFF counts day boundaries, so this is the exact equivalent.
SELECT Id, InvoiceId, Amount
FROM finance.Payments
WHERE PaidAtUtc >= DATEADD(DAY, -30, CAST(SYSUTCDATETIME() AS DATE));

-- 7.3  Problem: LEFT() on the column.
SELECT Id, FirstName, LastName
FROM [identity].Users
WHERE LastName LIKE N'Abd%';

-- 7.4  Problem: arithmetic on the column.
SELECT *
FROM operations.AuditLogs
WHERE Id = 50000;

-- 7.5  Problem: N'...' is nvarchar but InvoiceNumber is varchar, so the column gets converted (CONVERT_IMPLICIT).
SELECT Id, TotalAmount, PaidAmount
FROM finance.Invoices
WHERE InvoiceNumber = 'LAB-INV-2026-000001';

-- 7.6  Problem: UPPER() on the column. First check the collation:
SELECT DATABASEPROPERTYEX(DB_NAME(), 'Collation') AS DbCollation;   
DECLARE @Email NVARCHAR(320) = N'...';
SELECT Id, FirstName, LastName
FROM [identity].Users
WHERE Email = @Email;

-- 7.7  Problem: one cached plan must serve both the NULL and the non-NULL case.
DECLARE @LastName NVARCHAR(100) = N'Hassan';
SELECT Id, FirstName, Email
FROM [identity].Users
WHERE (@LastName IS NULL OR LastName = @LastName)
OPTION (RECOMPILE);


-- 7.8  Slow: ISNULL() on the column.
SELECT Id, InvoiceId, Amount
FROM finance.Payments
WHERE ISNULL(PaidAtUtc, '1900-01-01') >= '2026-10-01';
-- Fast:
SELECT Id, InvoiceId, Amount
FROM finance.Payments
WHERE PaidAtUtc >= '2026-10-01';
