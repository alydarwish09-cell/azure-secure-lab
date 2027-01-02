# Azure Secure Lab

[![Validate Bicep](../../actions/workflows/validate.yml/badge.svg)](../../actions/workflows/validate.yml)
![Bicep](https://img.shields.io/badge/IaC-Bicep-0078D4)
![Azure](https://img.shields.io/badge/Cloud-Microsoft%20Azure-0078D4)
![Licence](https://img.shields.io/badge/licence-MIT-green)

Environnement Azure **hub-spoke sécurisé**, entièrement déployé en **Infrastructure as Code (Bicep)** et conçu selon les principes **Zero Trust** : aucune exposition publique, accès par identité plutôt que par secret, gouvernance appliquée par Azure Policy et supervision centralisée.

Après chaque déploiement, un script vérifie automatiquement les contrôles de sécurité.

## Architecture

```mermaid
flowchart LR
  subgraph RG["rg-azlab · Azure Policy · verrou · budget"]
    subgraph HUB["vnet-azlab-hub · 10.0.0.0/16"]
      BAS["Azure Bastion<br/>(optionnel)"]
      GW["GatewaySubnet<br/>(réservé hybride)"]
    end
    subgraph SPOKE["vnet-azlab-spoke · 10.1.0.0/16"]
      VM["VM Ubuntu 24.04<br/>sans IP publique<br/>Trusted Launch"]
      PE["Private Endpoint"]
    end
    ST[("Stockage<br/>accès public désactivé<br/>clés désactivées")]
    DNS["Zone DNS privée<br/>privatelink.blob"]
    LAW["Log Analytics"]
    AG["Alertes e-mail"]
  end
  HUB <-->|peering| SPOKE
  BAS -->|SSH| VM
  VM -->|"HTTPS + identité managée"| PE --> ST
  DNS -.-> VM
  ST -.->|journaux d'audit| LAW
  VM -.->|alerte CPU| AG
```

Les choix d'architecture sont détaillés dans [docs/architecture.md](docs/architecture.md).

## Démonstration

**Les 8 contrôles de sécurité validés automatiquement :**

![Tests de sécurité](docs/images/test_securite.png)

**Les ressources déployées :**

![Groupe de ressources](docs/images/resource-group_portail.png)

| VM sans IP publique | Stockage accessible uniquement en privé |
| --- | --- |
| ![VM](docs/images/vm_no-public-ip.png) | ![Stockage](docs/images/mise_en_reseau_comptestockage.png) |

| Conformité Azure Policy | Requête KQL dans Log Analytics |
| --- | --- |
| ![Policy](docs/images/azure_policy_conformité.png) |

## Contrôles de sécurité mis en œuvre

| Domaine | Contrôle | Principe |
| --- | --- | --- |
| Réseau | Topologie hub-spoke avec peering, NSG en refus par défaut | Segmentation |
| Réseau | VM sans IP publique, SSH autorisé uniquement depuis Azure Bastion | Réduction de la surface d'attaque |
| Réseau | Stockage joignable uniquement par Private Endpoint, NSG appliqué au Private Endpoint | Pas d'exposition Internet |
| Identité | Identité managée de la VM avec le rôle Storage Blob Data Reader | Moindre privilège, zéro secret |
| Identité | Clés partagées du stockage désactivées : authentification Microsoft Entra uniquement | Vérification explicite |
| Calcul | Trusted Launch (Secure Boot, vTPM), clé SSH uniquement, évaluation automatique des correctifs | Durcissement |
| Données | TLS 1.2 minimum, double chiffrement au repos, suppression réversible, versioning | Protection des données |
| Gouvernance | Azure Policy : régions autorisées (deny), héritage des étiquettes (modify) | Conformité automatisée |
| Gouvernance | Verrou CanNotDelete, budget mensuel avec alertes | Protection et maîtrise des coûts |
| Supervision | Journal d'activité et journaux d'audit du stockage dans Log Analytics, alerte CPU | Détection |

## Structure du dépôt

```text
.
├── infra/
│   ├── main.bicep              # Point d'entrée (scope abonnement)
│   ├── main.bicepparam         # Paramètres (valeurs personnelles lues dans l'environnement)
│   └── modules/
│       ├── governance.bicep    # Azure Policy, verrou
│       ├── budget.bicep        # Budget et alertes de coût
│       ├── monitoring.bicep    # Log Analytics, groupe d'actions
│       ├── network.bicep       # Hub-spoke, NSG, peering
│       ├── vm.bicep            # VM durcie, arrêt automatique, alerte CPU
│       ├── storage.bicep       # Stockage privé, Private Endpoint, DNS privé, RBAC
│       └── bastion.bicep       # Azure Bastion (optionnel)
├── scripts/
│   ├── deploy.sh / deploy.ps1  # Aperçu (what-if) puis déploiement
│   ├── test-security.sh        # Vérification automatique des contrôles
│   └── destroy.sh / destroy.ps1
├── docs/
│   ├── architecture.md         # Choix d'architecture
│   ├── tests-securite.md       # Tests et requêtes KQL
│   ├── retour-experience.md    # Problèmes rencontrés et solutions
│   └── images/
└── .github/workflows/validate.yml  # CI : build et lint Bicep, ShellCheck
```

## Démarrage rapide

**Prérequis :** un abonnement Azure, [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) et Bash (Linux, macOS, WSL, Git Bash ou Azure Cloud Shell). Le déploiement fonctionne aussi depuis PowerShell.

```bash
az login
cp .env.example .env              # adresse e-mail des alertes
./scripts/deploy.sh what-if       # aperçu des changements, sans rien créer
./scripts/deploy.sh               # déploiement (environ 10 minutes)
./scripts/test-security.sh        # vérification des contrôles
./scripts/destroy.sh              # suppression complète
```

Depuis PowerShell : `./scripts/deploy.ps1 -Mode what-if`, `./scripts/deploy.ps1`, puis `./scripts/destroy.ps1`.

La région (`swedencentral`) et la taille de VM se règlent dans `infra/main.bicepparam`. Pour une démonstration avec accès SSH depuis le portail, passer `deployBastion` à `true`.

## Vérification

`scripts/test-security.sh` contrôle notamment :

- l'absence d'IP publique sur la VM ;
- le refus d'accès au stockage depuis Internet ;
- la résolution DNS privée du stockage depuis la VM ;
- l'accès au stockage par identité managée, sans clé ;
- le refus par Azure Policy d'une ressource créée hors région autorisée ;
- l'héritage des étiquettes et la présence du verrou.

Le détail des tests et les résultats attendus figurent dans [docs/tests-securite.md](docs/tests-securite.md).

## Coûts

Le lab est conçu pour un coût minimal : arrêt automatique de la VM à 19 h, ingestion Log Analytics plafonnée à 1 Go par jour, Bastion désactivé par défaut et budget avec alertes. Le lab est supprimé après chaque session avec `./scripts/destroy.sh`, puis redéployé en une dizaine de minutes au besoin.

## Problèmes rencontrés

Indisponibilité des tailles de VM, paramètre d'API refusé, verrou bloquant une suppression : les problèmes rencontrés pendant la mise au point et leurs solutions sont décrits dans [docs/retour-experience.md](docs/retour-experience.md).

## Pistes d'évolution

- Sauvegarde de la VM avec un coffre Recovery Services
- Microsoft Defender for Cloud (plans Servers et Storage) et Microsoft Sentinel
- Déploiement continu depuis GitHub Actions avec fédération d'identité OIDC
- Pare-feu Azure dans le hub et routes définies par l'utilisateur

## 

**Aly Darwish** — Ingénieur Cloud Azure & Sécurité 
