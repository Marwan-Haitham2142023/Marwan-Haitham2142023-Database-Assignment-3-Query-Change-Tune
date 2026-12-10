SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;

-- 11.1
UPDATE academic.Courses
SET PassingScore = 65
WHERE DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'DSAI')
  AND PassingScore <> 65;

SELECT Id, Code, Title, PassingScore
FROM academic.Courses
WHERE DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'DSAI');

-- 11.2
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

SELECT FinalGrade, COUNT(*) AS EnrollmentCount
FROM delivery.Enrollments
WHERE FinalGrade IS NOT NULL
  AND EnrollmentStatusId IN
      (SELECT Id FROM ref.EnrollmentStatuses WHERE IsFinal = 1)
GROUP BY FinalGrade
ORDER BY FinalGrade;

-- 11.3
UPDATE [identity].Roles
SET IsDeleted = 1
WHERE Code = 'TA';

SELECT Id, Code, Name, IsDeleted
FROM [identity].Roles
WHERE Code = 'TA';

-- 11.4
IF OBJECT_ID('finance.PaymentStaging') IS NULL
BEGIN
    CREATE TABLE finance.PaymentStaging
    (
        StagingId        INT IDENTITY(1,1) NOT NULL
                         CONSTRAINT PK_PaymentStaging PRIMARY KEY,
        InvoiceId        BIGINT       NOT NULL,
        PaymentMethodId  TINYINT      NOT NULL,
        Amount           DECIMAL(18,2) NOT NULL,
        CurrencyCode     CHAR(3)      NOT NULL,
        ExternalReference NVARCHAR(400) NULL,
        PaidAtUtc        DATETIME2(6) NULL,
        CreatedByUserId  BIGINT       NOT NULL,
        CreatedAtUtc     DATETIME2(6) NOT NULL,
        Kind             TINYINT      NOT NULL,
        Status           TINYINT      NOT NULL,
        LoadedAtUtc      DATETIME2(6) NOT NULL
                         CONSTRAINT DF_PaymentStaging_LoadedAtUtc DEFAULT SYSUTCDATETIME()
    );
END;

DECLARE @StagingUserId BIGINT = (SELECT MIN(Id) FROM [identity].Users);

INSERT INTO finance.PaymentStaging
    (InvoiceId, PaymentMethodId, Amount, CurrencyCode,
     ExternalReference, PaidAtUtc, CreatedByUserId, CreatedAtUtc,
     Kind, Status)
SELECT TOP (3)
       i.Id,
       1,
       100.00,
       'EGP',
       CONCAT('STAGE-', i.Id),
       SYSUTCDATETIME(),
       @StagingUserId,
       SYSUTCDATETIME(),
       1,
       2
FROM finance.Invoices AS i
ORDER BY i.Id;

SELECT COUNT(*) AS RowsLoaded FROM finance.PaymentStaging;

TRUNCATE TABLE finance.PaymentStaging;

SELECT COUNT(*) AS RowsAfterTruncate FROM finance.PaymentStaging;

-- 11.5
DROP TABLE IF EXISTS dbo.SpillDemo;
DROP TABLE IF EXISTS #LateInvoices;
DROP TABLE IF EXISTS #SortedSpill;
DROP TABLE IF EXISTS #SortedSpillFixed;

SELECT
    CASE WHEN OBJECT_ID('dbo.SpillDemo') IS NULL
         THEN 'removed' ELSE 'still exists' END AS SpillDemoStatus;
