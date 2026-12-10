SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;

IF SCHEMA_ID('web') IS NULL
    EXEC('CREATE SCHEMA web');

IF OBJECT_ID('web.CourseCatalog') IS NULL
BEGIN
    CREATE TABLE web.CourseCatalog
    (
        CourseId       INT           NOT NULL
                       CONSTRAINT PK_CourseCatalog PRIMARY KEY,
        Code           VARCHAR(30)   NOT NULL,
        Title          NVARCHAR(200) NOT NULL,
        CreditHours    DECIMAL(4,2)  NOT NULL,
        IsVisible      BIT           NOT NULL
                       CONSTRAINT DF_CourseCatalog_IsVisible DEFAULT 1,
        LastSyncedAtUtc DATETIME2(6) NOT NULL
                       CONSTRAINT DF_CourseCatalog_LastSyncedAtUtc DEFAULT SYSUTCDATETIME()
    );
END;
GO

-- 13.1
CREATE OR ALTER PROCEDURE web.SyncCourseCatalog
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Changes TABLE
    (
        Action    NVARCHAR(10)  NOT NULL,
        CourseId  INT           NOT NULL,
        Code      VARCHAR(30)   NOT NULL,
        Title     NVARCHAR(200) NOT NULL,
        IsVisible BIT           NOT NULL
    );

    MERGE web.CourseCatalog AS tgt
    USING
    (
        SELECT Id, Code, Title, CreditHours
        FROM academic.Courses
        WHERE IsActive = 1
    ) AS src
        ON tgt.CourseId = src.Id
    WHEN MATCHED AND
         (tgt.Code        <> src.Code
          OR tgt.Title     <> src.Title
          OR tgt.CreditHours <> src.CreditHours
          OR tgt.IsVisible = 0)
        THEN UPDATE SET
                 Code            = src.Code,
                 Title           = src.Title,
                 CreditHours     = src.CreditHours,
                 IsVisible       = 1,
                 LastSyncedAtUtc = SYSUTCDATETIME()
    WHEN NOT MATCHED BY TARGET
        THEN INSERT (CourseId, Code, Title, CreditHours, IsVisible, LastSyncedAtUtc)
             VALUES (src.Id, src.Code, src.Title, src.CreditHours, 1, SYSUTCDATETIME())
    WHEN NOT MATCHED BY SOURCE AND tgt.IsVisible = 1
        THEN UPDATE SET
                 IsVisible       = 0,
                 LastSyncedAtUtc = SYSUTCDATETIME()
    OUTPUT
        $action,
        inserted.CourseId,
        inserted.Code,
        inserted.Title,
        inserted.IsVisible
    INTO @Changes (Action, CourseId, Code, Title, IsVisible);

    SELECT Action, CourseId, Code, Title, IsVisible
    FROM @Changes
    ORDER BY Action, CourseId;
END;
GO

PRINT '--- run 1: first sync ---';
EXEC web.SyncCourseCatalog;

SELECT
    COUNT(*) AS CatalogRows,
    SUM(CASE WHEN IsVisible = 1 THEN 1 ELSE 0 END) AS VisibleRows,
    SUM(CASE WHEN IsVisible = 0 THEN 1 ELSE 0 END) AS HiddenRows
FROM web.CourseCatalog;

BEGIN TRANSACTION;

    UPDATE academic.Courses
    SET Title = N'Operating Systems (Renamed)'
    WHERE Id = 7;

    UPDATE academic.Courses
    SET IsActive = 0
    WHERE Id = 8;

    PRINT '--- run 2: rename course 7 and deactivate course 8 ---';
    EXEC web.SyncCourseCatalog;

    PRINT '--- run 3: nothing changed ---';
    EXEC web.SyncCourseCatalog;

ROLLBACK TRANSACTION;

SELECT
    COUNT(*) AS CatalogRowsAfterTestRollback,
    SUM(CASE WHEN IsVisible = 1 THEN 1 ELSE 0 END) AS VisibleRowsAfterTestRollback
FROM web.CourseCatalog;
