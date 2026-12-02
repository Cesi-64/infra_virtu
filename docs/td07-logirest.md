# TD 7 · Étude de cas : migrer Logirest

**Durée** : 2 h 30 (dont 30 min de restitution) · **Coût** : 0 € (aucune ressource cloud) · **Cours** : partie 7 (méthode, 7R, vagues, bascule, refactoring) et partie 9 (FinOps)

**Travail en groupes de 3 ou 4.**

## Le contexte

**Logirest** est une ETI de **650 salariés** spécialisée dans la logistique frigorifique : stockage et préparation de commandes de produits frais et surgelés pour la grande distribution. Trois entrepôts : **Rungis** (siège et datacenter), **Lyon** et **Lille**.

La direction a décidé de **sortir de son datacenter** d'ici **18 mois** :

- le bail de la salle informatique de Rungis se termine dans 20 mois ;
- l'infrastructure VMware (3 hôtes, licences perpétuelles) arrive en fin de support, et le devis de renouvellement en abonnement a **triplé** ;
- l'équipe informatique compte **6 personnes**, dont aucune n'a d'expérience cloud ;
- la direction veut réduire les arrêts : la dernière panne du stockage a bloqué les expéditions **une journée entière**.

L'entreprise utilise déjà **Microsoft 365** pour une partie des postes et un **Active Directory** sur site. Le choix d'**Azure** comme cloud principal est acté ; il reste à décider **quoi** migrer, **comment** et **dans quel ordre**.

## Annexe 1 · Inventaire applicatif

| Application | Description | Technique actuelle | Utilisateurs | Criticité | Contraintes |
|---|---|---|---|---|---|
| **ERP** (progiciel) | Finance, achats, facturation | 2 VM Windows Server 2016, SQL Server 2016 | 120 | Haute | Version sur site en fin de support fin 2027 ; l'éditeur propose une offre SaaS |
| **WMS** (spécifique) | Gestion des entrepôts : réceptions, stocks, préparation, expéditions | 4 VM : 2 serveurs d'application Java, 1 SQL Server 2019, 1 serveur de fichiers | 400 (terminaux en entrepôt) | **Critique** | 15 ans de développement interne ; temps de réponse < 300 ms exigé par les terminaux ; arrêt = entrepôts bloqués |
| **Portail clients** | Suivi des commandes et des températures par les clients | 1 VM Linux (PHP), base MySQL sur la même VM | 2 000 comptes clients | Moyenne | Exposé sur Internet ; pics **×5** en décembre ; jamais mis à jour depuis 2021 |
| **Messagerie** | Exchange | 2 VM Windows Server 2016 | 650 | Haute | Exchange 2016/2019 hors support depuis le 14 octobre 2025 |
| **Paie et RH** | Logiciel de paie | 1 VM Windows | 8 | Haute | Données sensibles (santé, syndicats) ; hébergement France ou UE |
| **Supervision du froid** | Collecte des températures des chambres froides | 3 boîtiers industriels (un par entrepôt) + 1 VM de collecte à Rungis | 15 | **Critique** | Capteurs câblés sur site ; traçabilité réglementaire des températures (règlement 178/2002) |
| **Intranet** | Actualités, documents | 1 VM Windows (SharePoint 2013) | 650 | Basse | SharePoint 2013 hors support |
| **Fichiers** | Partages réseau | 1 VM Windows, 4 To | 650 | Moyenne | 60 % des fichiers non modifiés depuis plus de 2 ans |
| **Annuaire** | Active Directory | 2 contrôleurs de domaine | 650 | Critique | Synchronisé partiellement avec Entra ID |

## Annexe 2 · Mesures sur 3 mois

| Serveur | vCPU alloués | CPU moyen | CPU pic | RAM allouée | RAM utilisée (pic) |
|---|---|---|---|---|---|
| WMS application (×2) | 8 | 18 % | 55 % | 32 Go | 14 Go |
| WMS base SQL | 16 | 22 % | 70 % | 64 Go | 48 Go |
| Portail clients | 4 | 6 % | 80 % (décembre) | 16 Go | 5 Go |
| ERP application | 8 | 12 % | 35 % | 24 Go | 10 Go |
| Fichiers | 4 | 3 % | 15 % | 8 Go | 3 Go |

Réseau : chaque entrepôt est relié à Rungis par un lien **MPLS de 100 Mbit/s** ; accès Internet de **500 Mbit/s** à Rungis seulement.

## Annexe 3 · Objectifs de continuité

| Application | RTO souhaité | RPO souhaité |
|---|---|---|
| WMS | 1 h | 5 min |
| Supervision du froid | 30 min | 0 (aucune perte de mesure) |
| ERP | 8 h | 1 h |
| Portail clients | 4 h | 1 h |
| Autres | 24 h | 24 h |

## Votre mission

### 1. Stratégie par application (30 min)

Pour chaque application, choisissez un des **7R** (Retire, Retain, Rehost, Relocate, Replatform, Repurchase, Refactor) et justifiez-le en deux lignes (contraintes, risques, valeur).

### 2. Feuille de route (30 min)

- Proposez une **vague 0** (préparation : landing zone, connectivité, identités) et un **pilote**.
- Organisez les applications en **vagues** sur 18 mois, en tenant compte des **dépendances** (qui parle à qui ?) et des périodes sensibles (décembre).
- Représentez la feuille de route sous forme de diagramme de Gantt simplifié.

### 3. Architecture cible du portail clients (30 min)

Dessinez l'architecture Azure du **portail clients** : réseau, calcul **élastique** (pics de décembre), base de données, stockage, sécurité d'accès, supervision. Justifiez vos choix avec le cours des jours 2 et 3.

### 4. Bascule du WMS (20 min)

- Quelle stratégie de bascule (big bang, réplication + bascule, parallèle, progressive) ? Pourquoi ?
- Quel est le **risque** principal lié à la latence entre les entrepôts et Azure ? Quelle connexion réseau proposez-vous ?
- Rédigez le **plan de retour arrière** : critères de *go / no go*, point de non-retour.

### 5. Coûts (10 min)

Avec la [calculatrice Azure](https://azure.microsoft.com/pricing/calculator/), estimez le coût mensuel du portail clients (votre architecture de la question 3). Proposez **deux leviers FinOps** chiffrés.

## Livrables et restitution

- Un support de **5 diapositives maximum** : tableau des 7R, feuille de route, architecture du portail, bascule du WMS, coûts.
- **10 minutes** de présentation par groupe, 5 minutes de questions.

### Grille d'évaluation

| Critère | Points |
|---|---|
| Stratégies cohérentes avec les contraintes de chaque application | 5 |
| Feuille de route réaliste (dépendances, pilote, calendrier) | 4 |
| Architecture du portail : élasticité, sécurité, supervision | 5 |
| Bascule du WMS et retour arrière | 3 |
| Estimation de coûts et leviers FinOps | 3 |
| **Total** | **20** |

!!! tip "Ressources"
    - Support de cours, parties 4 à 9.
    - Cigref, *Stratégies de migration du SI dans le cloud* (2021).
    - Microsoft Cloud Adoption Framework : *Plan* et *Ready*.
