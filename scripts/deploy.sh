#!/usr/bin/env bash
# Déploie le lab au niveau de l'abonnement.
# Usage : ./scripts/deploy.sh [what-if|deploy]   (défaut : deploy)
set -euo pipefail

MODE="${1:-deploy}"
LOCATION="${LOCATION:-swedencentral}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEPLOYMENT_NAME="azlab-$(date +%Y%m%d-%H%M%S)"

# Variables personnelles : chargées depuis .env si présent (jamais commité).
if [[ -f "${ROOT}/.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${ROOT}/.env"
  set +a
fi

: "${LAB_ALERT_EMAIL:?LAB_ALERT_EMAIL doit être défini (voir .env.example)}"

# Clé SSH : générée une fois si absente.
if [[ -z "${LAB_SSH_PUBLIC_KEY:-}" ]]; then
  KEY_FILE="${HOME}/.ssh/azlab"
  if [[ ! -f "${KEY_FILE}.pub" ]]; then
    echo "Génération d'une clé SSH ed25519 dans ${KEY_FILE}"
    ssh-keygen -t ed25519 -f "${KEY_FILE}" -N "" -C "azlab" >/dev/null
  fi
  LAB_SSH_PUBLIC_KEY="$(cat "${KEY_FILE}.pub")"
fi
export LAB_ALERT_EMAIL LAB_SSH_PUBLIC_KEY

echo "Abonnement cible :"
az account show --query "{nom:name, id:id}" -o table

case "${MODE}" in
  what-if)
    az deployment sub what-if \
      --name "${DEPLOYMENT_NAME}" \
      --location "${LOCATION}" \
      --parameters "${ROOT}/infra/main.bicepparam"
    ;;
  deploy)
    az deployment sub create \
      --name "${DEPLOYMENT_NAME}" \
      --location "${LOCATION}" \
      --parameters "${ROOT}/infra/main.bicepparam" \
      --query "properties.outputs" -o jsonc
    echo "Déploiement terminé. Vérification des contrôles : ./scripts/test-security.sh"
    ;;
  *)
    echo "Usage : $0 [what-if|deploy]" >&2
    exit 1
    ;;
esac
