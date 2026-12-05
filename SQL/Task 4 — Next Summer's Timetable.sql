-- 4
DECLARE @NewTermId INT =
    (SELECT Id FROM delivery.AcademicTerms WHERE TermCode = 'SUM-2027');

DECLARE @SourceTermId INT =
    (SELECT TOP (1) t.Id
     FROM delivery.AcademicTerms AS t
     WHERE t.Id <> @NewTermId
       AND t.StartDate <= CAST(SYSUTCDATETIME() AS DATE)
       AND EXISTS (SELECT 1 FROM delivery.Sections AS s WHERE s.TermId = t.Id)
     ORDER BY t.StartDate DESC);

INSERT INTO delivery.Sections
    (CourseId, TermId, SectionCode, Capacity, Location,
     CreatedAtUtc, DeliveryMode, Status)
SELECT
    CourseId, @NewTermId, SectionCode, Capacity, Location,
    SYSUTCDATETIME(), DeliveryMode,
    Status          
FROM delivery.Sections
WHERE TermId = @SourceTermId;

-- show the new sections
SELECT *
FROM delivery.Sections
WHERE TermId = @NewTermId
ORDER BY CourseId, SectionCode;