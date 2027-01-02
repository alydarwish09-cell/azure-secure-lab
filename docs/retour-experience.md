# Retour d'expérience

Voici les problèmes que j'ai rencontrés lors du premier déploiement sur un abonnement Azure d'essai, et les solutions retenues.

| # | Symptôme | Cause | Solution |
| --- | --- | --- | --- |
| 1 | `SkuNotAvailable` en France Central | Tailles B (B2ats_v2, B2s) non proposées à l'abonnement dans cette région | Changement de région pour Sweden Central |
| 2 | `AllocationFailed` en Sweden Central | Taille proposée, mais plus de capacité physique au moment de la demande | Passage à `Standard_D2as_v5`, plus largement disponible |
| 3 | `InvalidParameter` sur `securityProfile.encryptionAtHost` | Propriété envoyée à `false` alors que la fonctionnalité n'est pas enregistrée sur l'abonnement | Propriété envoyée uniquement lorsqu'elle est activée (`union()` en Bicep) |
| 4 | `ScopeLocked` en supprimant la VM en échec | Verrou CanNotDelete sur le groupe de ressources, hérité par toutes les ressources | Suppression du verrou par son identifiant, puis de la VM ; le verrou est recréé au déploiement suivant |
| 5 | `ssh-keygen` introuvable sous Windows | Client OpenSSH de Windows absent | Le script utilise le `ssh-keygen` fourni avec Git pour Windows |
| 6 | Accents illisibles dans les messages PowerShell | Windows PowerShell 5.1 lit les scripts UTF-8 sans BOM comme de l'ANSI | Scripts PowerShell enregistrés en UTF-8 avec BOM |
| 7 | « Déploiement terminé » affiché malgré un échec | Code de retour d'Azure CLI non vérifié dans le script | Arrêt du script si `$LASTEXITCODE` est non nul |

## Enseignements

- **SkuNotAvailable** signifie qu'une taille n'est pas proposée à l'abonnement dans la région ; **AllocationFailed**, qu'elle l'est mais que la capacité manque au moment de la demande. Les petites tailles très demandées sont les premières concernées.
- Une VM en échec d'allocation reste créée en état « Échec » : elle doit être supprimée avant une nouvelle tentative.
- Pour une API Azure, une propriété **désactivée** n'équivaut pas à une propriété **absente**. Un paramètre optionnel doit pouvoir disparaître entièrement du template.
- Un verrou CanNotDelete s'applique à tous, propriétaires compris : il doit être pris en compte dans les procédures d'exploitation, ici le script de suppression.
- La région et la taille de VM étant des paramètres, chaque correction n'a demandé qu'une modification d'une ligne dans `infra/main.bicepparam`.
