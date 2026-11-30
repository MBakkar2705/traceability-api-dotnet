#!/bin/bash
# Lot 14 : construit la base de demonstration TraceabilityDev, puis charge les donnees de demo.
# Lance une seule fois par le conteneur db-init. Le mot de passe vient de SQLCMDPASSWORD.
# Pas de volume : "docker compose down" supprime la base, le "up" suivant la reconstruit.
# Lot 16b : l'audit SQL Server (026) est cree en dernier, apres les donnees de demonstration. Son fichier est dans le conteneur sql : "docker compose down" l'efface aussi.
set -euo pipefail

SQLCMD="/opt/mssql-tools18/bin/sqlcmd -C -S sql,1433 -U sa -b"

# Lot 16a : le compte de l'API (la connexion avec 023, ses droits avec 024). Les deux scripts sont
# rejouables. Le mot de passe est lu par sqlcmd dans la variable API_DB_PASSWORD, jamais sur une ligne de commande.
create_api_account() {
  for f in 023_create_api_login 024_create_api_user; do
    echo "=== $f.sql"
    $SQLCMD -i "/database/$f.sql"
  done
}

# Lot 16b : l'audit SQL Server (026) : audit de serveur vers un fichier du conteneur sql, avec ses specifications
# de serveur et de base. Rejouable : ce qui existe est garde. Lecture : 027.
create_audit() {
  echo "=== 026_create_audit.sql"
  $SQLCMD -i "/database/026_create_audit.sql"
}

# 002 n'est pas rejouable : si le schema existe deja, on ne refait rien.
schema=$($SQLCMD -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN OBJECT_ID(N'TraceabilityDev.trace.Farm', N'U') IS NULL THEN 0 ELSE 1 END")
if [ "$schema" = "1" ]; then
  farms=$($SQLCMD -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM TraceabilityDev.trace.Farm")
  if [ "$farms" -gt 0 ]; then
    echo "TraceabilityDev existe deja et contient des donnees : rien a faire."
    create_api_account
    create_audit
    exit 0
  fi
  echo "TraceabilityDev existe mais est incomplete. Lancer 'docker compose down' puis 'docker compose up'." >&2
  exit 1
fi

for f in 001_create_database 002_create_schema_and_tables 004_create_reference_procedures \
         005_create_batch_procedures 011_create_list_procedures 017_optimize_list_batches \
         022_demo_data; do
  echo "=== $f.sql"
  $SQLCMD -i "/database/$f.sql"
done
create_api_account
create_audit
echo "TraceabilityDev est prete."
