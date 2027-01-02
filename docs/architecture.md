# Choix d'architecture

Ce document explique pourquoi chaque composant est configuré ainsi.

## Topologie hub-spoke

Le **hub** porte les services partagés : Azure Bastion pour l'administration et un `GatewaySubnet` réservé pour une future connexion VPN ou ExpressRoute. Le **spoke** porte la charge de travail. Les deux réseaux sont reliés par un peering bidirectionnel.

Cette séparation permet d'ajouter d'autres spokes (un par application ou par environnement) sans toucher aux services partagés, et de centraliser les contrôles dans le hub.

| Réseau | Plage | Sous-réseaux |
| --- | --- | --- |
| Hub | 10.0.0.0/16 | AzureBastionSubnet 10.0.1.0/26, GatewaySubnet 10.0.2.0/27 |
| Spoke | 10.1.0.0/16 | snet-workload 10.1.1.0/24, snet-privateendpoints 10.1.2.0/24 |

## Aucune exposition publique

- **La VM n'a pas d'IP publique.** L'administration passe par Azure Bastion, et le NSG n'autorise le SSH que depuis le sous-réseau Bastion.
- **Le stockage a l'accès réseau public désactivé.** Il n'est joignable que par son Private Endpoint, dans le spoke.
- **La zone DNS privée** `privatelink.blob.core.windows.net`, reliée aux deux réseaux, fait résoudre le nom public du stockage vers son IP privée. Les applications n'ont rien à modifier.
- **Les politiques réseau des Private Endpoints sont activées.** Le NSG du sous-réseau s'applique donc aussi au Private Endpoint : seul le sous-réseau applicatif peut joindre le stockage en HTTPS.

## L'identité plutôt que les secrets

- La VM dispose d'une **identité managée** avec le seul rôle **Storage Blob Data Reader** sur le compte de stockage.
- Les **clés partagées sont désactivées** : aucune clé ni jeton SAS ne donne accès aux données. Seule l'authentification Microsoft Entra fonctionne.
- La VM n'accepte que l'**authentification par clé SSH** ; les mots de passe sont désactivés.

## Correspondance avec Zero Trust

| Principe | Mise en œuvre |
| --- | --- |
| Vérifier explicitement | Authentification Entra obligatoire sur le stockage, clés partagées désactivées |
| Moindre privilège | Rôle de lecture seule pour la VM, SSH limité au sous-réseau Bastion |
| Présumer une compromission | Segmentation hub-spoke, NSG en refus par défaut, journaux d'audit centralisés |

## Gouvernance

- **Régions autorisées (deny)** : toute ressource créée hors de la liste est refusée.
- **Héritage des étiquettes (modify)** : chaque ressource reçoit les étiquettes du groupe de ressources, ce qui permet de ventiler les coûts. Les ressources créées implicitement, comme le disque OS, sont mises en conformité par une tâche de correction.
- **Verrou CanNotDelete** sur le groupe de ressources, retiré automatiquement par le script de suppression.
- **Budget mensuel** avec alerte à 80 % du réel et à 100 % du prévisionnel.

## Supervision

- Le **journal d'activité** de l'abonnement (catégories Administrative, Security, Policy, Alert, ServiceHealth) est envoyé vers Log Analytics.
- Les **journaux d'audit du stockage** y sont également envoyés : chaque lecture de blob est tracée avec l'identité appelante.
- Une **alerte CPU** prévient par e-mail lorsque la VM dépasse 80 % pendant 5 minutes.
- L'ingestion est **plafonnée à 1 Go par jour** pour maîtriser les coûts.

## Limites

- Bastion Basic est facturé à l'heure : il est désactivé par défaut.
- Pas de pare-feu centralisé dans le hub : le trafic sortant de la VM n'est pas filtré.
- Pas de sauvegarde de la VM dans cette version (voir les pistes d'évolution du README).
