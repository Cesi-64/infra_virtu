# INFAL200 · Travaux dirigés

Travaux dirigés du module **INFAL200 · Expertise des infrastructures virtuelles et cloud** (MICSI, 5 jours).

Tous les TD se font sur **Azure**, avec l'abonnement **Azure for Students** de chaque élève (Owner, crédit limité, sans carte bancaire). Les ressources vont dans un groupe `rg-infal200`. Le script `scripts/audit.sh` choisit les tailles de VM disponibles pour chaque compte (`VM_SIZE`, `VM_SIZE_MEM`), et les TD les utilisent.

## Contenu

| Dossier | Contenu |
|---|---|
| `docs/` | Le guide MkDocs : une page par TD, annexes |
| `scripts/` | Variables (`env.sh`), audit du compte (`audit.sh`), nettoyage (`nettoyage.sh`), adaptateur WSL (`az-wsl.sh`) |
| `td02/` | cloud-init et application Docker du TD 2 |
| `td03/` | cloud-init des instances du VM Scale Set |
| `td05/` | Fichiers de test pour le stockage et script SQL |
| `td06/` | Docker Compose Prometheus + Grafana, règles d'alerte |
| `terraform/` | Variante Terraform du TD 2 (bonus) |
| `enseignant/` | Éléments de correction : **à retirer avant de rendre le dépôt public** |

## Lire le guide en local

```bash
pip install -r requirements.txt
mkdocs serve          # http://127.0.0.1:8000
```

## Publier le guide

Le workflow `.github/workflows/pages.yml` publie le site sur GitHub Pages à chaque push sur `main` (branche `gh-pages`). Activer ensuite GitHub Pages sur cette branche dans les paramètres du dépôt.

## Coûts

Chaque TD indique un coût estimé et se termine par un nettoyage. Pour toute la semaine, en supprimant ses ressources à la fin de chaque TD, un étudiant consomme de l'ordre de **1 à 2 €**.
