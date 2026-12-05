--2.1
insert into academic.Departments
values(
'DSAI',
'Data Science & Artificial Intelligence',
'AI models & Data Engineering',
1,
SYSUTCDATETIME(),
0
)


-- 2.2
INSERT INTO academic.Courses (DepartmentId, Code, Title, CreditHours, PassingScore,IsActive,CreatedAtUtc,Price)
VALUES (
    (SELECT Id FROM academic.Departments WHERE Code = N'DSAI'),
    N'DSAI-101', N'Introduction to Data Analysis', 3, 60,1,SYSUTCDATETIME(),1250
);

--2.3
INSERT INTO delivery.AcademicTerms
    (AcademicYear, TermCode, Name, StartDate, EndDate,
     RegistrationStartDate, RegistrationEndDate, Status)
VALUES
    (2027, 'SUM-2027', N'Summer 2027', '2027-06-15', '2027-08-31',
     '2027-05-01', '2027-06-10', 1);

--2.4
DECLARE @UserId BIGINT =
    (SELECT TOP (1) Id FROM [identity].Users WHERE IsDeleted = 0 ORDER BY Id);

INSERT INTO communication.Announcements
    (SectionId, Title, Body, PublishedAtUtc, CreatedByUserId,
     CreatedAtUtc, UpdatedAtUtc, Status)
VALUES
    (NULL, N'Summer 2027 Registration',
     N'Registration for Summer 2027 opens on 1 May.',
     SYSUTCDATETIME(), @UserId, SYSUTCDATETIME(), SYSUTCDATETIME(), 1);

-- 2.5
INSERT INTO [identity].Roles (Code, [Name], IsSystem, IsDeleted)
VALUES ('TA', N'Teaching Assistant', 0, 0);

