// Budget mensuel sur le groupe de ressources, avec alertes réelles et prévisionnelles.

@description('Préfixe des noms.')
param prefix string

@description('Montant mensuel du budget.')
param amount int

@description('Premier jour du mois de départ (AAAA-MM-01).')
param startDate string

@description('Destinataire des alertes.')
param contactEmail string

resource budget 'Microsoft.Consumption/budgets@2023-05-01' = {
  name: 'budget-${prefix}'
  properties: {
    category: 'Cost'
    amount: amount
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: startDate
    }
    notifications: {
      actual80: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 80
        thresholdType: 'Actual'
        contactEmails: [
          contactEmail
        ]
      }
      forecast100: {
        enabled: true
        operator: 'GreaterThanOrEqualTo'
        threshold: 100
        thresholdType: 'Forecasted'
        contactEmails: [
          contactEmail
        ]
      }
    }
  }
}
