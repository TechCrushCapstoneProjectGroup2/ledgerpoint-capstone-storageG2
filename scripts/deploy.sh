#!/usr/bin/env bash

set -euo pipefail

# LEDGERPOINT AZURE DEPLOYMENT
# TECHCRUSH GROUP 2 CAPSTONE

# 1. Configuration

read -rp "Enter Azure subscription ID: " SUBSCRIPTION_ID
read -rp "Enter resource group name: " RESOURCE_GROUP
read -rp "Enter storage account name: " STORAGE_ACCOUNT

read -rp "Enter Azure region: " LOCATION

# Validate storage account name
if [[ ! "$STORAGE_ACCOUNT" =~ ^[a-z0-9]{3,24}$ ]]; then
    echo "ERROR: Invalid storage account name."
    exit 1
fi

# 2. Select Azure subscription

az account set --subscription "$SUBSCRIPTION_ID"

# 3. Create resource group

az group create \
    --name "$RESOURCE_GROUP" \
    --location "$LOCATION" \
    --output none

# 4. Create secure storage account

az storage account create \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --location "$LOCATION" \
    --sku Standard_LRS \
    --kind StorageV2 \
    --access-tier Hot \
    --allow-blob-public-access false \
    --allow-shared-key-access false \
    --https-only true \
    --min-tls-version TLS1_2 \
    --public-network-access Enabled \
    --output none

    # Assign storage data permissions to the deploying user

USER_ID=$(az ad signed-in-user show --query id -o tsv | tr -d '\r')

STORAGE_ID=$(az storage account show \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --query id -o tsv | tr -d '\r')

MSYS2_ARG_CONV_EXCL='*' az role assignment create \
    --assignee-object-id "$USER_ID" \
    --assignee-principal-type User \
    --role "Storage Blob Data Contributor" \
    --scope "$STORAGE_ID" \
    --output none

echo "Storage data permission assigned."

# 5. Configure SAS expiration policy

az storage account update \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --sas-exp "0.01:00:00" \
    --sas-exp-action Block \
    --output none

# 6. Create private containers

for container in originals temporary-shares
do
    az storage container-rm create \
        --name "$container" \
        --storage-account "$STORAGE_ACCOUNT" \
        --resource-group "$RESOURCE_GROUP" \
        --public-access off \
        --output none
done

# 7. Display storage security settings

az storage account show \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --query "{Name:name,PublicBlobAccess:allowBlobPublicAccess,SharedKeyAccess:allowSharedKeyAccess,HTTPS:enableHttpsTrafficOnly,TLS:minimumTlsVersion,SASPolicy:sasPolicy}" \
    --output json

# 8. List created containers

az storage container-rm list \
    --storage-account "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --output table

echo "LedgerPoint infrastructure deployment completed."
echo "Resource Group: $RESOURCE_GROUP"
echo "Storage Account: $STORAGE_ACCOUNT"

# Save deployment configuration

CONFIG_FILE="$(dirname "${BASH_SOURCE[0]}")/../config/ledgerpoint.env"

mkdir -p "$(dirname "$CONFIG_FILE")"

printf 'SUBSCRIPTION_ID=%q\nRESOURCE_GROUP=%q\nSTORAGE_ACCOUNT=%q\nLOCATION=%q\n' \
    "$SUBSCRIPTION_ID" \
    "$RESOURCE_GROUP" \
    "$STORAGE_ACCOUNT" \
    "$LOCATION" > "$CONFIG_FILE"

echo "Deployment configuration saved."