# Aide-mémoire Azure CLI

## Connexion et contexte

```bash
az login                                 # connexion (MFA)
az account show -o table                 # abonnement actif
az account set --subscription <ID>       # changer d'abonnement actif
bash scripts/audit.sh                    # vérifie le compte, choisit VM_SIZE
source scripts/env.sh                    # RG, LOC, VM_SIZE, VM_SIZE_MEM, MYIP
az group list -o table                   # vos groupes
```

## Lire et filtrer

```bash
az resource list -g $RG -o table
az vm list -g $RG -d --query "[].{vm:name, etat:powerState, ip:publicIps}" -o table
az vm list-sizes -l $LOC --query "[?ends_with(name,'_v7')]" -o table
```

| Option | Effet |
|---|---|
| `-o table` | Tableau lisible |
| `-o tsv` | Valeurs brutes, pour les scripts |
| `--query` | Filtre JMESPath |
| `--only-show-errors` | Masque les avertissements |

## Machines virtuelles

```bash
az vm create -g $RG -n vm1 --image Ubuntu2404 --size $VM_SIZE \
  --admin-username azureuser --ssh-key-values $SSH_KEY.pub --nsg-rule NONE
az vm deallocate -g $RG -n vm1           # arrêter la facturation du calcul
az vm start -g $RG -n vm1
az vm run-command invoke -g $RG -n vm1 --command-id RunShellScript --scripts "uptime"
az vm delete -g $RG -n vm1 --yes         # attention : disque, NIC, IP restent
```

## Réseau

```bash
az network vnet create -g $RG -n vnet1 --address-prefixes 10.0.0.0/16 \
  --subnet-name snet1 --subnet-prefixes 10.0.1.0/24
az network nsg rule create -g $RG --nsg-name nsg1 -n r1 --priority 100 \
  --access Allow --protocol Tcp --direction Inbound \
  --source-address-prefixes $MYIP/32 --destination-port-ranges 22
az network nic show-effective-route-table -g $RG -n <nic> -o table
```

## Stockage

```bash
az storage account create -g $RG -n <nom> --sku Standard_LRS --allow-blob-public-access false
az storage container create -n <conteneur> --account-name <nom>
az storage blob upload -c <conteneur> -f fichier.txt -n fichier.txt --account-name <nom>
```

## Tags (sur les ressources, jamais sur le groupe)

```bash
az tag update --resource-id <id> --operation merge --tags env=dev app=demo
```

## Équivalences

| Azure CLI | AWS CLI | gcloud |
|---|---|---|
| `az vm create` | `aws ec2 run-instances` | `gcloud compute instances create` |
| `az network vnet create` | `aws ec2 create-vpc` | `gcloud compute networks create` |
| `az storage account create` + conteneur | `aws s3 mb` | `gcloud storage buckets create` |
| `az monitor metrics list` | `aws cloudwatch get-metric-statistics` | `gcloud monitoring time-series list` |
