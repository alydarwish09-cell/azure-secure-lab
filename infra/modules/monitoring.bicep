// Supervision centralisée : espace Log Analytics (avec plafond journalier) et groupe d'actions.

@description('Région.')
param location string

@description('Préfixe des noms.')
param prefix string

@description('Suffixe unique.')
param suffix string

@description('Étiquettes.')
param tags object

@description('Destinataire des alertes.')
param alertEmail string

resource workspace 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${prefix}-${suffix}'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    workspaceCapping: {
      dailyQuotaGb: 1 // garde-fou de coût : ingestion plafonnée à 1 Go par jour
    }
  }
}

resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-${prefix}-ops'
  location: 'global'
  tags: tags
  properties: {
    groupShortName: 'labops'
    enabled: true
    emailReceivers: [
      {
        name: 'admin'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
  }
}

output workspaceId string = workspace.id
output workspaceName string = workspace.name
output actionGroupId string = actionGroup.id
