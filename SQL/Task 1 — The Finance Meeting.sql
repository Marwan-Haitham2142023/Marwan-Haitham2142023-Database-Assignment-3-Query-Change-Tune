--1.1
SELECT
    i.InvoiceNumber,
    i.StudentId,
    (SELECT sp.StudentNumber
     FROM [identity].StudentProfiles AS sp
     WHERE sp.Id = i.StudentId)                 AS StudentNumber,
    i.TotalAmount,
    i.PaidAmount,
    i.TotalAmount - i.PaidAmount                AS Remaining,
    DATEDIFF(DAY, i.DueAtUtc, SYSUTCDATETIME()) AS DaysLate
INTO #LateInvoices
FROM finance.Invoices AS i
WHERE i.DueAtUtc < SYSUTCDATETIME()
  AND i.PaidAmount < i.TotalAmount;

--1.2

select i.InvoiceNumber,i.DueAtUtc,DATEDIFf(DAY,i.DueAtUtc,SYSUTCDATETIME()) as DaysLate,
case
when DATEDIFF(DAY, i.DueAtUtc, SYSUTCDATETIME())>60 or i.TotalAmount - i.PaidAmount>10000  then 'Urgent'
when DATEDIFF(DAY, i.DueAtUtc, SYSUTCDATETIME())>30 then 'Medium'
else 'Low'
end
as [Priority]
into #StudentPriority
 from finance.Invoices as i


--1.3
select * from #StudentPriority s
order by 
case 
when s.Priority='Urgent' then 1
when s.Priority='Medium' then 2
else 3
end