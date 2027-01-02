#!/usr/bin/env bash
# Vérifie automatiquement les contrôles de sécurité du lab et affiche un rapport.
# Usage : ./scripts/test-security.sh
set -uo pipefail

PREFIX="${PREFIX:-azlab}"
RG="rg-${PREFIX}"
PASS=0
FAIL=0

ok()   { echo "  [OK]    $1"; PASS=$((PASS + 1)); }
ko()   { echo "  [ECHEC] $1"; FAIL=$((FAIL + 1)); }
step() { echo; echo "== $1"; }

VM="$(az vm list -g "${RG}" --query "[0].name" -o tsv)"
SA="$(az storage account list -g "${RG}" --query "[0].name" -o tsv)"
BLOB_HOST="${SA}.blob.core.windows.net"
[[ -n "${VM}" && -n "${SA}" ]] || { echo "Lab introuvable dans ${RG}. Déployer le lab avant de lancer les tests."; exit 1; }

# La VM doit tourner pour les tests exécutés à l'intérieur (Run Command).
POWER="$(az vm get-instance-view -g "${RG}" -n "${VM}" --query "instanceView.statuses[?starts_with(code,'PowerState/')].code | [0]" -o tsv)"
if [[ "${POWER}" != "PowerState/running" ]]; then
  echo "Démarrage de ${VM}..."
  az vm start -g "${RG}" -n "${VM}" >/dev/null
fi

run_in_vm() {
  az vm run-command invoke -g "${RG}" -n "${VM}" --command-id RunShellScript \
    --scripts "$1" --query "value[0].message" -o tsv
}

step "1. La VM n'a aucune adresse IP publique"
PUBLIC_IPS="$(az vm list-ip-addresses -g "${RG}" -n "${VM}" --query "[0].virtualMachine.network.publicIpAddresses" -o tsv)"
if [[ -z "${PUBLIC_IPS}" ]]; then ok "Aucune IP publique sur ${VM}"; else ko "IP publique trouvée : ${PUBLIC_IPS}"; fi

step "2. Le stockage refuse l'accès depuis Internet"
CODE="$(curl -s -o /dev/null -w '%{http_code}' "https://${BLOB_HOST}/lab-data?restype=container&comp=list")"
if [[ "${CODE}" == "403" || "${CODE}" == "409" ]]; then ok "Accès public refusé (HTTP ${CODE})"; else ko "Réponse inattendue depuis Internet : HTTP ${CODE}"; fi

step "3. Depuis la VM, le nom du stockage se résout en IP privée (Private Endpoint)"
DNS_OUT="$(run_in_vm "getent hosts ${BLOB_HOST}")"
if grep -Eq '10\.1\.2\.[0-9]+' <<<"${DNS_OUT}"; then ok "Résolution privée : $(grep -Eo '10\.1\.2\.[0-9]+' <<<"${DNS_OUT}" | head -1)"; else ko "Résolution non privée : ${DNS_OUT}"; fi

step "4. La VM lit le stockage avec son identité managée, sans clé ni secret"
read -r -d '' MI_SCRIPT <<EOF
TOKEN=\$(curl -s -H Metadata:true 'http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=https%3A%2F%2Fstorage.azure.com%2F' | python3 -c 'import sys,json; print(json.load(sys.stdin)["access_token"])')
curl -s -o /dev/null -w 'HTTP_%{http_code}' -H "Authorization: Bearer \$TOKEN" -H 'x-ms-version: 2023-11-03' 'https://${BLOB_HOST}/lab-data?restype=container&comp=list'
EOF
MI_OUT="$(run_in_vm "${MI_SCRIPT}")"
if grep -q 'HTTP_200' <<<"${MI_OUT}"; then ok "Accès Entra ID via le réseau privé (HTTP 200)"; else ko "Accès refusé : ${MI_OUT} (le rôle peut mettre quelques minutes à se propager)"; fi

step "5. Les clés partagées du stockage sont désactivées"
SHARED_KEY="$(az storage account show -g "${RG}" -n "${SA}" --query allowSharedKeyAccess -o tsv)"
if [[ "${SHARED_KEY}" == "false" ]]; then ok "Authentification par clé désactivée"; else ko "allowSharedKeyAccess = ${SHARED_KEY}"; fi

step "6. Azure Policy refuse une ressource hors des régions autorisées"
POLICY_OUT="$(az network nsg create -g "${RG}" -n nsg-policy-test -l westeurope 2>&1)"
if grep -q "RequestDisallowedByPolicy" <<<"${POLICY_OUT}"; then
  ok "Création en westeurope refusée par la stratégie"
else
  ko "La création n'a pas été refusée (une stratégie peut mettre jusqu'à 30 min à s'appliquer)"
  az network nsg delete -g "${RG}" -n nsg-policy-test 2>/dev/null || true
fi

step "7. Les ressources héritent des étiquettes du groupe (Policy modify)"
UNTAGGED="$(az resource list -g "${RG}" --query "[?tags.project==null].name" -o tsv)"
if [[ -z "${UNTAGGED}" ]]; then
  ok "Toutes les ressources portent l'étiquette project"
else
  # Les ressources créées implicitement (ex. disque OS) peuvent échapper à l'évaluation à la création :
  # une tâche de correction Azure Policy les met en conformité.
  echo "  [INFO]  Sans étiquette : ${UNTAGGED//$'\n'/, }"
  echo "          Lancement des tâches de correction Azure Policy (relancer le test dans ~10 min)."
  for ASSIGNMENT in $(az policy assignment list -g "${RG}" --query "[?contains(name,'inherit')].name" -o tsv); do
    az policy remediation create -g "${RG}" -n "fix-${ASSIGNMENT}-$(date +%s)" \
      --policy-assignment "${ASSIGNMENT}" -o none || true
  done
fi

step "8. Un verrou protège le groupe de ressources"
LOCKS="$(az lock list -g "${RG}" --query "[?level=='CanNotDelete'] | length(@)" -o tsv)"
if [[ "${LOCKS}" -ge 1 ]]; then ok "Verrou CanNotDelete présent"; else ko "Aucun verrou CanNotDelete"; fi

echo
echo "Résultat : ${PASS} contrôle(s) réussi(s), ${FAIL} en échec."
[[ "${FAIL}" -eq 0 ]]
