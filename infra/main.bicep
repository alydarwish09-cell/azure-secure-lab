// =============================================================================
// Azure Secure Lab — point d'entrée
// Déploie un environnement hub-spoke sécurisé, au niveau de l'abonnement :
// groupe de ressources, gouvernance (Policy, verrou, budget), réseau, VM sans IP
// publique, stockage privé (Private Endpoint) et supervision centralisée.
// =============================================================================
targetScope = 'subscription'

// ----------------------------------------------------------------- Paramètres

@description('Région Azure du lab.')
param location string = 'swedencentral'

@description('Préfixe des noms de ressources : minuscules et chiffres uniquement.')
@minLength(2)
@maxLength(8)
param prefix string = 'azlab'

@description('Adresse e-mail qui reçoit les alertes (CPU de la VM, budget).')
@minLength(5)
param alertEmail string

@description('Clé publique SSH de l\'administrateur de la VM (ssh-ed25519 ou ssh-rsa).')
@minLength(80)
param adminSshPublicKey string

@description('Nom du compte administrateur de la VM.')
param adminUsername string = 'azureadmin'

@description('Taille de la VM (x64, compatible Trusted Launch).')
param vmSize string = 'Standard_D2as_v5'

@description('Régions autorisées par Azure Policy dans le groupe de ressources.')
param allowedLocations array = [
  location
]

@description('Déployer Azure Bastion (SKU Basic, payant à l\'heure). À activer seulement le temps d\'une démo.')
param deployBastion bool = false

@description('Créer un budget mensuel avec alertes sur le groupe de ressources.')
param deployBudget bool = true

@description('Montant mensuel du budget, dans la devise de l\'abonnement.')
@minValue(1)
param budgetAmount int = 10

@description('Premier jour du mois de départ du budget (AAAA-MM-01).')
param budgetStartDate string = '${utcNow('yyyy-MM')}-01'

@description('Poser un verrou CanNotDelete sur le groupe de ressources.')
param enableDeleteLock bool = true

@description('Chiffrement à l\'hôte de la VM. Nécessite d\'enregistrer la fonctionnalité EncryptionAtHost sur l\'abonnement.')
param enableEncryptionAtHost bool = false

@description('Étiquettes appliquées au groupe de ressources, puis héritées par les ressources via Azure Policy.')
param tags object = {
  project: 'azure-secure-lab'
  env: 'lab'
  managedBy: 'bicep'
}

// ------------------------------------------------------------------ Variables

var rgName = 'rg-${prefix}'
var suffix = take(uniqueString(subscription().subscriptionId, prefix, location), 5)

// -------------------------------------------------------- Groupe de ressources

resource rg 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: rgName
  location: location
  tags: tags
}

// ------------------------------------------------------------------- Modules

module governance 'modules/governance.bicep' = {
  scope: rg
  name: 'governance'
  params: {
    location: location
    prefix: prefix
    allowedLocations: allowedLocations
    inheritedTagNames: objectKeys(tags)
    enableDeleteLock: enableDeleteLock
  }
}

module budget 'modules/budget.bicep' = if (deployBudget) {
  scope: rg
  name: 'budget'
  params: {
    prefix: prefix
    amount: budgetAmount
    startDate: budgetStartDate
    contactEmail: alertEmail
  }
}

module monitoring 'modules/monitoring.bicep' = {
  scope: rg
  name: 'monitoring'
  params: {
    location: location
    prefix: prefix
    suffix: suffix
    tags: tags
    alertEmail: alertEmail
  }
}

module network 'modules/network.bicep' = {
  scope: rg
  name: 'network'
  params: {
    location: location
    prefix: prefix
    tags: tags
  }
}

module vm 'modules/vm.bicep' = {
  scope: rg
  name: 'vm'
  params: {
    location: location
    prefix: prefix
    tags: tags
    subnetId: network.outputs.workloadSubnetId
    adminUsername: adminUsername
    adminSshPublicKey: adminSshPublicKey
    vmSize: vmSize
    enableEncryptionAtHost: enableEncryptionAtHost
    actionGroupId: monitoring.outputs.actionGroupId
  }
}

module storage 'modules/storage.bicep' = {
  scope: rg
  name: 'storage'
  params: {
    location: location
    prefix: prefix
    suffix: suffix
    tags: tags
    privateEndpointSubnetId: network.outputs.privateEndpointSubnetId
    vnetIds: [
      network.outputs.hubVnetId
      network.outputs.spokeVnetId
    ]
    workspaceId: monitoring.outputs.workspaceId
    blobReaderPrincipalId: vm.outputs.principalId
  }
}

module bastion 'modules/bastion.bicep' = if (deployBastion) {
  scope: rg
  name: 'bastion'
  params: {
    location: location
    prefix: prefix
    tags: tags
    bastionSubnetId: network.outputs.bastionSubnetId
  }
}

// --------------------------------------- Journal d'activité vers Log Analytics

resource activityLog 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'diag-activitylog-${prefix}'
  properties: {
    workspaceId: monitoring.outputs.workspaceId
    logs: [
      for category in [
        'Administrative'
        'Security'
        'Policy'
        'Alert'
        'ServiceHealth'
      ]: {
        category: category
        enabled: true
      }
    ]
  }
}

// ------------------------------------------------------------------- Sorties

output resourceGroupName string = rg.name
output vmName string = vm.outputs.vmName
output storageAccountName string = storage.outputs.storageAccountName
output logAnalyticsWorkspaceName string = monitoring.outputs.workspaceName
output bastionDeployed bool = deployBastion
