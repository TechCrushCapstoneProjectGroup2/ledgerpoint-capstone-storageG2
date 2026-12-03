#!/usr/bin/env bash

set -Eeuo pipefail
umask 077

# ==========================================
# LEDGERPOINT AUTOMATED STORAGE TEST
# TECHCRUSH GROUP 2 CAPSTONE
# ==========================================

# Move to the project root.
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

# Check required tools.
for tool in az grep cmp
do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "FAIL: Required tool not found: $tool" >&2
        exit 1
    fi
done

# Load saved deployment configuration.
CONFIG_FILE="$PROJECT_ROOT/config/ledgerpoint.env"

if [[ -f "$CONFIG_FILE" ]]; then
    source "$CONFIG_FILE"
fi

# Request missing parameters.
if [[ -z "${SUBSCRIPTION_ID:-}" ]]; then
    read -rp "Enter Azure subscription ID: " SUBSCRIPTION_ID
fi

if [[ -z "${RESOURCE_GROUP:-}" ]]; then
    read -rp "Enter resource group name: " RESOURCE_GROUP
fi

if [[ -z "${STORAGE_ACCOUNT:-}" ]]; then
    read -rp "Enter storage account name: " STORAGE_ACCOUNT
fi

if [[ -z "$SUBSCRIPTION_ID" || -z "$RESOURCE_GROUP" || -z "$STORAGE_ACCOUNT" ]]; then
    echo "FAIL: Azure configuration must not be empty." >&2
    exit 1
fi

az account set --subscription "$SUBSCRIPTION_ID"

# Verify the storage account belongs to the selected resource group.
az storage account show \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --output none

# Make configuration available to ledgerpoint.sh.
export SUBSCRIPTION_ID RESOURCE_GROUP STORAGE_ACCOUNT

# Create a unique test document name.
BLOB_NAME="storage-test-$(date -u +%Y%m%dT%H%M%SZ)-${RANDOM}.txt"

mkdir -p logs downloads

DOWNLOADED_FILE="downloads/$BLOB_NAME"

# Do not overwrite or clean up any pre-existing local document.
if [[ -e "$DOWNLOADED_FILE" || -L "$DOWNLOADED_FILE" ]]; then
    echo "FAIL: Test download destination already exists." >&2
    exit 1
fi

SOURCE_FILE="$(mktemp logs/.storage-test.XXXXXXXX)"

UPLOADED=false
DOWNLOAD_STARTED=false

# ==========================================
# CLEANUP
# ==========================================

cleanup() {
    local status="$?"
    trap - EXIT

    rm -f -- "$SOURCE_FILE" || echo "WARNING: Unable to remove local test source." >&2

    if [[ "$DOWNLOAD_STARTED" == true ]]; then
        rm -f -- "$DOWNLOADED_FILE" || echo "WARNING: Unable to remove local test download." >&2
    fi

    # If the test fails after uploading,
    # try to remove only its own test document.
    if [[ "$UPLOADED" == true ]]; then
        echo "Cleanup: removing temporary Azure test document..."

        bash scripts/ledgerpoint.sh delete \
            "$BLOB_NAME" --confirm >/dev/null || \
            echo "WARNING: Check whether the test document remains in Azure." >&2
    fi

    exit "$status"
}

trap cleanup EXIT

# ==========================================
# TEST 1: CREATE LOCAL TEST DOCUMENT
# ==========================================

echo "TEST 1: Create test document"

printf 'LedgerPoint automated storage test\n' > "$SOURCE_FILE"

echo "PASS: Test document created."

# ==========================================
# TEST 2: UPLOAD
# ==========================================

echo "TEST 2: Upload document"

bash scripts/ledgerpoint.sh upload \
    "$SOURCE_FILE" \
    "$BLOB_NAME"

UPLOADED=true

echo "PASS: Upload succeeded."

# ==========================================
# TEST 3: VERIFY AZURE BLOB EXISTS
# ==========================================

echo "TEST 3: Verify blob exists"

EXISTS=$(az storage blob exists \
    --account-name "$STORAGE_ACCOUNT" \
    --container-name originals \
    --name "$BLOB_NAME" \
    --auth-mode login \
    --query exists \
    --output tsv | tr -d '\r')

if [[ "$EXISTS" != "true" ]]; then
    echo "FAIL: Uploaded blob not found."
    exit 1
fi

echo "PASS: Blob exists in Azure."

# ==========================================
# TEST 4: LIST
# ==========================================

echo "TEST 4: Verify document appears in listing"

BLOB_LIST="$(bash scripts/ledgerpoint.sh list originals)"

if ! grep -Fq "\"$BLOB_NAME\"" <<< "$BLOB_LIST"; then
    echo "FAIL: Blob missing from listing."
    exit 1
fi

echo "PASS: Blob appears in listing."

# ==========================================
# TEST 5: DOWNLOAD
# ==========================================

echo "TEST 5: Download document"

# Track the download attempt so partial test downloads can be removed.
if [[ -e "$DOWNLOADED_FILE" || -L "$DOWNLOADED_FILE" ]]; then
    echo "FAIL: Test download destination already exists." >&2
    exit 1
fi
DOWNLOAD_STARTED=true

bash scripts/ledgerpoint.sh download "$BLOB_NAME"

if [[ ! -f "$DOWNLOADED_FILE" ]]; then
    echo "FAIL: Downloaded document not found."
    exit 1
fi

echo "PASS: Download succeeded."

# ==========================================
# TEST 6: VERIFY CONTENT INTEGRITY
# ==========================================

echo "TEST 6: Compare document contents"

if ! cmp -s "$SOURCE_FILE" "$DOWNLOADED_FILE"; then
    echo "FAIL: File contents do not match."
    exit 1
fi

echo "PASS: Downloaded content matches original."

# ==========================================
# TEST 7: DELETE TEST DOCUMENT
# ==========================================

echo "TEST 7: Delete disposable document"

bash scripts/ledgerpoint.sh delete "$BLOB_NAME" --confirm

echo "PASS: Delete command succeeded."

# ==========================================
# TEST 8: VERIFY DELETION
# ==========================================

echo "TEST 8: Verify blob no longer exists"

EXISTS=$(az storage blob exists \
    --account-name "$STORAGE_ACCOUNT" \
    --container-name originals \
    --name "$BLOB_NAME" \
    --auth-mode login \
    --query exists \
    --output tsv | tr -d '\r')

if [[ "$EXISTS" != "false" ]]; then
    echo "FAIL: Test blob still exists in Azure."
    exit 1
fi

UPLOADED=false

echo "PASS: Blob successfully deleted."

# ==========================================
# FINAL RESULT
# ==========================================

echo "========================================"
echo "PASS: ALL 8 STORAGE TESTS COMPLETED"
echo "========================================"
