# TD 8 · Analyser sa propre facture

**Durée** : 1 h 30 · **Coût** : 0 € · **Cours** : partie 9 (FinOps)

## Objectifs

- Lire la consommation de la semaine dans **Cost Management**.
- Relier les coûts aux ressources et aux décisions prises pendant les TD.
- Repérer les gaspillages et chiffrer des leviers d'optimisation.

!!! note "Si l'analyse des coûts est vide"
    Sur les offres sponsorisées comme Azure for Students, l'**analyse des coûts** peut être limitée (vue partielle, délai plus long). Si elle n'affiche rien, comparez le crédit restant noté au TD 0 avec celui d'aujourd'hui (**Abonnements › Azure for Students › Vue d'ensemble**), et appuyez-vous sur le recalcul de la partie 2.

## 1. Où est passé votre crédit ? (25 min)

Au portail : **votre groupe de ressources › Gestion des coûts › Analyse des coûts**.

1. Période : **depuis le début du module**. Affichage : **Coût quotidien**.
2. Regroupez par **Nom du service**, puis par **Ressource**, puis par la balise **td**.
3. Exportez la vue en CSV (bouton *Télécharger*).

!!! info "Délai"
    Les coûts apparaissent avec **8 à 24 heures** de retard. Les ressources du jour ne sont pas encore visibles. C'est pourquoi un budget ne peut pas vous prévenir en temps réel.

!!! question "Questions"
    1. Quel jour avez-vous le plus consommé ? Quel TD ?
    2. Quels sont les trois **services** les plus coûteux ? Vous y attendiez-vous ?
    3. Quelle part de vos coûts porte un tag `td` ? Pourquoi pas 100 % ? (Pensez aux ressources créées sans `--tags`, aux disques et IP créés automatiquement.)

??? success "Éléments de réponse"
    1. **Le jour et le TD les plus coûteux.** Ce sont souvent le TD 3 (VM Scale Set, NAT Gateway, Load Balancer) ou le TD 6 (deux VM, dont une plus grosse, et Log Analytics). Une ressource **oubliée** peut tout changer : une seule VM laissée allumée la nuit dépasse un TD entier.
    2. **Les trois services les plus coûteux.** En général : *Virtual Machines* (calcul), *Virtual Network* ou *Bandwidth* (IP publiques, NAT Gateway) et *Storage* (disques managés). Les IP publiques et les disques surprennent souvent : ils sont facturés à l'heure, même VM arrêtée.
    3. **La part taguée est inférieure à 100 %**, pour plusieurs raisons :
        - une ressource créée sans `--tags` ;
        - une ressource créée automatiquement qui n'hérite pas toujours du tag (disque de l'OS, ressources d'un groupe géré comme celui de Container Apps) ;
        - un coût sans ressource taguable : transfert de données, support, réseau partagé ;
        - le tag ajouté **après** les premières heures de consommation, qui ne s'applique pas rétroactivement.

        D'où l'intérêt d'une policy *Require a tag* ou *Inherit a tag from the resource group*.

## 2. Comprendre une ligne de facture (15 min)

Choisissez la ressource la plus chère et retrouvez dans le **journal d'activité** quand elle a été créée et supprimée :

```bash
source scripts/env.sh
az monitor activity-log list -g $RG --offset 7d \
  --query "[?contains(operationName.value,'write') || contains(operationName.value,'delete')].{heure:eventTimestamp, operation:operationName.value, ressource:resourceId}" \
  -o table | grep -i -E "natGateways|publicIPAddresses|virtualMachines|servers/databases" | head -n 30
```

!!! question "Question"
    Recalculez son coût : durée de vie × prix horaire (calculatrice ou API de tarification du TD 3). Retrouvez-vous le montant de Cost Management ?

??? success "Éléments de réponse"
    Exemple : une VM `F1als_v7` vivant 1 h 40 coûte 1,67 h × 0,065 € ≈ 0,11 €. Ajoutez son disque et son IP publique, facturés sur la même durée.

    Les écarts avec Cost Management sont normaux :

    - la facturation se fait à la **seconde** pour une VM, mais à l'**heure entamée** pour d'autres ressources ;
    - le prix affiché est en dollars et converti, et le crédit Azure for Students est en dollars ;
    - il manque les coûts annexes : disque, IP, transfert de données ;
    - les données du jour ne sont pas encore remontées.

## 3. Le budget et les alertes (10 min)

**Gestion des coûts › Budgets** : ouvrez le budget `budget-infal200` créé au TD 0. Si vous ne l'aviez pas créé, créez-le maintenant (TD 0, section 5).

!!! question "Questions"
    1. Quels sont le montant, la période et les seuils d'alerte ?
    2. Une alerte a-t-elle été envoyée cette semaine ? Pourquoi un budget Azure **ne suffit pas** à bloquer une dépense à temps ? Que faudrait-il ajouter pour arrêter automatiquement les VM au-delà d'un seuil ?
    3. Proposez une règle de budget pour une équipe de développement de 5 personnes (montant, seuils, destinataires, action automatique éventuelle).

??? success "Éléments de réponse"
    1. **Le budget du TD 0** : 10 €, mensuel, avec des alertes sur le coût réel à 50, 80 et 100 %.
    2. **Une alerte probablement pas envoyée.** Avec 1 à 2 € consommés dans la semaine, le seuil de 50 % (5 €) n'est en principe pas atteint. Un budget ne bloque pas, pour deux raisons :
        - il **alerte** sans arrêter aucune ressource ;
        - les coûts remontent avec **8 à 24 heures** de retard, donc l'alerte arrive après la dépense.

        Pour agir automatiquement, reliez le budget à un **groupe d'actions**, qui déclenche un runbook Azure Automation, une Logic App ou une Function. Ce code **désalloue** les VM du groupe, ou leur retire un tag. Pour prévenir plutôt que réagir, ajoutez l'**arrêt automatique** quotidien des VM et la policy `tailles-infal200`.
    3. **Une proposition pour une équipe de 5 développeurs :**
        - **Montant** : 300 € par mois sur le groupe de l'environnement de développement.
        - **Alertes** : à 50 % et 80 % du coût réel pour le chef d'équipe, à 100 % pour le responsable du budget, et sur le coût **prévu** à 100 %, pour être prévenu avant le dépassement.
        - **Action automatique** à 100 % : arrêt des VM de développement par runbook.
        - **Compléments** : arrêt automatique à 19 h et tags obligatoires par policy.

## 4. Chasser le gaspillage (15 min)

Imaginez que votre groupe de ressources soit l'environnement de **développement** d'une équipe, laissé en l'état après chaque TD. Remplissez le tableau :

| Gaspillage typique | Où l'avez-vous rencontré cette semaine ? | Comment le détecter | Correction |
|---|---|---|---|
| VM allumée hors heures de travail | | | |
| Disque non rattaché | | | |
| IP publique non utilisée | | | |
| NAT Gateway oubliée | | | |
| VM surdimensionnée | | | |
| Journaux trop verbeux | | | |

Requêtes utiles (à lancer sur un groupe non vide) :

```bash
# Disques non rattachés
az disk list -g $RG --query "[?diskState=='Unattached'].{disque:name, Go:diskSizeGb}" -o table
# IP publiques non associées
az network public-ip list -g $RG --query "[?ipConfiguration==null].name" -o tsv
# VM et leur état
az vm list -g $RG -d --query "[].{vm:name, taille:hardwareProfile.vmSize, etat:powerState}" -o table
```

**Recommandations Advisor** : au portail, **Advisor › Coût**. Que proposerait-il pour une VM `D2als_v7` utilisée à 5 % pendant 7 jours ?

## 5. Chiffrer des leviers (25 min)

Reprenez le tableau du TD 1 (2 VM `D2als_v7`, Load Balancer, Blob 100 Go, Azure SQL Basic) **ou** l'architecture du portail Logirest du TD 7.

Avec la calculatrice, chiffrez :

1. **À la demande**, 24 h sur 24.
2. **Extinction programmée** : VM allumées 10 h par jour, 5 jours sur 7 (fonction *Arrêt automatique* des VM ou automatisation).
3. **Réservation 1 an** puis **3 ans** des VM.
4. **Savings plan** 1 an.
5. **Stockage** : 80 % des données en Cool.

!!! question "À rendre"
    Trois **recommandations chiffrées**, chacune avec : le levier, l'économie mensuelle estimée, le risque ou la contrainte, et l'**ordre** dans lequel vous les appliqueriez. Justifiez l'ordre avec le cycle *Informer → Optimiser → Opérer*.

??? success "Éléments de réponse"
    Exemple sur l'architecture du TD 1 (≈ 155 € par mois à la demande) :

    | Ordre | Levier | Économie mensuelle | Risque ou contrainte |
    |---|---|---|---|
    | 1 | **Supprimer le gaspillage** : disques non rattachés, IP inutilisées, VM oubliées | Variable, immédiate | Aucun, si l'on vérifie avant de supprimer |
    | 2 | **Extinction programmée** des VM de développement (10 h × 5 j) | ≈ 85 € | Les VM sont indisponibles la nuit ; prévoir le redémarrage |
    | 3 | **Réservation 1 an** (ou savings plan) des VM qui tournent 24 h sur 24 en production | ≈ 45 € | Engagement d'un an, payé même si la VM est arrêtée ou supprimée |

    L'ordre suit le cycle *Informer → Optimiser → Opérer* :

    - d'abord **mesurer** (tags, analyse des coûts) ;
    - puis **supprimer** et **ajuster** (extinction, taille adaptée), sans engagement ni risque ;
    - enfin **s'engager** (réservation, savings plan) sur la consommation stable qui reste.

    Réserver avant d'ajuster, c'est payer pendant un an pour une VM peut-être surdimensionnée.

## Ce qu'il faut retenir

- Sans **tags**, impossible d'attribuer les coûts ; sans attribution, personne n'est responsable.
- Les coûts remontent avec **retard** : un budget alerte, il ne bloque pas.
- Ordre des leviers : **supprimer** le gaspillage, **ajuster** l'usage, puis **s'engager**.
