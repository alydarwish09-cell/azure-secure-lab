// Gouvernance du groupe de ressources :
// - Azure Policy : régions autorisées (deny) et héritage des étiquettes (modify)
// - Verrou de suppression (CanNotDelete)

@description('Région utilisée pour l\'identité managée des affectations de stratégie.')
param location string

@description('Préfixe des noms.')
param prefix string

@description('Régions autorisées.')
param allowedLocations array

@description('Étiquettes du groupe de ressources que les ressources doivent hériter.')
param inheritedTagNames array

@description('Poser un verrou CanNotDelete sur le groupe de ressources.')
param enableDeleteLock bool

// Identifiants des définitions et rôles intégrés
var allowedLocationsPolicyId = tenantResourceId('Microsoft.Authorization/policyDefinitions', 'e56962a6-4747-49cd-b67b-bf8b01975c4c')
var inheritTagPolicyId = tenantResourceId('Microsoft.Authorization/policyDefinitions', 'ea3f2387-9b95-492a-a190-fcdc54f7b070')
var tagContributorRoleId = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '4a9ae827-6dc8-4573-8ac7-8239d42aa03f')

resource allowedLocationsAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'pa-${prefix}-allowed-locations'
  properties: {
    displayName: 'Lab - Régions autorisées'
    description: 'Refuse toute ressource créée hors des régions autorisées pour le lab.'
    policyDefinitionId: allowedLocationsPolicyId
    parameters: {
      listOfAllowedLocations: {
        value: allowedLocations
      }
    }
    nonComplianceMessages: [
      {
        message: 'Région non autorisée pour ce lab.'
      }
    ]
  }
}

resource inheritTagAssignments 'Microsoft.Authorization/policyAssignments@2024-04-01' = [
  for tagName in inheritedTagNames: {
    name: 'pa-${prefix}-inherit-${tagName}'
    location: location
    identity: {
      type: 'SystemAssigned'
    }
    properties: {
      displayName: 'Lab - Hériter l\'étiquette « ${tagName} » du groupe de ressources'
      policyDefinitionId: inheritTagPolicyId
      parameters: {
        tagName: {
          value: tagName
        }
      }
    }
  }
]

// L'identité de chaque affectation « modify » a besoin du rôle Contributeur d'étiquettes
// pour les tâches de correction des ressources existantes.
resource tagContributorAssignments 'Microsoft.Authorization/roleAssignments@2022-04-01' = [
  for (tagName, i) in inheritedTagNames: {
    name: guid(resourceGroup().id, 'inherit-tag', tagName)
    properties: {
      roleDefinitionId: tagContributorRoleId
      principalId: inheritTagAssignments[i].identity.principalId
      principalType: 'ServicePrincipal'
    }
  }
]

resource deleteLock 'Microsoft.Authorization/locks@2020-05-01' = if (enableDeleteLock) {
  name: 'lock-${prefix}-nodelete'
  properties: {
    level: 'CanNotDelete'
    notes: 'Protège le lab contre une suppression accidentelle. Retiré par scripts/destroy.'
  }
}
