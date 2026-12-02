# TD 9 · Quiz de préparation aux certifications

**Durée** : 1 h · **Cours** : partie 10 (AZ-900, AWS Cloud Practitioner)

Répondez d'abord **sans** ouvrir les réponses, en 30 minutes. Notez vos réponses, puis corrigez-vous et reliez chaque erreur à un TD ou à une partie du cours.

## Concepts du cloud

**1.** Une entreprise veut payer uniquement ce qu'elle consomme, sans investissement initial en matériel. Quel avantage du cloud est concerné ?

a) Haute disponibilité · b) Passage de CapEx à OpEx · c) Élasticité · d) Souveraineté

??? success "Réponse"
    **b)** Le cloud transforme des dépenses d'investissement (CapEx) en dépenses de fonctionnement (OpEx).

**2.** Dans quel modèle le client gère-t-il le système d'exploitation ?

a) SaaS · b) PaaS · c) IaaS · d) Serverless

??? success "Réponse"
    **c)** En IaaS, le client gère l'OS, le middleware, l'application et les données.

**3.** Un site de billetterie connaît des pics imprévisibles de quelques minutes. Quelle caractéristique du cloud répond le mieux à ce besoin ?

a) Scalabilité verticale · b) Élasticité · c) Tolérance aux pannes · d) Agilité

??? success "Réponse"
    **b)** L'élasticité ajuste automatiquement les ressources à la hausse et à la baisse.

**4.** Dans le modèle de responsabilité partagée, qui est **toujours** responsable des données et des accès des utilisateurs ?

a) Le fournisseur · b) Le client · c) Les deux à parts égales · d) Cela dépend du modèle

??? success "Réponse"
    **b)** Quel que soit le modèle (IaaS, PaaS, SaaS), les données, les comptes et les accès restent de la responsabilité du client.

**5.** Quelle est la différence entre une région et une zone de disponibilité ?

??? success "Réponse"
    Une **région** est une zone géographique contenant plusieurs datacenters ; une **zone de disponibilité** est un ou plusieurs datacenters physiquement séparés **à l'intérieur** d'une région, avec énergie, refroidissement et réseau indépendants.

## Architecture et services

**6.** Quel service Azure permet de déployer un groupe de VM identiques qui s'adapte automatiquement à la charge ?

a) Availability Set · b) Virtual Machine Scale Sets · c) Azure Batch · d) Load Balancer

??? success "Réponse"
    **b)** Équivalent AWS : Auto Scaling group.

**7.** Quel service exécute du code en réponse à des événements, facturé à l'exécution ?

a) Azure Functions / AWS Lambda · b) App Service · c) AKS / EKS · d) Virtual Machines / EC2

??? success "Réponse"
    **a)**

**8.** Deux VNet sont appairés : A avec B, et B avec C. Une VM de A peut-elle joindre une VM de C ?

??? success "Réponse"
    **Non** : le peering n'est pas transitif (TD 4). Il faut un peering A-C ou un hub avec routage.

**9.** Quel élément filtre le trafic réseau entrant et sortant d'un sous-réseau Azure ?

a) Azure Firewall uniquement · b) Network Security Group · c) Route table · d) Azure DNS

??? success "Réponse"
    **b)** Équivalent AWS : Security Group (instance) et Network ACL (sous-réseau).

**10.** Quel niveau d'accès Blob convient à des sauvegardes conservées 7 ans et presque jamais lues ?

a) Hot · b) Cool · c) Cold · d) Archive

??? success "Réponse"
    **d)** Archive : le moins cher en stockage, mais réhydratation de plusieurs heures. Équivalent AWS : S3 Glacier Deep Archive.

**11.** Quelle redondance de stockage protège contre la perte d'une **région** entière ?

a) LRS · b) ZRS · c) GRS · d) Aucune

??? success "Réponse"
    **c)** GRS (ou GZRS) copie les données dans la région appairée.

**12.** Un service de base de données entièrement géré, avec sauvegardes automatiques et restauration à un instant donné, compatible SQL Server :

a) SQL Server sur VM · b) Azure SQL Database · c) Cosmos DB · d) Azure Files

??? success "Réponse"
    **b)** Équivalent AWS : Amazon RDS for SQL Server.

**13.** Pourquoi une VM d'un nouveau sous-réseau Azure, sans IP publique, ne peut-elle plus télécharger de mises à jour ?

??? success "Réponse"
    Depuis le 31 mars 2026, les nouveaux sous-réseaux sont **privés par défaut** : il faut une sortie explicite (NAT Gateway, IP publique, règles sortantes d'un Load Balancer, pare-feu) (TD 3).

**14.** Quel service relie le réseau de l'entreprise à Azure par une liaison privée qui ne passe pas par Internet ?

a) VPN Gateway · b) ExpressRoute · c) Azure Bastion · d) Front Door

??? success "Réponse"
    **b)** Équivalent AWS : Direct Connect.

**15.** Une VM Azure de série B a épuisé ses crédits CPU. Que se passe-t-il ?

??? success "Réponse"
    Ses performances sont **plafonnées** à son niveau de base jusqu'à ce qu'elle accumule de nouveaux crédits (TD 2, TD 3).

## Gestion et gouvernance

**16.** Quel service empêche la création de ressources hors des régions autorisées, quel que soit le rôle de l'utilisateur ?

a) RBAC · b) Azure Policy · c) Verrous de ressources · d) Microsoft Defender

??? success "Réponse"
    **b)** (TD 1, TD 4). Équivalent AWS : Service Control Policies.

**17.** Un utilisateur a le rôle *Contributor* sur un groupe de ressources. Peut-il donner le rôle *Reader* à un collègue sur ce groupe ?

??? success "Réponse"
    **Non** : *Contributor* exclut `Microsoft.Authorization/*/Write`. Il faut *Owner*, *User Access Administrator* ou *Role Based Access Control Administrator* (TD 4).

**18.** Quel est l'ordre de la hiérarchie Azure, du plus large au plus fin ?

??? success "Réponse"
    Groupes d'administration → abonnements → groupes de ressources → ressources.

**19.** Quel outil fournit des recommandations personnalisées sur le coût, la sécurité, la fiabilité et la performance ?

a) Azure Monitor · b) Azure Advisor · c) Service Health · d) Cost Management

??? success "Réponse"
    **b)** Équivalents AWS : Trusted Advisor, Compute Optimizer.

**20.** Quelle méthode MFA résiste le mieux à l'hameçonnage ?

a) SMS · b) Notification push · c) Clé FIDO2 / passkey · d) Question secrète

??? success "Réponse"
    **c)**

**21.** Quel service Azure trace toutes les opérations de gestion (création, suppression) effectuées sur les ressources ?

??? success "Réponse"
    Le **journal d'activité** (Activity Log). Équivalent AWS : CloudTrail.

**22.** Quel langage interroge les journaux d'un espace Log Analytics ?

??? success "Réponse"
    **KQL** (Kusto Query Language) (TD 6).

## Facturation et coûts

**23.** Quels transferts réseau sont généralement **gratuits** ?

a) Entrants vers le cloud · b) Sortants vers Internet · c) Entre régions · d) Tous

??? success "Réponse"
    **a)** Les données entrantes (ingress) sont gratuites ; le sortant (egress) et l'inter-régions sont facturés.

**24.** Une charge stable, 24 h sur 24 pendant 3 ans : quelle option de prix réduit le plus le coût du calcul ?

a) À la demande · b) Réservation 3 ans · c) Spot · d) Savings plan 1 an

??? success "Réponse"
    **b)** Spot serait moins cher mais sans garantie : inadapté à une charge permanente.

**25.** Une VM est arrêtée depuis le système d'exploitation (`shutdown`). Est-elle encore facturée ?

??? success "Réponse"
    **Oui** pour le calcul, tant qu'elle n'est pas **désallouée** ; les disques restent facturés dans tous les cas (TD 2).

**26.** Quel outil estime le coût d'une architecture **avant** de la déployer ?

??? success "Réponse"
    La **calculatrice de prix** (Pricing Calculator) ; le calculateur de TCO compare avec le sur site.

**27.** À quoi servent les tags dans une démarche FinOps ?

??? success "Réponse"
    À **attribuer** les coûts (application, environnement, centre de coûts, responsable) pour le showback ou le chargeback (TD 8).

**28.** Un budget Azure atteint 100 %. Les ressources sont-elles arrêtées automatiquement ?

??? success "Réponse"
    **Non** : un budget déclenche des **alertes** (et éventuellement un groupe d'actions qu'il faut programmer). Il n'arrête rien par lui-même et les coûts remontent avec retard.

**29.** Quel cadre définit les phases *Informer, Optimiser, Opérer* ?

??? success "Réponse"
    Le **FinOps Framework** de la FinOps Foundation.

**30.** Quel type d'instance convient à un traitement par lots interruptible, au coût le plus bas ?

??? success "Réponse"
    Les instances **Spot** (Azure Spot, AWS Spot, Google Spot VMs).

## Après le quiz

- Comptez vos bonnes réponses par partie. Moins de 80 % sur une partie : c'est elle à réviser.
- Parcours gratuits : **Microsoft Learn** (AZ-900), **AWS Skill Builder** (Cloud Practitioner).
- Dernière vérification de la semaine :

```bash
source scripts/env.sh
az resource list -g $RG -o table     # doit être vide
```
