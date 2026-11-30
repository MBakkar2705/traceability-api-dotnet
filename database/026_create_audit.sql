/*
  026_create_audit.sql
  Creates the SQL Server audit of the project (lot 16b) in the database named in DbName:
    - a server audit, TraceabilityAudit, that writes to files (AuditPath);
    - a server audit specification: changes of the audit itself (AUDIT_CHANGE_GROUP) and changes of
      server rights and server roles;
    - a database audit specification: every INSERT, UPDATE and DELETE on the three tables of the
      journal (Movement, MovementCorrection, BatchCorrection), changes of users, rights, roles and
      objects in the database.
  The audit records what any account does, a sysadmin like sa included (docs/verification.md,
  section 30). Reading it: 027.

  - Run it connected as a sysadmin (sa, or your Windows account in SSMS).
  - AuditPath is a folder of the server that runs SQL Server, not of the machine of sqlcmd. The default
    is the folder of the SQL Server Linux container (Docker Compose stack, CI). On a Windows
    instance, give a Windows folder that exists and that SQL Server can write to.
  - Files are never deleted by the audit (MAX_ROLLOVER_FILES = UNLIMITED). Retention beyond the
    life of the container is a decision of the organisation (docs/adr/0021).
  - ON_FAILURE = CONTINUE: if the audit cannot write, the database keeps working.
  - Replayable: what exists is kept (it is not changed), what is missing is created.
  - Run 001, 002, 004, 005, 011 and 017 first, with the same DbName.
  - Run in SSMS in SQLCMD mode (menu Query > SQLCMD Mode), or with sqlcmd -b.
  - Contains no DROP, TRUNCATE or DELETE.
*/

:setvar DbName TraceabilityDev
:setvar AuditPath /var/opt/mssql/log/

USE $(DbName);
GO

-- Safety: if the connection is not on $(DbName) (wrong database, or SQLCMD mode is off),
-- nothing below is executed. It is turned off again at the end.
IF DB_NAME() <> N'$(DbName)'
BEGIN
    RAISERROR(N'Wrong database or SQLCMD mode is off. Expected $(DbName). Nothing was changed.', 16, 1);
    SET NOEXEC ON;
END;
GO

USE master;
GO

IF NOT EXISTS (SELECT 1 FROM sys.server_audits WHERE name = N'TraceabilityAudit')
BEGIN
    CREATE SERVER AUDIT TraceabilityAudit
        TO FILE (FILEPATH = '$(AuditPath)', MAXSIZE = 10 MB, MAX_ROLLOVER_FILES = UNLIMITED, RESERVE_DISK_SPACE = OFF)
        WITH (ON_FAILURE = CONTINUE);
    PRINT N'Server audit TraceabilityAudit created.';
END
ELSE
    PRINT N'Server audit TraceabilityAudit already exists. Nothing changed.';
GO

IF NOT EXISTS (SELECT 1 FROM sys.dm_server_audit_status WHERE name = N'TraceabilityAudit' AND status_desc = N'STARTED')
    ALTER SERVER AUDIT TraceabilityAudit WITH (STATE = ON);
GO

IF NOT EXISTS (SELECT 1 FROM sys.server_audit_specifications WHERE name = N'TraceabilityServerAuditSpec')
BEGIN
    CREATE SERVER AUDIT SPECIFICATION TraceabilityServerAuditSpec
        FOR SERVER AUDIT TraceabilityAudit
        ADD (AUDIT_CHANGE_GROUP),
        ADD (SERVER_ROLE_MEMBER_CHANGE_GROUP),
        ADD (SERVER_PERMISSION_CHANGE_GROUP)
        WITH (STATE = ON);
    PRINT N'Server audit specification TraceabilityServerAuditSpec created.';
END
ELSE
    PRINT N'Server audit specification TraceabilityServerAuditSpec already exists. Nothing changed.';
GO

USE $(DbName);
GO

IF NOT EXISTS (SELECT 1 FROM sys.database_audit_specifications WHERE name = N'TraceabilityDatabaseAuditSpec')
BEGIN
    CREATE DATABASE AUDIT SPECIFICATION TraceabilityDatabaseAuditSpec
        FOR SERVER AUDIT TraceabilityAudit
        ADD (INSERT, UPDATE, DELETE ON OBJECT::trace.Movement BY public),
        ADD (INSERT, UPDATE, DELETE ON OBJECT::trace.MovementCorrection BY public),
        ADD (INSERT, UPDATE, DELETE ON OBJECT::trace.BatchCorrection BY public),
        ADD (DATABASE_PRINCIPAL_CHANGE_GROUP),
        ADD (DATABASE_PERMISSION_CHANGE_GROUP),
        ADD (DATABASE_OBJECT_PERMISSION_CHANGE_GROUP),
        ADD (SCHEMA_OBJECT_PERMISSION_CHANGE_GROUP),
        ADD (DATABASE_ROLE_MEMBER_CHANGE_GROUP),
        ADD (SCHEMA_OBJECT_CHANGE_GROUP)
        WITH (STATE = ON);
    PRINT N'Database audit specification TraceabilityDatabaseAuditSpec created.';
END
ELSE
    PRINT N'Database audit specification TraceabilityDatabaseAuditSpec already exists. Nothing changed.';
GO

-- Check (read only): the audit and its file folder, then the two specifications.
SELECT a.name, a.on_failure_desc, s.status_desc, s.audit_file_path
FROM sys.server_audits AS a
LEFT JOIN sys.dm_server_audit_status AS s ON s.audit_id = a.audit_id
WHERE a.name = N'TraceabilityAudit';

SELECT name, is_state_enabled FROM sys.server_audit_specifications WHERE name = N'TraceabilityServerAuditSpec';
SELECT name, is_state_enabled FROM sys.database_audit_specifications WHERE name = N'TraceabilityDatabaseAuditSpec';
GO

-- End of the safety lock set at the top of the script.
SET NOEXEC OFF;
GO
