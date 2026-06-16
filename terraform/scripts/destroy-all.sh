#!/usr/bin/env bash
set -euo pipefail

echo "Esto destruira TODA la infraestructura del laboratorio."
read -p "Continuar? (yes/no): " confirm
[[ "$confirm" == "yes" ]] || exit 0

cd "$(dirname "$0")/../environments/lab"
terraform destroy -auto-approve
