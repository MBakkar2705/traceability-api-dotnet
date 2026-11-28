/*
  024_create_api_user.sql
  Gives the API its rights in the database named in DbName (lot 16a):
    - the role trace_api, which can only EXECUTE the stored procedures of the schema trace;
    - an explicit DENY of UPDATE and DELETE on the three tables of the journal (Movement,
      MovementCorrection, BatchCorrection), for that role;
    - the user traceability_api, member of that role.
  No other right is given: a direct SELECT, INSERT, UPDATE or DELETE on a table is refused.
  The stored procedures still write in the tables: they run with the rights of their owner (ownership
  chaining), so the caller does not need any right on the tables.

  - The user is linked to the login traceability_api when it exists (023: Docker Compose stack and
    CI). Otherwise it is created WITHOUT LOGIN: nobody can connect with it, it is only used to try the
    rights with EXECUTE AS (025, docs/recette.md group D01-DROITS), for example on a local instance.
    A user created WITHOUT LOGIN is not linked later: create the login first.
  - A sysadmin (like sa) is not limited by any of this: the rights protect against the API and against
    the other accounts, not against an administrator (docs/verification.md, section 29).
  - Replayable: what exists is kept, the rights are given again.
  - Run 001, 002, 004, 005, 011 and 017 first, with the same DbName (and 019 and 020 if the database
    is older, see their headers).
  - Run in SSMS in SQLCMD mode (menu Query > SQLCMD Mode), or with sqlcmd.
  - Contains no DROP, TRUNCATE or DELETE statement (DELETE only appears as a permission in the DENY).
*/

:setvar DbName TraceabilityDev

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

IF DATABASE_PRINCIPAL_ID(N'trace_api') IS NULL
    CREATE ROLE trace_api;
GO

IF DATABASE_PRINCIPAL_ID(N'traceability_api') IS NULL
BEGIN
    IF SUSER_ID(N'traceability_api') IS NOT NULL
        CREATE USER traceability_api FOR LOGIN traceability_api;
    ELSE
        CREATE USER traceability_api WITHOUT LOGIN;
END;
GO

IF IS_ROLEMEMBER(N'trace_api', N'traceability_api') <> 1
    ALTER ROLE trace_api ADD MEMBER traceability_api;
GO

-- The only right: run the stored procedures of the schema trace.
GRANT EXECUTE ON SCHEMA::trace TO trace_api;

-- The journal is never changed or erased by the API. The stored procedures only add rows to it.
DENY UPDATE, DELETE ON trace.Movement           TO trace_api;
DENY UPDATE, DELETE ON trace.MovementCorrection TO trace_api;
DENY UPDATE, DELETE ON trace.BatchCorrection    TO trace_api;
GO

-- Check (read only): the user (authentication_type_desc is INSTANCE when it is linked to a login,
-- NONE when it was created WITHOUT LOGIN) and its role.
SELECT u.name AS user_name, u.authentication_type_desc,
       IS_ROLEMEMBER(N'trace_api', u.name) AS in_role_trace_api
FROM sys.database_principals AS u
WHERE u.name = N'traceability_api';

-- Check (read only): the rights of the role.
SELECT p.state_desc, p.permission_name,
       CASE p.class WHEN 3 THEN N'SCHEMA::' + SCHEMA_NAME(p.major_id)
                    ELSE OBJECT_SCHEMA_NAME(p.major_id) + N'.' + OBJECT_NAME(p.major_id) END AS on_object
FROM sys.database_permissions AS p
WHERE p.grantee_principal_id = DATABASE_PRINCIPAL_ID(N'trace_api')
  AND p.permission_name <> N'CONNECT'
ORDER BY p.state_desc, on_object, p.permission_name;
GO

-- End of the safety lock set at the top of the script.
SET NOEXEC OFF;
GO
