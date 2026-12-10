-- 5.1
SELECT
    Code        AS [Course Code],
    Title       AS [Course Title],
    CreditHours AS [Credit Hours]
FROM academic.Courses
ORDER BY CreditHours DESC, Title ASC;

-- 5.2
SELECT TOP (5)
    Id, FirstName, LastName, Email
FROM [identity].Users
ORDER BY NEWID();

-- 5.3
SELECT
    Id,
    '[' + Email + ']'                                   AS EmailWithBrackets,
    DATALENGTH(Email)                                   AS ActualBytes,
    DATALENGTH(LTRIM(RTRIM(Email)))                     AS TrimmedBytes,
    DATALENGTH(Email) - DATALENGTH(LTRIM(RTRIM(Email))) AS ExtraBytes
FROM [identity].Users
WHERE DATALENGTH(Email) <> DATALENGTH(LTRIM(RTRIM(Email)));

-- 5.4
SELECT Id, Email
FROM [identity].Users
WHERE Email COLLATE Latin1_General_BIN2
      <> LOWER(Email) COLLATE Latin1_General_BIN2;

-- 5.5
SELECT Id, Email
FROM [identity].Users
WHERE CHARINDEX('@', Email) = 0
   OR CHARINDEX('@', Email) = 1
   OR CHARINDEX('.', Email, CHARINDEX('@', Email) + 1) = 0;

-- 5.6
SELECT DISTINCT
    LOWER(LTRIM(RTRIM(
        SUBSTRING(Email, CHARINDEX('@', Email) + 1, 320)))) AS Provider
FROM [identity].Users
WHERE CHARINDEX('@', Email) > 0
ORDER BY Provider;

-- 5.7
SELECT Id, FirstName, LastName, LastLoginAtUtc
FROM [identity].Users
ORDER BY
    CASE WHEN LastLoginAtUtc IS NULL THEN 1 ELSE 0 END,
    LastLoginAtUtc DESC,
    Id;

-- 5.8
SELECT Id, InvoiceId, Amount, PaidAtUtc
FROM finance.Payments
WHERE PaidAtUtc >= '2026-10-01'
  AND PaidAtUtc <  '2026-11-01'
ORDER BY PaidAtUtc, Id;

-- 5.9
SELECT
    Id,
    InvoiceId,
    Amount,
    PaidAtUtc,
    CAST(PaidAtUtc AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time'
         AS DATETIME2(0)) AS PaidAtCairo
FROM finance.Payments
WHERE PaidAtUtc IS NOT NULL
  AND DATEPART(HOUR,
        PaidAtUtc AT TIME ZONE 'UTC' AT TIME ZONE 'Egypt Standard Time') < 5
ORDER BY PaidAtCairo, Id;

-- 5.10
SELECT Id, SectionId, SessionDate, Topic
FROM attendance.AttendanceSessions
WHERE DATEDIFF(DAY, '2000-01-07', SessionDate) % 7 = 0
ORDER BY SessionDate, Id;

-- 5.11
SELECT Id, FirstName, LastName, PhoneNumber
FROM [identity].Users
WHERE PhoneNumber LIKE '01[0125][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
   OR PhoneNumber LIKE '+201[0125][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]'
   OR PhoneNumber LIKE '00201[0125][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]';

-- 5.12
SELECT
    Id,
    CASE
        WHEN PhoneNumber IS NULL OR LEN(PhoneNumber) <= 5
            THEN REPLICATE('*', ISNULL(LEN(PhoneNumber), 0))
        ELSE LEFT(PhoneNumber, 3)
             + REPLICATE('*', LEN(PhoneNumber) - 5)
             + RIGHT(PhoneNumber, 2)
    END AS MaskedPhone
FROM [identity].Users
WHERE PhoneNumber IS NOT NULL;

-- 5.13
SELECT
    InvoiceNumber,
    CASE
        WHEN CHARINDEX('-', InvoiceNumber) > 0
        THEN TRY_CAST(
                 RIGHT(InvoiceNumber,
                       CHARINDEX('-', REVERSE(InvoiceNumber)) - 1) AS INT)
    END AS RunningNumber
FROM finance.Invoices
ORDER BY RunningNumber, InvoiceNumber;

-- 5.14
SELECT
    Id,
    Title,
    CASE
        WHEN EstimatedMinutes IS NULL THEN N'Not set'
        ELSE CONCAT(EstimatedMinutes / 60, N' h ',
                    EstimatedMinutes % 60, N' min')
    END AS LessonLength
FROM content.Lessons;

-- 5.15
SELECT Id, Title, Body
FROM communication.Announcements
WHERE Title LIKE '%[0-9][%]%'
   OR Body  LIKE '%[0-9][%]%';

-- 5.16
SELECT TOP (5) WITH TIES
    Id, InvoiceNumber, TotalAmount
FROM finance.Invoices
ORDER BY TotalAmount DESC;

-- 5.17
SELECT TOP (10) PERCENT WITH TIES
    Id, InvoiceId, Amount
FROM finance.Payments
ORDER BY Amount DESC;

-- 5.18
SELECT Id, SectionCode, Location
FROM delivery.Sections
WHERE Location IS NULL
   OR Location <> N'Hall A';

-- 5.19
SELECT
    Id,
    InvoiceNumber,
    TotalAmount,
    PaidAmount,
    TotalAmount - PaidAmount AS AmountOwed,
    CASE WHEN PaidAmount = 0 THEN 'Not Paid'
         ELSE 'Partially Paid'
    END AS PaymentState,
    CASE WHEN DueAtUtc IS NOT NULL
              AND DueAtUtc < SYSUTCDATETIME()
         THEN 'Yes' ELSE 'No'
    END AS IsOverdue,
    ISNULL(CAST(100.0 * PaidAmount / NULLIF(TotalAmount, 0) AS DECIMAL(5,1)), 0)
        AS PercentPaid
FROM finance.Invoices
WHERE PaidAmount < TotalAmount
ORDER BY AmountOwed DESC, Id;

-- 5.20
SELECT Id, FirstName, LastName, Email, CreatedAtUtc
FROM [identity].Users
ORDER BY CreatedAtUtc DESC, Id DESC
OFFSET 40 ROWS FETCH NEXT 20 ROWS ONLY;

-- 5.21
DECLARE @LastSeenId BIGINT = 1000;

SELECT TOP (50)
    Id, OccurredAtUtc, ActionCode, EntityName, EntityKey
FROM operations.AuditLogs
WHERE Id > @LastSeenId
ORDER BY Id;

-- 5.22
SELECT TOP (10)
    Id, InvoiceId, Amount, PaidAtUtc
FROM finance.Payments
WHERE PaidAtUtc IS NOT NULL
ORDER BY PaidAtUtc DESC, Id DESC;

-- 5.23
SELECT TOP (10)
    UPPER(LTRIM(RTRIM(Title))) AS LessonTitle,
    LEN(LTRIM(RTRIM(Title)))   AS TitleLength,
    CASE
        WHEN MAX(EstimatedMinutes) IS NULL      THEN 'Not set'
        WHEN MAX(EstimatedMinutes) <= 15        THEN 'Quick'
        WHEN MAX(EstimatedMinutes) <= 45        THEN 'Standard'
        ELSE 'Long'
    END AS LessonKind
FROM content.Lessons
WHERE IsPublished = 1
  AND LEN(LTRIM(RTRIM(Title))) > 40
GROUP BY UPPER(LTRIM(RTRIM(Title))), LEN(LTRIM(RTRIM(Title)))
ORDER BY TitleLength DESC, LessonTitle;

-- 5.24
SELECT TOP (12)
    CONVERT(CHAR(7), DueAtUtc, 23) AS DueMonth,
    CurrencyCode,
    CASE WHEN PaidAmount = 0 THEN 'Not Paid' ELSE 'Partially Paid' END
        AS PaymentState,
    COUNT(*)                      AS InvoiceCount,
    SUM(TotalAmount - PaidAmount)  AS TotalOwed
FROM finance.Invoices
WHERE DueAtUtc IS NOT NULL
  AND DueAtUtc < SYSUTCDATETIME()
  AND PaidAmount < TotalAmount
GROUP BY
    CONVERT(CHAR(7), DueAtUtc, 23),
    CurrencyCode,
    CASE WHEN PaidAmount = 0 THEN 'Not Paid' ELSE 'Partially Paid' END
ORDER BY DueMonth DESC, TotalOwed DESC;
