/*
  027_read_audit.sql
  Reads the files of the audit TraceabilityAudit (lot 16b, created by 026) and shows the most recent
  lines: when, which account, which action, on which object, accepted (1) or refused (0), and the
  statement. It only reads: it changes nothing, in the audit or elsewhere.

  - Run it connected as a sysadmin (sa, or your Windows account in SSMS). In the demonstration, sa
    reads the audit; the right a dedicated auditor account would need is not tried.
  - AuditPath must be the same folder as in 026.
  - LastRows is the number of lines shown, the most recent first.
  - Run in SSMS in SQLCMD mode (menu Query > SQLCMD Mode), or with sqlcmd.
  - Contains no DROP, TRUNCATE or DELETE.
*/

:setvar AuditPath /var/opt/mssql/log/
:setvar LastRows 100

USE master;
GO

SELECT TOP ($(LastRows))
       f.event_time,
       f.server_principal_name AS account,
       COALESCE(act.name COLLATE DATABASE_DEFAULT, f.action_id COLLATE DATABASE_DEFAULT) AS action,
       f.succeeded,
       f.database_name, f.schema_name, f.object_name,
       f.statement
FROM sys.fn_get_audit_file('$(AuditPath)TraceabilityAudit*.sqlaudit', DEFAULT, DEFAULT) AS f
OUTER APPLY (SELECT TOP (1) d.name FROM sys.dm_audit_actions AS d WHERE d.action_id = f.action_id COLLATE DATABASE_DEFAULT) AS act
ORDER BY f.event_time DESC, f.sequence_number DESC;
GO
