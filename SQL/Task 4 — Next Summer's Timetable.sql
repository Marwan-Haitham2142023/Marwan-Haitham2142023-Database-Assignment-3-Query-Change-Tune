DECLARE @NewTermId INT =
    (SELECT Id FROM delivery.AcademicTerms WHERE TermCode = 'SUM-2027');

DECLARE @SourceTermId INT =
    (SELECT TOP (1) t.Id
     FROM delivery.AcademicTerms AS t
     WHERE t.Id <> @NewTermId
       AND t.StartDate <= CAST(SYSUTCDATETIME() AS DATE)
       AND EXISTS (SELECT 1 FROM delivery.Sections AS s WHERE s.TermId = t.Id)
     ORDER BY t.StartDate DESC);

IF @NewTermId IS NULL
    THROW 50001, 'Summer 2027 term does not exist. Run Task 2 first.', 1;
IF @SourceTermId IS NULL
    THROW 50002, 'No started term with sections was found.', 1;

-- 4.1
IF NOT EXISTS (SELECT 1 FROM delivery.Sections WHERE TermId = @NewTermId)
BEGIN
    INSERT INTO delivery.Sections
        (CourseId, TermId, SectionCode, Capacity, Location,
         CreatedAtUtc, DeliveryMode, Status)
    SELECT
        CourseId,
        @NewTermId,
        SectionCode,
        Capacity,
        Location,
        SYSUTCDATETIME(),
        DeliveryMode,
        1
    FROM delivery.Sections
    WHERE TermId = @SourceTermId;
END;

-- 4.2
IF OBJECT_ID('tempdb..#SectionMap') IS NOT NULL
    DROP TABLE #SectionMap;

CREATE TABLE #SectionMap
(
    OldSectionId BIGINT NOT NULL PRIMARY KEY,
    NewSectionId BIGINT NOT NULL
);

INSERT INTO #SectionMap (OldSectionId, NewSectionId)
SELECT
    o.Id,
    (SELECT n.Id
     FROM delivery.Sections AS n
     WHERE n.TermId      = @NewTermId
       AND n.CourseId    = o.CourseId
       AND n.SectionCode = o.SectionCode)
FROM delivery.Sections AS o
WHERE o.TermId = @SourceTermId;

IF NOT EXISTS (SELECT 1
               FROM delivery.SectionMeetingSlots AS ms
               WHERE ms.SectionId IN (SELECT NewSectionId FROM #SectionMap))
BEGIN
    INSERT INTO delivery.SectionMeetingSlots
        (SectionId, DayCode, StartTime, EndTime)
    SELECT
        (SELECT m.NewSectionId
         FROM #SectionMap AS m
         WHERE m.OldSectionId = ms.SectionId)   AS NewSectionId,
        ms.DayCode,
        ms.StartTime,
        ms.EndTime
    FROM delivery.SectionMeetingSlots AS ms
    WHERE ms.SectionId IN (SELECT OldSectionId FROM #SectionMap);
END;

SELECT
    s.Id,
    (SELECT c.Code
     FROM academic.Courses AS c
     WHERE c.Id = s.CourseId)   AS CourseCode,
    (SELECT c.Title
     FROM academic.Courses AS c
     WHERE c.Id = s.CourseId)   AS CourseTitle,
    s.SectionCode,
    s.Capacity,
    s.Location,
    s.DeliveryMode,
    s.Status
FROM delivery.Sections AS s
WHERE s.TermId = @NewTermId
ORDER BY CourseCode, s.SectionCode;

SELECT
    (SELECT COUNT(*)
     FROM delivery.Sections
     WHERE TermId = @NewTermId)                       AS NewSections,
    (SELECT COUNT(*)
     FROM delivery.SectionMeetingSlots
     WHERE SectionId IN
           (SELECT Id FROM delivery.Sections
            WHERE TermId = @NewTermId))               AS NewMeetingSlots;
