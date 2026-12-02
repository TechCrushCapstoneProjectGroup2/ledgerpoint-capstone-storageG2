#!/usr/bin/env bash

set -euo pipefail

# ==========================================
# LEDGERPOINT AZURE DEPLOYMENT SCRIPT
# TECHCRUSH GROUP 2 CAPSTONE PROJECT
# ==========================================

# ==========================================
# 0. CONFIGURATION AND PRE-CHECKS
# ==========================================

RESOURCE_GROUP="${RESOURCE_GROUP:-rg-ledgerpoint-capstone}"
LOCATION="${LOCATION:-eastus}"
LOG_ANALYTICS_WORKSPACE="${LOG_ANALYTICS_WORKSPACE:-law-ledgerpoint-capstone}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

if ! command -v az >/dev/null 2>&1; then
    echo "ERROR: Azure CLI is not installed." >&2
    exit 1
fi

if ! az account show --output none >/dev/null 2>&1; then
    echo "ERROR: Sign in using az login." >&2
    exit 1
fi

# Storage account name: use LEDGERPOINTSTORAGE_ACCOUNT if set, otherwise
# derive a stable, valid name from the current subscription ID.
if [[ -n "${LEDGERPOINTSTORAGE_ACCOUNT:-}" ]]; then
    STORAGE_ACCOUNT="$LEDGERPOINTSTORAGE_ACCOUNT"
else
    SUB_ID="$(az account show --query id -o tsv | tr -d '\r-')"
    STORAGE_ACCOUNT="lpg${SUB_ID:0:12}"
    echo "LEDGERPOINTSTORAGE_ACCOUNT not set. Using generated name: $STORAGE_ACCOUNT"
fi

if [[ ! "$STORAGE_ACCOUNT" =~ ^[a-z0-9]{3,24}$ ]]; then
    echo "ERROR: Invalid Azure storage account name: $STORAGE_ACCOUNT" >&2
    echo "Use 3-24 characters, lowercase letters and numbers only." >&2
    exit 1
fi

echo "Azure authentication verified."
echo "Active subscription: $(az account show --query name -o tsv | tr -d '\r')"
echo "Subscription ID:     $(az account show --query id -o tsv | tr -d '\r')"


# ==========================================
# 1. CREATE OR REUSE RESOURCE GROUP
# ==========================================

if az group show --name "$RESOURCE_GROUP" --output none 2>/dev/null; then
    echo "Resource group already exists."
else
    echo "Creating resource group..."

    az group create \
        --name "$RESOURCE_GROUP" \
        --location "$LOCATION" \
        --output none
fi


# ==========================================
# 2. REGISTER REQUIRED AZURE SERVICES
# ==========================================

register_provider() {
    local namespace="$1"
    local state

    state="$(az provider show --namespace "$namespace" \
        --query registrationState -o tsv 2>/dev/null | tr -d '\r' || true)"

    if [[ "$state" == "Registered" ]]; then
        return 0
    fi

    echo "Registering $namespace (this can take a few minutes)..."
    az provider register --namespace "$namespace" --wait --output none 2>/dev/null \
        || echo "WARNING: could not register $namespace. Ask a subscription admin to register it."
}

register_provider Microsoft.Storage
register_provider Microsoft.Insights
register_provider Microsoft.OperationalInsights


# ==========================================
# 3. CREATE OR REUSE STORAGE ACCOUNT
# ==========================================

existing_account="$(az storage account list \
    --resource-group "$RESOURCE_GROUP" \
    --query "[?name=='${STORAGE_ACCOUNT}'].name | [0]" \
    --output tsv | tr -d '\r')"

if [[ "$existing_account" == "$STORAGE_ACCOUNT" ]]; then
    echo "Storage account already exists."
else
    echo "Creating secure storage account..."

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
fi


# ==========================================
# 4. VERIFY STORAGE SECURITY
# ==========================================

check_setting() {
    local field="$1"
    local expected="$2"
    local actual

    actual="$(az storage account show \
        --name "$STORAGE_ACCOUNT" \
        --resource-group "$RESOURCE_GROUP" \
        --query "$field" \
        --output tsv | tr -d '\r')"

    if [[ "$(lower "$actual")" != "$(lower "$expected")" ]]; then
        echo "ERROR: Security check failed: $field" >&2
        echo "Expected: $expected" >&2
        echo "Actual: $actual" >&2
        return 1
    fi

    echo "PASS: $field = $expected"
}

echo "Verifying security configuration..."

check_setting allowBlobPublicAccess false
check_setting allowSharedKeyAccess false
check_setting enableHttpsTrafficOnly true
check_setting minimumTlsVersion TLS1_2

echo "Configuring SAS expiration policy..."

az storage account update \
    --resource-group "$RESOURCE_GROUP" \
    --name "$STORAGE_ACCOUNT" \
    --sas-exp "0.01:00:00" \
    --sas-exp-action Block \
    --output none

check_setting sasPolicy.sasExpirationPeriod "0.01:00:00"
check_setting sasPolicy.expirationAction Block


# ==========================================
# 5. ENSURE PRIVATE CONTAINERS EXIST
# ==========================================

# Container commands use --auth-mode login, which needs a data-plane role.
# Owner/Contributor alone is not enough, so grant it if it is missing.
ensure_blob_role() {
    local scope oid count

    scope="$(az storage account show \
        --name "$STORAGE_ACCOUNT" \
        --resource-group "$RESOURCE_GROUP" \
        --query id -o tsv | tr -d '\r')"

    oid="$(az ad signed-in-user show --query id -o tsv 2>/dev/null | tr -d '\r' || true)"

    if [[ -z "$oid" ]]; then
        echo "NOTE: could not look up your user ID; skipping automatic blob role assignment."
        return 0
    fi

    count="$(az role assignment list \
        --assignee-object-id "$oid" \
        --scope "$scope" \
        --query "[?roleDefinitionName=='Storage Blob Data Contributor'] | length(@)" \
        -o tsv 2>/dev/null | tr -d '\r' || true)"

    if [[ "${count:-0}" == "0" ]]; then
        echo "Granting Storage Blob Data Contributor on the storage account..."
        az role assignment create \
            --assignee-object-id "$oid" \
            --assignee-principal-type User \
            --role "Storage Blob Data Contributor" \
            --scope "$scope" \
            --output none 2>/dev/null \
            || echo "NOTE: could not assign the blob role automatically."
    fi
}

create_container() {
    local name="$1"
    local attempt

    for attempt in {1..12}; do
        if az storage container create \
            --name "$name" \
            --account-name "$STORAGE_ACCOUNT" \
            --auth-mode login \
            --public-access off \
            --output none 2>/dev/null; then
            return 0
        fi
        echo "  Waiting for blob permissions to take effect ($attempt/12)..."
        sleep 15
    done

    echo "ERROR: Could not create container $name. Check your blob data role." >&2
    return 1
}

ensure_blob_role

for container in originals temporary-shares
do
    echo "Checking container: $container"

    create_container "$container"

    access="$(az storage container show \
        --name "$container" \
        --account-name "$STORAGE_ACCOUNT" \
        --auth-mode login \
        --query properties.publicAccess \
        --output tsv | tr -d '\r')"

    case "$(lower "$access")" in
        ""|none|null)
            echo "PASS: $container is private."
            ;;
        *)
            echo "ERROR: Container $container has public access." >&2
            exit 1
            ;;
    esac
done


# ==========================================
# 6. VERIFY DEPLOYMENT
# ==========================================

echo "Listing LedgerPoint containers..."

az storage container list \
    --account-name "$STORAGE_ACCOUNT" \
    --auth-mode login \
    --query "[].{Name:name,PublicAccess:properties.publicAccess}" \
    --output table


# ==========================================
# 7. AUDIT LOGGING SETUP
# ==========================================

AUDIT_STATUS="configured"

if ! command -v python >/dev/null 2>&1; then
    AUDIT_STATUS="skipped (python not found on PATH)"
    echo "WARNING: Python 3 not found. Skipping audit logging setup." >&2
elif [[ ! -f "$REPO_ROOT/scripts/audit-monitor.sh" \
     || ! -f "$REPO_ROOT/scripts/ledgerpoint.sh" \
     || ! -f "$REPO_ROOT/queries/storage-audit.kql" ]]; then
    AUDIT_STATUS="skipped (audit files missing in repo)"
    echo "WARNING: scripts/audit-monitor.sh, scripts/ledgerpoint.sh or queries/storage-audit.kql not found. Skipping audit logging setup." >&2
else
    echo "Ensuring Log Analytics workspace exists..."
    if ! az monitor log-analytics workspace show \
          -g "$RESOURCE_GROUP" -n "$LOG_ANALYTICS_WORKSPACE" --output none 2>/dev/null; then
        az monitor log-analytics workspace create \
            -g "$RESOURCE_GROUP" -n "$LOG_ANALYTICS_WORKSPACE" -l "$LOCATION" --output none
    fi

    echo "Configuring audit log ingestion..."
    export RESOURCE_GROUP LOG_ANALYTICS_WORKSPACE
    (cd "$REPO_ROOT" && bash scripts/audit-monitor.sh setup)
fi


# ==========================================
# 8. DONE
# ==========================================

echo "========================================"
echo "SUCCESS: LedgerPoint infrastructure verified."
echo "Resource Group:  $RESOURCE_GROUP"
echo "Storage Account: $STORAGE_ACCOUNT"
echo "Audit logging:   $AUDIT_STATUS"
echo "========================================"