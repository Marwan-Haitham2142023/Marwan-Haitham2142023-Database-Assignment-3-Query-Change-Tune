-- 3.1
IF NOT EXISTS (SELECT 1 FROM sys.sequences
               WHERE name = 'InvoiceNumberSeq'
                 AND schema_id = SCHEMA_ID('finance'))
BEGIN
    CREATE SEQUENCE finance.InvoiceNumberSeq
        AS INT
        START WITH 1
        INCREMENT BY 1
        MINVALUE 1
        NO MAXVALUE
        NO CYCLE
        CACHE 50;
END;

-- 3.2
DECLARE @NextNumber INT = NEXT VALUE FOR finance.InvoiceNumberSeq;
DECLARE @Now DATETIME2(6) = SYSUTCDATETIME();

DECLARE @InvoiceNumber VARCHAR(30) =
    CONCAT('LAB-INV-', YEAR(@Now), '-',
           RIGHT('000000' + CAST(@NextNumber AS VARCHAR(10)), 6));

DECLARE @StudentId BIGINT =
    (SELECT TOP (1) Id FROM [identity].StudentProfiles ORDER BY Id);

DECLARE @TermId INT =
    COALESCE(
        (SELECT TOP (1) Id
         FROM delivery.AcademicTerms
         WHERE StartDate <= CAST(@Now AS DATE)
           AND EndDate   >= CAST(@Now AS DATE)
         ORDER BY StartDate DESC),
        (SELECT TOP (1) Id
         FROM delivery.AcademicTerms
         ORDER BY StartDate DESC));

INSERT INTO finance.Invoices
    (InvoiceNumber, StudentId, TermId, CurrencyCode, IssuedAtUtc,
     DueAtUtc, TotalAmount, PaidAmount, CreatedAtUtc, Status)
VALUES
    (@InvoiceNumber, @StudentId, @TermId, 'EGP', @Now,
     DATEADD(DAY, 30, @Now), 4500, 0, @Now, 1);

SELECT InvoiceNumber, StudentId, TermId, TotalAmount, PaidAmount,
       IssuedAtUtc, DueAtUtc, Status
FROM finance.Invoices
WHERE InvoiceNumber = @InvoiceNumber;

-- 3.3
DECLARE @TakenInRolledBackTransaction INT;
DECLARE @NextNumberAfterRollback INT;

BEGIN TRANSACTION;
    SET @TakenInRolledBackTransaction = NEXT VALUE FOR finance.InvoiceNumberSeq;
ROLLBACK TRANSACTION;

SET @NextNumberAfterRollback = NEXT VALUE FOR finance.InvoiceNumberSeq;

SELECT
    @TakenInRolledBackTransaction AS TakenThenRolledBack,
    @NextNumberAfterRollback      AS NextNumberGiven,
    @NextNumberAfterRollback - @TakenInRolledBackTransaction AS Gap;
