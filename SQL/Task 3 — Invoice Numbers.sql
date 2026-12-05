--3.1
CREATE SEQUENCE finance.InvoiceNumberSeq
    AS INT
    START WITH 1          
    INCREMENT BY 1
    NO CYCLE;



--3.2
DECLARE @Next INT = NEXT VALUE FOR finance.InvoiceNumberSeq;
DECLARE @Now DATETIME2(0) = SYSUTCDATETIME();
DECLARE @InvoiceNumber VARCHAR(30) =
    CONCAT('LAB-INV-', YEAR(@Now), '-', FORMAT(@Next, '000000'));

INSERT INTO finance.Invoices
    (InvoiceNumber, StudentId, TermId, CurrencyCode, IssuedAtUtc,
     DueAtUtc, TotalAmount, PaidAmount, CreatedAtUtc, Status)
VALUES
    (@InvoiceNumber,
     (SELECT TOP (1) Id FROM [identity].StudentProfiles ORDER BY Id),
     (SELECT TOP (1) Id FROM delivery.AcademicTerms
      WHERE StartDate <= CAST(@Now AS DATE)
      ORDER BY StartDate DESC),
     'EGP', @Now, DATEADD(DAY, 30, @Now), 4500, 0, @Now,
     1);                  

SELECT * FROM finance.Invoices WHERE InvoiceNumber = @InvoiceNumber;


--3.3
DECLARE @Taken INT, @After INT;

BEGIN TRANSACTION;
    SET @Taken = NEXT VALUE FOR finance.InvoiceNumberSeq;
ROLLBACK TRANSACTION;

SET @After = NEXT VALUE FOR finance.InvoiceNumberSeq;

SELECT @Taken AS TakenThenRolledBack, @After AS NextNumberGiven;