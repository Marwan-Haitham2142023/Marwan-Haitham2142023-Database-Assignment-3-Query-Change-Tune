SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;

-- 12.1
IF OBJECT_ID('academic.CoursePassingScoreHistory') IS NULL
BEGIN
    CREATE TABLE academic.CoursePassingScoreHistory
    (
        HistoryId       BIGINT IDENTITY(1,1) NOT NULL
                        CONSTRAINT PK_CoursePassingScoreHistory PRIMARY KEY,
        CourseId        INT           NOT NULL,
        OldPassingScore DECIMAL(5,2)  NULL,
        NewPassingScore DECIMAL(5,2)  NOT NULL,
        ChangedAtUtc    DATETIME2(6)  NOT NULL,
        ChangedByUserId BIGINT        NULL
    );
END;

DECLARE @ChangedByUserId BIGINT =
    (SELECT MIN(UserId)
     FROM [identity].UserRoles
     WHERE RoleId =
           (SELECT Id FROM [identity].Roles WHERE Code = 'ACADEMIC_ADMIN'));

UPDATE academic.Courses
SET PassingScore = 65
OUTPUT
    inserted.Id,
    deleted.PassingScore,
    inserted.PassingScore,
    SYSUTCDATETIME(),
    @ChangedByUserId
INTO academic.CoursePassingScoreHistory
    (CourseId, OldPassingScore, NewPassingScore, ChangedAtUtc, ChangedByUserId)
WHERE DepartmentId = (SELECT Id FROM academic.Departments WHERE Code = 'CS')
  AND PassingScore <> 65;

SELECT
    h.HistoryId,
    h.CourseId,
    h.OldPassingScore,
    h.NewPassingScore,
    h.ChangedAtUtc,
    h.ChangedByUserId
FROM academic.CoursePassingScoreHistory AS h
ORDER BY h.HistoryId;

-- 12.2
IF OBJECT_ID('communication.AnnouncementsArchive') IS NULL
BEGIN
    CREATE TABLE communication.AnnouncementsArchive
    (
        Id              BIGINT        NOT NULL
                        CONSTRAINT PK_AnnouncementsArchive PRIMARY KEY,
        SectionId       BIGINT        NULL,
        Title           NVARCHAR(200) NOT NULL,
        Body            NVARCHAR(MAX) NOT NULL,
        PublishedAtUtc  DATETIME2(6)  NULL,
        ExpiresAtUtc    DATETIME2(6)  NULL,
        CreatedByUserId BIGINT        NULL,
        CreatedAtUtc    DATETIME2(6)  NULL,
        UpdatedAtUtc    DATETIME2(6)  NULL,
        Status          TINYINT       NULL,
        ArchivedAtUtc   DATETIME2(6)  NOT NULL
                        CONSTRAINT DF_AnnouncementsArchive_ArchivedAtUtc DEFAULT SYSUTCDATETIME()
    );
END;

DELETE FROM communication.Announcements
OUTPUT
    deleted.Id,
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

SELECT COUNT(*) AS ArchivedRows FROM communication.AnnouncementsArchive;
SELECT COUNT(*) AS RemainingExpiredRows
FROM communication.Announcements
WHERE ExpiresAtUtc IS NOT NULL
  AND ExpiresAtUtc < DATEADD(MONTH, -6, SYSUTCDATETIME());
