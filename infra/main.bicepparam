using 'main.bicep'

// Les valeurs personnelles sont lues dans des variables d'environnement :
// rien de personnel n'est commité dans le dépôt (voir .env.example).
param alertEmail = readEnvironmentVariable('LAB_ALERT_EMAIL', '')
param adminSshPublicKey = readEnvironmentVariable('LAB_SSH_PUBLIC_KEY', '')

param location = 'swedencentral'
param prefix = 'azlab'
param vmSize = 'Standard_D2as_v5' // les tailles B étaient indisponibles sur l'abonnement de test (voir docs/retour-experience.md)

// Garde-fous de coût
param deployBastion = false
param deployBudget = true
param budgetAmount = 10

param enableDeleteLock = true
param enableEncryptionAtHost = false
