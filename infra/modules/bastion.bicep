// Azure Bastion (SKU Basic) : accès SSH à la VM depuis le portail, sans IP publique sur la VM.
// Facturé à l'heure : à déployer le temps d'une démo, puis à supprimer.

@description('Région.')
param location string

@description('Préfixe des noms.')
param prefix string

@description('Étiquettes.')
param tags object

@description('Sous-réseau AzureBastionSubnet du hub.')
param bastionSubnetId string

resource publicIp 'Microsoft.Network/publicIPAddresses@2024-01-01' = {
  name: 'pip-bas-${prefix}'
  location: location
  tags: tags
  sku: {
    name: 'Standard'
  }
  properties: {
    publicIPAllocationMethod: 'Static'
  }
}

resource bastionHost 'Microsoft.Network/bastionHosts@2024-01-01' = {
  name: 'bas-${prefix}'
  location: location
  tags: tags
  sku: {
    name: 'Basic'
  }
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: {
            id: bastionSubnetId
          }
          publicIPAddress: {
            id: publicIp.id
          }
        }
      }
    ]
  }
}
