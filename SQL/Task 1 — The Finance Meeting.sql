-- 1.1
IF OBJECT_ID('tempdb..#LateInvoices') IS NOT NULL
    DROP TABLE #LateInvoices;

SELECT
    i.InvoiceNumber,
    i.StudentId,
    (SELECT sp.StudentNumber
     FROM [identity].StudentProfiles AS sp
     WHERE sp.Id = i.StudentId)                       AS StudentNumber,
    i.TotalAmount,
    i.PaidAmount,
    i.TotalAmount - i.PaidAmount                      AS Remaining,
    DATEDIFF(DAY, i.DueAtUtc, SYSUTCDATETIME())       AS DaysLate,
    CASE
        WHEN DATEDIFF(DAY, i.DueAtUtc, SYSUTCDATETIME()) > 60
          OR i.TotalAmount - i.PaidAmount > 10000     THEN 'Urgent'
        WHEN DATEDIFF(DAY, i.DueAtUtc, SYSUTCDATETIME()) > 30
                                                      THEN 'Medium'
        ELSE 'Low'
    END                                               AS Priority
INTO #LateInvoices
FROM finance.Invoices AS i
WHERE i.DueAtUtc < SYSUTCDATETIME()
  AND i.PaidAmount < i.TotalAmount;

-- 1.2
SELECT
    Priority,
    COUNT(*)        AS InvoiceCount,
    SUM(Remaining)  AS TotalRemaining
FROM #LateInvoices
GROUP BY Priority
ORDER BY CASE Priority WHEN 'Urgent' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END;

-- 1.3
SELECT
    InvoiceNumber,
    StudentNumber,
    TotalAmount,
    PaidAmount,
    Remaining,
    DaysLate,
    Priority
FROM #LateInvoices
ORDER BY
    CASE Priority
        WHEN 'Urgent' THEN 1
        WHEN 'Medium' THEN 2
        ELSE 3
    END,
    Remaining DESC,
    InvoiceNumber;
