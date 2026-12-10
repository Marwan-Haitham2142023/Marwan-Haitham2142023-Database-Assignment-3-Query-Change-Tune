-- 8.1
IF OBJECT_ID('dbo.SpillDemo') IS NOT NULL
    DROP TABLE dbo.SpillDemo;

CREATE TABLE dbo.SpillDemo
(
    Id       INT IDENTITY(1,1) NOT NULL
             CONSTRAINT PK_SpillDemo PRIMARY KEY,
    Category VARCHAR(20)   NOT NULL,
    Amount   DECIMAL(18,2) NOT NULL
);

INSERT INTO dbo.SpillDemo (Category, Amount)
SELECT TOP (1000)
       'seed',
       1
FROM sys.all_objects;

CREATE STATISTICS ST_SpillDemo_Amount ON dbo.SpillDemo (Amount) WITH FULLSCAN;
UPDATE STATISTICS dbo.SpillDemo WITH FULLSCAN;
EXEC sp_autostats 'dbo.SpillDemo', 'OFF';

WITH Numbers AS
(
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1
    FROM Numbers
    WHERE n < 3000000
)
INSERT INTO dbo.SpillDemo (Category, Amount)
SELECT
       'cat' + RIGHT('00' + CAST(ABS(CHECKSUM(NEWID())) % 50 AS VARCHAR(2)), 2),
       2
FROM Numbers
OPTION (MAXRECURSION 0);

SELECT COUNT(*) AS ActualRows,
       SUM(CASE WHEN Amount = 2 THEN 1 ELSE 0 END) AS RowsMatchingFilter
FROM dbo.SpillDemo;

-- 8.2
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SET STATISTICS XML ON;

IF OBJECT_ID('tempdb..#SortedSpill') IS NOT NULL
    DROP TABLE #SortedSpill;

SELECT Id, Category, Amount
INTO #SortedSpill
FROM dbo.SpillDemo
WHERE Amount = 2
ORDER BY Category
OFFSET 100 ROWS FETCH NEXT 3000000 ROWS ONLY
OPTION (MAXDOP 1);

SET STATISTICS XML OFF;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;

DROP TABLE #SortedSpill;

-- 8.3
UPDATE STATISTICS dbo.SpillDemo WITH FULLSCAN;
EXEC sp_autostats 'dbo.SpillDemo', 'ON';

-- 8.4
SET STATISTICS IO ON;
SET STATISTICS TIME ON;
SET STATISTICS XML ON;

IF OBJECT_ID('tempdb..#SortedSpillFixed') IS NOT NULL
    DROP TABLE #SortedSpillFixed;

SELECT Id, Category, Amount
INTO #SortedSpillFixed
FROM dbo.SpillDemo
WHERE Amount = 2
ORDER BY Category
OFFSET 100 ROWS FETCH NEXT 3000000 ROWS ONLY
OPTION (MAXDOP 1);

SET STATISTICS XML OFF;
SET STATISTICS TIME OFF;
SET STATISTICS IO OFF;

DROP TABLE #SortedSpillFixed;
