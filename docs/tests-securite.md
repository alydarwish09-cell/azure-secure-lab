# Tests de sécurité

Le script `./scripts/test-security.sh` est exécuté après chaque déploiement. Chaque test peut aussi être rejoué manuellement.

| # | Test | Résultat attendu | Preuve |
| --- | --- | --- | --- |
| 1 | IP publiques de la VM | Aucune | Page « Réseau » de la VM |
| 2 | Accès au stockage depuis Internet | HTTP 403 | Sortie du script |
| 3 | Résolution DNS du stockage depuis la VM | IP en 10.1.2.x | Sortie du script |
| 4 | Lecture du stockage par identité managée | HTTP 200 | Sortie du script |
| 5 | Clés partagées du stockage | Désactivées | Page « Configuration » du compte de stockage |
| 6 | Création d'une ressource hors région autorisée | Refusée par Azure Policy | Message RequestDisallowedByPolicy |
| 7 | Étiquettes des ressources | Toutes étiquetées | Conformité Azure Policy |
| 8 | Verrou du groupe de ressources | CanNotDelete présent | Page « Verrous » du groupe |

## Rejouer un test manuellement

**Test 2, accès depuis Internet :**

```bash
SA=$(az storage account list -g rg-azlab --query "[0].name" -o tsv)
curl -i "https://${SA}.blob.core.windows.net/lab-data?restype=container&comp=list"
# HTTP/1.1 403 : l'accès réseau public est désactivé
```

**Test 3, résolution privée depuis la VM (Run Command, sans SSH) :**

```bash
az vm run-command invoke -g rg-azlab -n vm-azlab-app01 \
  --command-id RunShellScript --scripts "getent hosts ${SA}.blob.core.windows.net"
```

**Test 6, refus par Azure Policy :**

```bash
az network nsg create -g rg-azlab -n nsg-test -l westeurope
# (RequestDisallowedByPolicy) Région non autorisée pour ce lab.
```

## Requêtes KQL dans Log Analytics

Lectures de blobs, avec l'identité appelante :

```kusto
StorageBlobLogs
| where OperationName in ("GetBlob", "ListBlobs")
| project TimeGenerated, OperationName, StatusCode, CallerIpAddress, RequesterObjectId
| order by TimeGenerated desc
```

Opérations refusées par Azure Policy :

```kusto
AzureActivity
| where CategoryValue == "Policy" and ActivityStatusValue == "Failure"
| project TimeGenerated, Caller, OperationNameValue, Properties
| order by TimeGenerated desc
```
