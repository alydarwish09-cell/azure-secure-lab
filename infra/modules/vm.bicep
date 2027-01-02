// VM Linux durcie :
// - aucune IP publique, authentification par clé SSH uniquement
// - Trusted Launch (Secure Boot + vTPM), identité managée
// - arrêt automatique quotidien et alerte CPU

@description('Région.')
param location string

@description('Préfixe des noms.')
param prefix string

@description('Étiquettes.')
param tags object

@description('Sous-réseau de la VM.')
param subnetId string

@description('Nom du compte administrateur.')
param adminUsername string

@description('Clé publique SSH.')
param adminSshPublicKey string

@description('Taille de la VM.')
param vmSize string

@description('Chiffrement à l\'hôte.')
param enableEncryptionAtHost bool

@description('Groupe d\'actions des alertes.')
param actionGroupId string

@description('Heure de l\'arrêt automatique (HHmm).')
param autoShutdownTime string = '1900'

@description('Fuseau horaire de l\'arrêt automatique.')
param autoShutdownTimeZone string = 'Romance Standard Time'

var vmName = 'vm-${prefix}-app01'

resource nic 'Microsoft.Network/networkInterfaces@2024-01-01' = {
  name: 'nic-${vmName}'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: {
            id: subnetId
          }
          privateIPAllocationMethod: 'Dynamic'
        }
      }
    ]
  }
}

resource vm 'Microsoft.Compute/virtualMachines@2024-07-01' = {
  name: vmName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    hardwareProfile: {
      vmSize: vmSize
    }
    // La propriété encryptionAtHost n'est envoyée que si elle est activée :
    // Azure la refuse, même à false, quand la fonctionnalité n'est pas enregistrée sur l'abonnement.
    securityProfile: union(
      {
        securityType: 'TrustedLaunch'
        uefiSettings: {
          secureBootEnabled: true
          vTpmEnabled: true
        }
      },
      enableEncryptionAtHost ? { encryptionAtHost: true } : {}
    )
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: 'ubuntu-24_04-lts'
        sku: 'server'
        version: 'latest'
      }
      osDisk: {
        name: 'osdisk-${vmName}'
        createOption: 'FromImage'
        deleteOption: 'Delete'
        managedDisk: {
          storageAccountType: 'StandardSSD_LRS'
        }
      }
    }
    osProfile: {
      computerName: vmName
      adminUsername: adminUsername
      linuxConfiguration: {
        disablePasswordAuthentication: true
        ssh: {
          publicKeys: [
            {
              path: '/home/${adminUsername}/.ssh/authorized_keys'
              keyData: adminSshPublicKey
            }
          ]
        }
        patchSettings: {
          assessmentMode: 'AutomaticByPlatform' // évaluation des correctifs manquants
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nic.id
          properties: {
            deleteOption: 'Delete'
          }
        }
      ]
    }
    diagnosticsProfile: {
      bootDiagnostics: {
        enabled: true
      }
    }
  }
}

resource autoShutdown 'Microsoft.DevTestLab/schedules@2018-09-15' = {
  name: 'shutdown-computevm-${vmName}'
  location: location
  tags: tags
  properties: {
    status: 'Enabled'
    taskType: 'ComputeVmShutdownTask'
    dailyRecurrence: {
      time: autoShutdownTime
    }
    timeZoneId: autoShutdownTimeZone
    targetResourceId: vm.id
    notificationSettings: {
      status: 'Disabled'
    }
  }
}

resource cpuAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'alert-${vmName}-cpu'
  location: 'global'
  tags: tags
  properties: {
    description: 'CPU moyen supérieur à 80 % pendant 5 minutes.'
    severity: 2
    enabled: true
    scopes: [
      vm.id
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'cpu'
          criterionType: 'StaticThresholdCriterion'
          metricNamespace: 'Microsoft.Compute/virtualMachines'
          metricName: 'Percentage CPU'
          operator: 'GreaterThan'
          threshold: 80
          timeAggregation: 'Average'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroupId
      }
    ]
  }
}

output vmName string = vm.name
output principalId string = vm.identity.principalId
