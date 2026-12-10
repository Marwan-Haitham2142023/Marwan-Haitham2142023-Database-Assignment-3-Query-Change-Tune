-- 2.1
IF NOT EXISTS (SELECT 1 FROM academic.Departments WHERE Code = 'DSAI')
BEGIN
    INSERT INTO academic.Departments
        (Code, Name, Description, IsActive, CreatedAtUtc, IsDeleted)
    VALUES
        ('DSAI',
         N'Data Science & Artificial Intelligence',
         N'Artificial intelligence, data engineering and analytics.',
         1, SYSUTCDATETIME(), 0);
END;

DECLARE @DSAIDepartmentId INT =
    (SELECT Id FROM academic.Departments WHERE Code = 'DSAI');

-- 2.2
IF NOT EXISTS (SELECT 1 FROM academic.Courses WHERE Code = 'DSAI-101')
BEGIN
    INSERT INTO academic.Courses
        (DepartmentId, Code, Title, CreditHours, PassingScore,
         IsActive, CreatedAtUtc, Price)
    VALUES
        (@DSAIDepartmentId, 'DSAI-101', N'Introduction to Data Analysis',
         3, 60, 1, SYSUTCDATETIME(), 1250);
END;

-- 2.3
IF NOT EXISTS (SELECT 1 FROM delivery.AcademicTerms WHERE TermCode = 'SUM-2027')
BEGIN
    INSERT INTO delivery.AcademicTerms
        (AcademicYear, TermCode, Name, StartDate, EndDate,
         RegistrationStartDate, RegistrationEndDate, Status)
    VALUES
        (2027, 'SUM-2027', N'Summer 2027',
         '2027-06-15', '2027-08-31',
         '2027-05-01', '2027-06-10',
         1);
END;

-- 2.4
IF NOT EXISTS (SELECT 1 FROM communication.Announcements
               WHERE Title = N'Summer 2027 Registration')
BEGIN
    DECLARE @AdminUserId BIGINT =
        COALESCE(
            (SELECT MIN(ur.UserId)
             FROM [identity].UserRoles AS ur
             WHERE ur.RoleId = 2 AND ur.IsDeleted = 0),
            (SELECT MIN(u.Id) FROM [identity].Users AS u));

    INSERT INTO communication.Announcements
        (SectionId, Title, Body, PublishedAtUtc, ExpiresAtUtc,
         CreatedByUserId, CreatedAtUtc, UpdatedAtUtc, Status)
    VALUES
        (NULL,
         N'Summer 2027 Registration',
         N'Registration for Summer 2027 opens on 1 May 2027 and closes on 10 June 2027.',
         SYSUTCDATETIME(), '2027-06-10',
         @AdminUserId, SYSUTCDATETIME(), SYSUTCDATETIME(),
         2);
END;

-- 2.5
IF NOT EXISTS (SELECT 1 FROM [identity].Roles WHERE Code = 'TA')
BEGIN
    INSERT INTO [identity].Roles (Code, Name, Description, IsSystem, IsDeleted)
    VALUES ('TA', N'Teaching Assistant',
            N'Supports the instructor with labs and grading.', 0, 0);
END;

SELECT Id, Code, Name, IsActive FROM academic.Departments WHERE Code = 'DSAI';
SELECT Id, Code, Title, CreditHours, PassingScore
FROM academic.Courses WHERE Code = 'DSAI-101';
SELECT Id, TermCode, Name, StartDate, EndDate, RegistrationStartDate,
       RegistrationEndDate, Status
FROM delivery.AcademicTerms WHERE TermCode = 'SUM-2027';
SELECT Id, Title, PublishedAtUtc, ExpiresAtUtc, Status
FROM communication.Announcements WHERE Title = N'Summer 2027 Registration';
SELECT Id, Code, Name, IsDeleted FROM [identity].Roles WHERE Code = 'TA';
