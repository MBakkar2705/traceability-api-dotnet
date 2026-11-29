/*
  023_create_api_login.sql
  Creates the SQL Server login of the API, traceability_api (lot 16a). A login belongs to the
  instance, not to a database: 024 then gives it its rights in a database.

  - Used by the Docker Compose stack (docker/db-init.sh) and by the CI, run with sqlcmd -b as sa.
    NOT meant for an instance in Windows authentication mode: the script refuses to run there,
    because a SQL login could not connect.
  - The password is read from the environment variable API_DB_PASSWORD (sqlcmd replaces
    $(API_DB_PASSWORD) with it): it is never written in this script or on a command line, and the
    script never prints it. It refuses to run if the variable is not set or if the password has
    fewer than 12 characters.
  - Replayable: if the login already exists, nothing changes (its password is not touched).
  - Contains no DROP, TRUNCATE or DELETE.
*/

USE master;
GO

-- Safety 1: SQL authentication must be on (otherwise the login would be useless).
IF SERVERPROPERTY('IsIntegratedSecurityOnly') = 1
BEGIN
    RAISERROR(N'SQL authentication is off on this instance (Windows authentication only). The login was not created.', 16, 1);
    SET NOEXEC ON;
END;
GO

-- Safety 2: a real password was given. A password that starts with a dollar sign is the sign of a
-- variable that sqlcmd did not replace.
DECLARE @password NVARCHAR(128) = N'$(API_DB_PASSWORD)';
IF LEN(@password) < 12 OR LEFT(@password, 1) = N'$'
BEGIN
    RAISERROR(N'API_DB_PASSWORD is not set or is shorter than 12 characters. The login was not created.', 16, 1);
    SET NOEXEC ON;
END;
GO

IF SUSER_ID(N'traceability_api') IS NULL
BEGIN
    CREATE LOGIN traceability_api
        WITH PASSWORD = N'$(API_DB_PASSWORD)', CHECK_POLICY = ON, DEFAULT_DATABASE = master;
    PRINT N'Login traceability_api created.';
END
ELSE
BEGIN
    PRINT N'Login traceability_api already exists. Nothing changed.';
END
GO

-- Check (read only): the login exists and is enabled.
SELECT name, type_desc, is_disabled
FROM sys.server_principals
WHERE name = N'traceability_api';
GO

-- End of the safety locks set above.
SET NOEXEC OFF;
GO
