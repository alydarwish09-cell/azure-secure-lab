#!/usr/bin/env bash
# Supprime entièrement le lab : verrous, groupe de ressources et paramètre de diagnostic de l'abonnement.
# Usage : ./scripts/destroy.sh
set -euo pipefail

PREFIX="${PREFIX:-azlab}"
RG="rg-${PREFIX}"

if [[ "$(az group exists --name "${RG}")" != "true" ]]; then
  echo "Le groupe ${RG} n'existe pas : rien à supprimer."
else
  read -r -p "Supprimer définitivement ${RG} et tout son contenu ? (oui/non) " CONFIRM
  [[ "${CONFIRM}" == "oui" ]] || { echo "Annulé."; exit 0; }

  echo "Retrait des verrous..."
  for LOCK_ID in $(az lock list --resource-group "${RG}" --query "[].id" -o tsv); do
    az lock delete --ids "${LOCK_ID}"
  done

  echo "Suppression du groupe ${RG} (quelques minutes)..."
  az group delete --name "${RG}" --yes
fi

echo "Suppression de l'export du journal d'activité..."
az monitor diagnostic-settings subscription delete \
  --name "diag-activitylog-${PREFIX}" --yes 2>/dev/null || true

echo "Lab supprimé. Les coûts doivent s'arrêter sous 24 h (à vérifier dans Cost Management)."
