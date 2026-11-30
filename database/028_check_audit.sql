/*
  028_check_audit.sql
  Checks the SQL Server audit (lot 16b, created by 026) in the database named in DbName. It plays 11
  acts that the audit must record, then reads the audit files and looks for each of them by the text of
  its statement:
    1 to 4  direct acts of the administrator on the journal: an UPDATE on each of the three tables
            and a DELETE. WHERE 1 = 0: no row can change.
    5 to 7  a change of users and rights on a test user created for the check: CREATE USER, GRANT, REVOKE.
    8, 9    a change of structure: a test table created, then dropped.
    10, 11  an UPDATE and a DELETE refused to the API account (EXECUTE AS USER), which must be recorded
            as refused (succeeded 0), under the account traceability_api.
  Their results are recorded in docs/verification.md, section 30.

  - Run it connected as a sysadmin (sa), after 001, 002, 004, 005, 011, 017, 024 and 026 with the same DbName.
  - AuditPath must be the same folder as in 026.
  - RemoveAudit = NO (default): the audit stays. RemoveAudit = YES: once the results are read, the audit
    objects of 026 are dropped (the CI does this so that the tests that follow do not fill the audit).
    026 recreates them.
  - Nothing stays in the journal: every act of the journal uses WHERE 1 = 0. The test user and the test
    table are dropped by the script itself.
  - Run in SSMS in SQLCMD mode (menu Query > SQLCMD Mode), or with sqlcmd -b. At the end, the verdict
    raises an error (RAISERROR, severity 16) if an act is not found, so that a run with sqlcmd -b fails (CI).
  - Contains no TRUNCATE. DELETE only appears with WHERE 1 = 0. DROP only appears for the test user and
    the test table that the script creates, and, when RemoveAudit is YES, for the audit objects of 026.
*/

:setvar DbName TraceabilityTest
:setvar AuditPath /var/opt/mssql/log/
:setvar RemoveAudit NO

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

-- Safety 2: the acts need a sysadmin.
IF IS_SRVROLEMEMBER(N'sysadmin') <> 1
BEGIN
    RAISERROR(N'Connect as a sysadmin to run this script. Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- Safety 3: 024 must have been run (the refused act plays the user traceability_api).
IF DATABASE_PRINCIPAL_ID(N'traceability_api') IS NULL
   OR IS_ROLEMEMBER(N'trace_api', N'traceability_api') <> 1
BEGIN
    RAISERROR(N'The user traceability_api is missing or is not in the role trace_api. Run 024 first. Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- Safety 4: 026 must have been run for this database.
IF NOT EXISTS (SELECT 1 FROM sys.dm_server_audit_status WHERE name = N'TraceabilityAudit' AND status_desc = N'STARTED')
   OR NOT EXISTS (SELECT 1 FROM sys.database_audit_specifications
                  WHERE name = N'TraceabilityDatabaseAuditSpec' AND is_state_enabled = 1)
BEGIN
    RAISERROR(N'The audit is not started in $(DbName). Run 026 first. Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- Safety 5: RemoveAudit is YES or NO.
IF N'$(RemoveAudit)' NOT IN (N'YES', N'NO')
BEGIN
    RAISERROR(N'RemoveAudit must be YES or NO. Nothing was done.', 16, 1);
    SET NOEXEC ON;
END;
GO

SET NOCOUNT ON;

-- Leftovers of an earlier run that stopped halfway (the test user and the test table only).
IF DATABASE_PRINCIPAL_ID(N'zx_audit_probe') IS NOT NULL DROP USER zx_audit_probe;
IF OBJECT_ID(N'trace.ZX_AuditProbe', N'U') IS NOT NULL DROP TABLE trace.ZX_AuditProbe;
GO

-- The start of the check (2 seconds of margin) and the login that plays the acts.
CREATE TABLE #ctx (started_at DATETIME2 NOT NULL, login_name NVARCHAR(128) NOT NULL);
INSERT #ctx (started_at, login_name) VALUES (DATEADD(SECOND, -2, SYSUTCDATETIME()), SUSER_SNAME());
GO

/* ===================== Acts 1 to 4: the administrator on the journal ===================== */
UPDATE trace.Movement SET QuantityKg = QuantityKg WHERE 1 = 0;
UPDATE trace.MovementCorrection SET QuantityKg = QuantityKg WHERE 1 = 0;
UPDATE trace.BatchCorrection SET ReasonCode = ReasonCode WHERE 1 = 0;
DELETE FROM trace.Movement WHERE 1 = 0;
GO

/* ===================== Acts 5 to 7: users and rights ===================== */
CREATE USER zx_audit_probe WITHOUT LOGIN;
GO
GRANT SELECT ON trace.Farm TO zx_audit_probe;
GO
REVOKE SELECT ON trace.Farm FROM zx_audit_probe;
GO
DROP USER zx_audit_probe;
GO

/* ===================== Acts 8 and 9: structure ===================== */
CREATE TABLE trace.ZX_AuditProbe (Id INT NOT NULL);
GO
DROP TABLE trace.ZX_AuditProbe;
GO

/* ===================== Acts 10 and 11: an UPDATE and a DELETE refused to the API account ===================== */
-- The UPDATE reads no column: with SET AuthorName = AuthorName it would be refused for the SELECT permission
-- (which the audit does not cover) and not for the UPDATE permission.
BEGIN TRY
    EXECUTE AS USER = N'traceability_api';
    UPDATE trace.Movement SET AuthorName = N'x' WHERE 1 = 0;
    REVERT;
END TRY
BEGIN CATCH
    REVERT;
END CATCH;
GO
BEGIN TRY
    EXECUTE AS USER = N'traceability_api';
    DELETE FROM trace.Movement WHERE 1 = 0;
    REVERT;
END TRY
BEGIN CATCH
    REVERT;
END CATCH;
GO

/* ===================== Wait for the last act, then read the audit ===================== */
-- The audit writes a little after the act (asynchronous): wait for the last act, 30 seconds at most.
DECLARE @tries INT = 0, @found INT = 0;
WHILE @found = 0 AND @tries < 30
BEGIN
    SELECT @found = COUNT(*)
    FROM sys.fn_get_audit_file('$(AuditPath)TraceabilityAudit*.sqlaudit', DEFAULT, DEFAULT) AS f
    WHERE f.event_time >= (SELECT started_at FROM #ctx)
      AND f.server_principal_name = N'traceability_api'
      AND f.statement LIKE N'%DELETE FROM trace.Movement WHERE 1 = 0%';
    IF @found = 0
    BEGIN
        SET @tries += 1;
        WAITFOR DELAY '00:00:01';
    END;
END;
GO

SELECT f.event_time, f.server_principal_name AS account, f.succeeded, f.object_name, f.statement
INTO #audit
FROM sys.fn_get_audit_file('$(AuditPath)TraceabilityAudit*.sqlaudit', DEFAULT, DEFAULT) AS f
WHERE f.event_time >= (SELECT started_at FROM #ctx);
GO

/* ===================== Results ===================== */
CREATE TABLE #expected
(
    check_no      INT,
    check_name    NVARCHAR(100),
    pattern       NVARCHAR(300),
    must_succeed  BIT,
    account_name  NVARCHAR(128) NULL   -- NULL: the account must be the login that plays the acts
);
INSERT #expected (check_no, check_name, pattern, must_succeed, account_name) VALUES
 (1,  N'UPDATE on Movement by the administrator',           N'%UPDATE trace.Movement SET QuantityKg = QuantityKg WHERE 1 = 0%',           1, NULL),
 (2,  N'UPDATE on MovementCorrection by the administrator', N'%UPDATE trace.MovementCorrection SET QuantityKg = QuantityKg WHERE 1 = 0%', 1, NULL),
 (3,  N'UPDATE on BatchCorrection by the administrator',    N'%UPDATE trace.BatchCorrection SET ReasonCode = ReasonCode WHERE 1 = 0%',    1, NULL),
 (4,  N'DELETE on Movement by the administrator',           N'%DELETE FROM trace.Movement WHERE 1 = 0%',                                  1, NULL),
 (5,  N'CREATE USER of the test user',                      N'%CREATE USER zx_audit_probe WITHOUT LOGIN%',                                1, NULL),
 (6,  N'GRANT to the test user',                            N'%GRANT SELECT ON trace.Farm TO zx_audit_probe%',                            1, NULL),
 (7,  N'REVOKE from the test user',                         N'%REVOKE SELECT ON trace.Farm FROM zx_audit_probe%',                         1, NULL),
 (8,  N'CREATE TABLE of the test table',                    N'%CREATE TABLE trace.ZX_AuditProbe%',                                        1, NULL),
 (9,  N'DROP TABLE of the test table',                      N'%DROP TABLE trace.ZX_AuditProbe%',                                          1, NULL),
 (10, N'UPDATE refused to the API account',                 N'%UPDATE trace.Movement SET AuthorName = N''x'' WHERE 1 = 0%',                0, N'traceability_api'),
 (11, N'DELETE refused to the API account',                 N'%DELETE FROM trace.Movement WHERE 1 = 0%',                                  0, N'traceability_api');

SELECT e.check_no, e.check_name,
       CASE WHEN EXISTS (SELECT 1 FROM #audit AS a CROSS JOIN #ctx AS c
                         WHERE a.statement LIKE e.pattern
                           AND a.succeeded = e.must_succeed
                           AND a.account = COALESCE(e.account_name, c.login_name))
            THEN N'Recorded as expected' ELSE N'ATTENTION: not found' END AS outcome
INTO #results
FROM #expected AS e;

SELECT check_no, check_name, outcome FROM #results ORDER BY check_no;

SELECT COUNT(*) AS checks_total,
       SUM(CASE WHEN outcome = N'Recorded as expected' THEN 1 ELSE 0 END) AS checks_ok
FROM #results;
GO

/* ===================== Remove the audit (RemoveAudit = YES only) ===================== */
IF N'$(RemoveAudit)' = N'YES'
BEGIN
    IF EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = N'TraceabilityDatabaseAuditSpec')
    BEGIN
        ALTER DATABASE AUDIT SPECIFICATION TraceabilityDatabaseAuditSpec WITH (STATE = OFF);
        DROP DATABASE AUDIT SPECIFICATION TraceabilityDatabaseAuditSpec;
    END;
    PRINT N'Database audit specification removed.';
END;
GO

USE master;
GO

IF N'$(RemoveAudit)' = N'YES'
BEGIN
    IF EXISTS (SELECT 1 FROM sys.server_audit_specifications WHERE name = N'TraceabilityServerAuditSpec')
    BEGIN
        ALTER SERVER AUDIT SPECIFICATION TraceabilityServerAuditSpec WITH (STATE = OFF);
        DROP SERVER AUDIT SPECIFICATION TraceabilityServerAuditSpec;
    END;
    IF EXISTS (SELECT 1 FROM sys.server_audits WHERE name = N'TraceabilityAudit')
    BEGIN
        ALTER SERVER AUDIT TraceabilityAudit WITH (STATE = OFF);
        DROP SERVER AUDIT TraceabilityAudit;
    END;
    PRINT N'Server audit specification and server audit removed.';
END;
GO

-- Verdict: raise an error when an act is not found, so that a run with sqlcmd -b fails.
DECLARE @verdict_total INT = (SELECT COUNT(*) FROM #results);
DECLARE @verdict_ok    INT = (SELECT COUNT(*) FROM #results WHERE outcome = N'Recorded as expected');
IF @verdict_total <> 11 OR @verdict_ok <> @verdict_total
    RAISERROR(N'028 verdict: FAILED (checks_total = %d, ok = %d).', 16, 1, @verdict_total, @verdict_ok);
GO

-- End of the safety locks set at the top of the script.
SET NOEXEC OFF;
GO
