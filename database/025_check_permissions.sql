/*
  025_check_permissions.sql
  Checks the rights of the API (lot 16a) in the database named in DbName. It plays the user
  traceability_api (EXECUTE AS USER, created by 024) and tries 9 things: 2 that must be accepted
  (a read procedure, and a write procedure that adds a batch and its first movement to the journal)
  and 7 that must be refused (a direct SELECT and INSERT on a table, a direct UPDATE and DELETE on
  the tables of the journal, creating a table). Tests 1 to 9 are the scenarios 1 to 9 of
  docs/recette.md, group D01-DROITS.

  - Run it connected as a sysadmin (EXECUTE AS needs it): sa, or your Windows account in SSMS.
  - Run 001, 002, 004, 005, 011, 017 and 024 first, with the same DbName.
  - Nothing stays in the database: every try runs inside a transaction that is rolled back, and the
    refused UPDATE and DELETE use WHERE 1 = 0, so they could not change a row even if they were
    accepted. Only the counters of the IDENTITY columns move on (a few numbers are skipped).
  - Run in SSMS in SQLCMD mode (menu Query > SQLCMD Mode), or with sqlcmd -b. At the end, the verdict
    raises an error (RAISERROR, severity 16) if a test is not OK, so that a run with sqlcmd -b fails
    (CI).
  - Contains no DROP and no TRUNCATE. DELETE only appears in a try that must be refused, with
    WHERE 1 = 0.
*/

:setvar DbName TraceabilityTest

USE $(DbName);
GO

-- Safety 1: if the connection is not on $(DbName) (wrong database, or SQLCMD mode is off),
-- nothing below is executed. It is turned off again at the end.
IF DB_NAME() <> N'$(DbName)'
BEGIN
    RAISERROR(N'Wrong database or SQLCMD mode is off. Expected $(DbName). Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- Safety 2: 024 must have been run.
IF DATABASE_PRINCIPAL_ID(N'traceability_api') IS NULL
   OR IS_ROLEMEMBER(N'trace_api', N'traceability_api') <> 1
BEGIN
    RAISERROR(N'The user traceability_api is missing or is not in the role trace_api. Run 024 first. Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- Safety 3: EXECUTE AS needs a sysadmin.
IF IS_SRVROLEMEMBER(N'sysadmin') <> 1
BEGIN
    RAISERROR(N'Connect as a sysadmin to run this script (it plays another user). Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

SET NOCOUNT ON;

DECLARE @results TABLE
(
    test_no   INT IDENTITY(1,1),
    test_name NVARCHAR(200),
    expected  NVARCHAR(60),
    outcome   NVARCHAR(200),
    detail    NVARCHAR(400)
);

/* ===================== Tests 1 and 2: what must be accepted ===================== */

-- Test 1: a read procedure.
BEGIN TRY
    EXECUTE AS USER = N'traceability_api';
    EXEC trace.ListFarms @PageNumber = 1, @PageSize = 1
        WITH RESULT SETS ((Code NVARCHAR(20), Name NVARCHAR(100), Region NVARCHAR(100)), (TotalCount INT));
    REVERT;
    INSERT @results (test_name, expected, outcome, detail)
    VALUES (N'Read procedure (ListFarms)', N'(accepted)', N'Accepted as expected',
            N'Two result sets returned.');
END TRY
BEGIN CATCH
    IF USER_NAME() = N'traceability_api' REVERT;
    INSERT @results (test_name, expected, outcome, detail)
    VALUES (N'Read procedure (ListFarms)', N'(accepted)',
            CONCAT(N'ATTENTION: refused, error ', ERROR_NUMBER()), LEFT(ERROR_MESSAGE(), 400));
END CATCH;

-- Test 2: write procedures. A farm, a station and its capability, then a batch with its first movement
-- in the journal. The user has no INSERT right on any table: the procedures write with the rights of
-- their owner. The administrator checks the journal row, then everything is rolled back.
DECLARE @farmOut    TABLE (FarmId INT, Code NVARCHAR(20), Name NVARCHAR(100), Region NVARCHAR(100));
DECLARE @stationOut TABLE (StationId INT, Code NVARCHAR(20), Name NVARCHAR(100));
DECLARE @journal_rows INT = -1;
DECLARE @harvest DATE = DATEADD(DAY, -2, CAST(SYSUTCDATETIME() AS DATE));
DECLARE @received DATETIME2 = DATEADD(HOUR, -1, SYSUTCDATETIME());

BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = N'traceability_api';
    INSERT @farmOut EXEC trace.CreateFarm @Code = N'ZX-D01-F', @Name = N'Check 025', @Region = N'Check';
    INSERT @stationOut EXEC trace.CreateStation @Code = N'ZX-D01-S', @Name = N'Check 025';
    EXEC trace.AddStationCapability @StationCode = N'ZX-D01-S', @MovementType = N'RECEPTION';
    EXEC trace.CreateBatch @BatchCode = N'ZX-D01-B', @FarmCode = N'ZX-D01-F', @Variety = N'Check',
         @HarvestDate = @harvest, @QuantityKg = 10, @StationCode = N'ZX-D01-S',
         @OccurredAt = @received, @AuthorId = N'check-025', @AuthorName = N'check-025';
    REVERT;

    -- Back as the administrator: was the movement written in the journal?
    SELECT @journal_rows = COUNT(*)
    FROM trace.Movement AS m
    JOIN trace.Batch AS b ON b.BatchId = m.BatchId
    WHERE b.BatchCode = N'ZX-D01-B';

    ROLLBACK TRANSACTION;

    INSERT @results (test_name, expected, outcome, detail)
    VALUES (N'Write procedures (farm, station, batch and its first movement)', N'(accepted)',
            CASE WHEN @journal_rows = 1 THEN N'Accepted as expected'
                 ELSE N'ATTENTION: accepted but the journal row is missing' END,
            CONCAT(N'Journal rows found for the new batch: ', @journal_rows, N' (rolled back).'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'traceability_api' REVERT;
    INSERT @results (test_name, expected, outcome, detail)
    VALUES (N'Write procedures (farm, station, batch and its first movement)', N'(accepted)',
            CONCAT(N'ATTENTION: refused, error ', ERROR_NUMBER()), LEFT(ERROR_MESSAGE(), 400));
END CATCH;

/* ===================== Tests 3 to 9: what must be refused ===================== */
-- Each statement is tried by the user inside a transaction that is rolled back. A refusal is a
-- permission error: 229 (right denied on an object), 262 or 2760 (creating an object). Any other
-- error number is marked ATTENTION, with its number, so that nothing is taken for granted.
DECLARE @refusals TABLE (n INT IDENTITY(1,1), test_name NVARCHAR(200), sql_text NVARCHAR(400));
INSERT @refusals (test_name, sql_text) VALUES
    (N'Direct SELECT on trace.Farm',
     N'SELECT TOP (1) FarmId FROM trace.Farm;'),
    (N'Direct INSERT into trace.Farm',
     N'INSERT trace.Farm (Code, Name, Region) VALUES (N''ZX-D01-X'', N''Check 025'', N''Check'');'),
    (N'Direct UPDATE on trace.Movement',
     N'UPDATE trace.Movement SET QuantityKg = 1 WHERE 1 = 0;'),
    (N'Direct DELETE on trace.Movement',
     N'DELETE FROM trace.Movement WHERE 1 = 0;'),
    (N'Direct UPDATE on trace.MovementCorrection',
     N'UPDATE trace.MovementCorrection SET ReasonComment = N''x'' WHERE 1 = 0;'),
    (N'Direct DELETE on trace.BatchCorrection',
     N'DELETE FROM trace.BatchCorrection WHERE 1 = 0;'),
    (N'Creating a table in the database',
     N'CREATE TABLE trace.ZX_D01_Probe (x INT);');

DECLARE @i INT = 1;
DECLARE @count INT = (SELECT COUNT(*) FROM @refusals);
DECLARE @name NVARCHAR(200), @sql NVARCHAR(400), @err INT, @msg NVARCHAR(400);

WHILE @i <= @count
BEGIN
    SELECT @name = test_name, @sql = sql_text FROM @refusals WHERE n = @i;
    SET @err = NULL;
    SET @msg = NULL;

    BEGIN TRY
        BEGIN TRANSACTION;
        EXECUTE AS USER = N'traceability_api';
        EXEC sys.sp_executesql @sql;
        REVERT;
    END TRY
    BEGIN CATCH
        SET @err = ERROR_NUMBER();
        SET @msg = LEFT(ERROR_MESSAGE(), 300);
        -- Roll back first, then give the administrator rights back.
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        IF USER_NAME() = N'traceability_api' REVERT;
    END CATCH;

    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

    INSERT @results (test_name, expected, outcome, detail)
    VALUES (@name, N'(refused)',
            CASE WHEN @err IN (229, 262, 2760) THEN N'Refused as expected'
                 WHEN @err IS NULL THEN N'ATTENTION: accepted'
                 ELSE CONCAT(N'ATTENTION: refused with error ', @err) END,
            COALESCE(CONCAT(N'Error ', @err, N': ', @msg), N'No error.'));

    SET @i += 1;
END;

/* ===================== Results ===================== */

SELECT test_no, test_name, expected, outcome, detail
FROM @results
ORDER BY test_no;

SELECT COUNT(*) AS tests_total,
       SUM(CASE WHEN outcome IN (N'Refused as expected', N'Accepted as expected')
                THEN 1 ELSE 0 END) AS tests_ok
FROM @results;

-- Verdict: raise an error when a test is not OK, so that a run with sqlcmd -b fails.
DECLARE @verdict_total     INT = (SELECT COUNT(*) FROM @results);
DECLARE @verdict_attention INT = (SELECT COUNT(*) FROM @results WHERE outcome LIKE N'ATTENTION%');
DECLARE @verdict_ok        INT = (SELECT COUNT(*) FROM @results
                                  WHERE outcome IN (N'Refused as expected', N'Accepted as expected'));
IF @verdict_total <> 9 OR @verdict_attention > 0 OR @verdict_ok <> @verdict_total
    RAISERROR(N'025 verdict: FAILED (tests_total = %d, ok = %d, marked ATTENTION = %d).',
              16, 1, @verdict_total, @verdict_ok, @verdict_attention);
GO

-- End of the safety locks set at the top of the script.
SET NOEXEC OFF;
GO
