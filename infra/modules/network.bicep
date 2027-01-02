// Réseau hub-spoke :
// - Hub : sous-réseau Azure Bastion + GatewaySubnet réservé pour une future connexion hybride
// - Spoke : sous-réseau applicatif + sous-réseau dédié aux Private Endpoints
// - NSG en refus par défaut, peering bidirectionnel

@description('Région.')
param location string

@description('Préfixe des noms.')
param prefix string

@description('Étiquettes.')
param tags object

@description('Plage d\'adresses du hub.')
param hubAddressPrefix string = '10.0.0.0/16'

@description('Plage d\'adresses du spoke.')
param spokeAddressPrefix string = '10.1.0.0/16'

var bastionSubnetPrefix = cidrSubnet(hubAddressPrefix, 26, 4) // 10.0.1.0/26
var gatewaySubnetPrefix = cidrSubnet(hubAddressPrefix, 27, 16) // 10.0.2.0/27
var workloadSubnetPrefix = cidrSubnet(spokeAddressPrefix, 24, 1) // 10.1.1.0/24
var privateEndpointSubnetPrefix = cidrSubnet(spokeAddressPrefix, 24, 2) // 10.1.2.0/24

// NSG du sous-réseau applicatif : SSH uniquement depuis Bastion, Internet refusé explicitement.
resource nsgWorkload 'Microsoft.Network/networkSecurityGroups@2024-01-01' = {
  name: 'nsg-${prefix}-workload'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'Allow-SSH-From-Bastion'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: bastionSubnetPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: workloadSubnetPrefix
          destinationPortRange: '22'
        }
      }
      {
        name: 'Deny-Internet-Inbound'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

// NSG des Private Endpoints : seul le sous-réseau applicatif peut joindre le stockage en HTTPS.
resource nsgPrivateEndpoints 'Microsoft.Network/networkSecurityGroups@2024-01-01' = {
  name: 'nsg-${prefix}-privateendpoints'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'Allow-HTTPS-From-Workload'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: workloadSubnetPrefix
          sourcePortRange: '*'
          destinationAddressPrefix: privateEndpointSubnetPrefix
          destinationPortRange: '443'
        }
      }
      {
        name: 'Deny-All-Inbound'
        properties: {
          priority: 4000
          direction: 'Inbound'
          access: 'Deny'
          protocol: '*'
          sourceAddressPrefix: '*'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '*'
        }
      }
    ]
  }
}

resource hub 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: 'vnet-${prefix}-hub'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        hubAddressPrefix
      ]
    }
    subnets: [
      {
        name: 'AzureBastionSubnet'
        properties: {
          addressPrefix: bastionSubnetPrefix
        }
      }
      {
        name: 'GatewaySubnet'
        properties: {
          addressPrefix: gatewaySubnetPrefix
        }
      }
    ]
  }
}

resource spoke 'Microsoft.Network/virtualNetworks@2024-01-01' = {
  name: 'vnet-${prefix}-spoke'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        spokeAddressPrefix
      ]
    }
    subnets: [
      {
        name: 'snet-workload'
        properties: {
          addressPrefix: workloadSubnetPrefix
          networkSecurityGroup: {
            id: nsgWorkload.id
          }
        }
      }
      {
        name: 'snet-privateendpoints'
        properties: {
          addressPrefix: privateEndpointSubnetPrefix
          networkSecurityGroup: {
            id: nsgPrivateEndpoints.id
          }
          privateEndpointNetworkPolicies: 'Enabled' // applique le NSG aux Private Endpoints
        }
      }
    ]
  }
}

resource hubToSpoke 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-01-01' = {
  parent: hub
  name: 'peer-hub-to-spoke'
  properties: {
    remoteVirtualNetwork: {
      id: spoke.id
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
}

resource spokeToHub 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings@2024-01-01' = {
  parent: spoke
  name: 'peer-spoke-to-hub'
  properties: {
    remoteVirtualNetwork: {
      id: hub.id
    }
    allowVirtualNetworkAccess: true
    allowForwardedTraffic: true
  }
}

output hubVnetId string = hub.id
output spokeVnetId string = spoke.id
output bastionSubnetId string = '${hub.id}/subnets/AzureBastionSubnet'
output workloadSubnetId string = '${spoke.id}/subnets/snet-workload'
output privateEndpointSubnetId string = '${spoke.id}/subnets/snet-privateendpoints'
