<#
.SYNOPSIS
  Supprime entièrement le lab (équivalent PowerShell de destroy.sh).
#>
param([string]$Prefix = 'azlab')
$ErrorActionPreference = 'Stop'
$rg = "rg-$Prefix"

if ((az group exists --name $rg) -eq 'true') {
    $confirm = Read-Host "Supprimer définitivement $rg et tout son contenu ? (oui/non)"
    if ($confirm -ne 'oui') { Write-Host 'Annulé.'; return }

    Write-Host 'Retrait des verrous...'
    az lock list --resource-group $rg --query '[].id' -o tsv | ForEach-Object {
        if ($_) { az lock delete --ids $_ }
    }

    Write-Host "Suppression du groupe $rg (quelques minutes)..."
    az group delete --name $rg --yes
} else {
    Write-Host "Le groupe $rg n'existe pas : rien à supprimer."
}

Write-Host "Suppression de l'export du journal d'activité..."
az monitor diagnostic-settings subscription delete --name "diag-activitylog-$Prefix" --yes 2>$null

Write-Host 'Lab supprimé. Les coûts doivent s''arrêter sous 24 h (à vérifier dans Cost Management).'
