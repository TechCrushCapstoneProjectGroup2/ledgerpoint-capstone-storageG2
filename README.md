
# LedgerPoint — Secure Cloud File Storage System

**TECHCRUSH Group 2 | DevOps & Cloud Engineering Capstone**

---

## 1. Project Overview

LedgerPoint is a fictional accounting firm that manages confidential client financial documents.

This project implements a secure cloud-based document storage and external auditor-sharing solution using Microsoft Azure and modular Bash automation.

Authorized staff can upload, list, download, delete and securely share documents with external auditors. Auditors receive temporary, read-only access without requiring an Azure account.

The project provides:

- Automated Azure infrastructure deployment.
- Secure document storage and management.
- Temporary external auditor access.
- Individual access revocation.
- Expired-share cleanup.
- Centralized audit logging.
- Automated functionality and security testing.
- Reusable deployment configuration.

The application can be deployed independently by different users using their own Azure subscriptions without modifying the source code.

All project test documents contain fictional data.

---

## 2. Project Objectives

- Protect confidential financial documents against unauthorized access.
- Authenticate staff through Microsoft Entra ID.
- Manage storage permissions using Azure RBAC.
- Generate temporary, read-only auditor sharing links.
- Revoke individual auditor shares without deleting original documents.
- Enforce SAS expiration policies.
- Monitor document access and storage activities.
- Automate infrastructure provisioning.
- Maintain a reusable and modular application.
- Verify document integrity.
- Automate functional and security regression testing.
- Support collaboration through Git and GitHub.

---

## 3. Technology Stack

| Technology | Purpose |
|---|---|
| Microsoft Azure | Cloud infrastructure |
| Azure Blob Storage | Document storage |
| Microsoft Entra ID | Identity and authentication |
| Azure RBAC | Resource and data authorization |
| User Delegation SAS | Temporary external access |
| Azure Monitor | Centralized monitoring |
| Log Analytics Workspace | Audit log collection and investigation |
| Data Collection Rules | Custom audit log ingestion |
| Azure Monitor Logs Ingestion API | Application audit synchronization |
| Azure CLI | Azure resource management |
| Bash / Git Bash | Infrastructure and application automation |
| Python 3 | Audit data processing |
| KQL | Audit log analysis |
| JSON | Structured configuration and data exchange |
| Git and GitHub | Version control and collaboration |
| Visual Studio Code | Development environment |
| cURL | HTTP access and security testing |
| SHA-256 | Document integrity verification |

---

## 4. System Architecture

LedgerPoint uses a modular Bash application supported by Azure-managed cloud services.

The main application, `ledgerpoint.sh`, acts as a command dispatcher that loads six dedicated operational modules.

Shared configuration, validation and application audit functions are maintained within the main application.

### 4.1 Architecture Diagram

```text
                 Authorized LedgerPoint Staff
                              |
                              v
                         Git Bash / CLI
                              |
                              v
                        ledgerpoint.sh
                      Command Dispatcher
                              |
             +----------------+----------------+
             |                                 |
             v                                 v
      Operational Modules               Shared Configuration
      -------------------               --------------------
      Upload                            Validation
      Download                          Audit Logging
      List                              ledgerpoint.env
      Delete                                   |
      Share                                    v
      Revoke                         Application Audit Log
             |                                 |
             v                                 v
          Azure CLI                     audit-monitor.sh
             |                                 |
             v                                 |
      Microsoft Entra ID                       |
         + Azure RBAC                          |
             |                                 |
             v                                 v
      Azure Blob Storage ------------> Log Analytics Workspace
             |                         -----------------------
       +-----+------+                  StorageBlobLogs
       |            |                  LedgerPointShareAudit_CL
       v            v                          |
    originals   temporary-shares              v
       |            |                  storage-audit.kql
       v            v
    Protected    Read-only HTTPS
    Master       User Delegation SAS
    Documents       |
                    v
              External Auditor
```

### 4.2 Infrastructure Deployment

The `deploy.sh` script provisions the Azure infrastructure and saves the deployment parameters locally.

```text
deploy.sh
    |
    +-- Azure Resource Group
    |
    +-- Azure Storage Account
    |       |
    |       +-- originals
    |       +-- temporary-shares
    |
    +-- Storage Security Configuration
    |
    +-- SAS Expiration Policy
    |
    +-- config/ledgerpoint.env
```

### 4.3 Modular Application Design

| Module | Script | Responsibility |
|---|---|---|
| Upload | `scripts/modules/upload/upload.sh` | Upload original documents |
| Download | `scripts/modules/download/download.sh` | Download original documents |
| List | `scripts/modules/list/list.sh` | List documents |
| Delete | `scripts/modules/delete/delete.sh` | Delete original documents |
| Share | `scripts/modules/share/share.sh` | Generate temporary auditor access |
| Revoke | `scripts/modules/revoke/revoke.sh` | Revoke individual auditor access |

### 4.4 Supporting Components

| Component | Responsibility |
|---|---|
| `scripts/deploy.sh` | Infrastructure deployment |
| `scripts/ledgerpoint.sh` | Main application and command dispatcher |
| `scripts/cleanup.sh` | Expired-share cleanup |
| `scripts/audit-monitor.sh` | Centralized audit configuration and synchronization |
| `queries/storage-audit.kql` | Unified audit report |
| `config/config.example.env` | Example configuration template |
| `config/ledgerpoint.env` | Locally generated deployment configuration |
| `tests/test-storage.sh` | Storage regression tests |
| `tests/test-sharing.sh` | Sharing and revocation tests |
| `tests/test-security.sh` | Security regression tests |

### 4.5 Architectural Benefits

- Separation of concerns.
- Improved code readability.
- Independent module maintenance.
- Simplified troubleshooting.
- Reusable infrastructure deployment.
- Reduced configuration duplication.
- Improved team collaboration.
- Automated verification.

The operational modules are loaded into the same Bash application process. They are not independently deployed microservices.

---

## 5. Azure Environment and Configuration

LedgerPoint supports independent Azure deployments.

Users provide their own Azure configuration during deployment.

| Parameter | Configuration |
|---|---|
| Azure Subscription ID | User-defined |
| Resource Group | User-defined |
| Storage Account | User-defined and globally unique |
| Azure Region | `eastus` |
| Original Container | `originals` |
| Auditor Container | `temporary-shares` |
| Log Analytics Workspace | User-defined |
| Diagnostic Setting | `ledgerpoint-storage-audit` |
| Custom Audit Table | `LedgerPointShareAudit_CL` |
| Data Collection Rule | `ledgerpoint-lifecycle-dcr` |

### 5.1 Example Deployment

The following names are examples and can be replaced with valid Azure resource names.

| Resource | Example |
|---|---|
| Resource Group | `rg-ledgerpoint-demo` |
| Storage Account | `ledgerpointdemo12345` |
| Log Analytics Workspace | `law-ledgerpoint-demo` |
| Region | `eastus` |

Storage Account names must be globally available and contain between 3 and 24 lowercase letters or numbers.

### 5.2 Shared Configuration

After successful deployment, `deploy.sh` generates:

```text
config/ledgerpoint.env
```

The generated file contains the deployment parameters:

```bash
SUBSCRIPTION_ID=your-subscription-id
RESOURCE_GROUP=your-resource-group
STORAGE_ACCOUNT=your-storage-account
LOCATION=eastus
```

Supporting scripts retrieve their Azure parameters from this file.

When required configuration is unavailable, the scripts request the missing parameters from the user.

Users with existing LedgerPoint infrastructure can configure the application without deploying another environment, provided the required resources and permissions already exist.

The generated configuration file is excluded from Git version control.

---

## 6. Security Controls

LedgerPoint implements the following security controls:

- Disabled anonymous Blob access.
- Disabled Shared Key authentication.
- HTTPS-only storage access.
- Minimum TLS version 1.2.
- Microsoft Entra authentication.
- Azure RBAC authorization.
- Private Blob containers.
- Read-only User Delegation SAS links.
- HTTPS-only SAS access.
- Explicit SAS start and expiration timestamps.
- Maximum SAS expiration policy enforcement.
- Individual temporary auditor copies.
- Explicit confirmation before destructive operations.
- Protection against accidental document overwriting.
- Application and Azure-side audit logging.
- Metadata-based expired-share cleanup.
- Git exclusions for confidential files and local configuration.

### 6.1 SAS Expiration Policy

| Setting | Value |
|---|---|
| SAS type | User Delegation SAS |
| Permission | Read-only |
| Protocol | HTTPS-only |
| Resource scope | Individual Blob |
| Minimum duration | 1 minute |
| Default duration | 15 minutes |
| Maximum duration | 60 minutes |
| Azure SAS expiration action | Block |
| Azure maximum validity interval | `0.01:00:00` |

The application rejects sharing durations outside the permitted range.

The Azure Storage SAS expiration policy is configured to block supported requests that violate the maximum validity interval.

### 6.2 Revocation Policy

Each auditor share uses a separately named temporary document copy.

When access is revoked:

1. The temporary Blob name is validated.
2. Explicit confirmation is required.
3. The corresponding temporary copy is deleted.
4. Subsequent retrieval using the sharing URL fails.
5. The original document remains intact.
6. Other independently created auditor copies remain unaffected.

### 6.3 Security Considerations

The public network endpoint remains enabled so external auditors can access documents through authorized SAS URLs.

Anonymous Blob access remains disabled.

A read-only SAS permits document retrieval but cannot prevent recipients from downloading or saving a copy.

Expiration and revocation prevent subsequent authorized retrieval but cannot recall previously downloaded documents.

SAS URLs are bearer credentials and must be shared securely.

---

## 7. Project Structure

```text
ledgerpoint-secure-storage/
├── .gitignore
├── .gitattributes
├── README.md
├── config/
│   ├── config.example.env
│   └── ledgerpoint.env
├── docs/
│   ├── architecture.md
│   ├── phase-0-design.md
│   ├── incident-report.md
│   └── security-test-results.md
├── queries/
│   └── storage-audit.kql
├── scripts/
│   ├── deploy.sh
│   ├── ledgerpoint.sh
│   ├── cleanup.sh
│   ├── audit-monitor.sh
│   └── modules/
│       ├── upload/
│       │   └── upload.sh
│       ├── download/
│       │   └── download.sh
│       ├── list/
│       │   └── list.sh
│       ├── delete/
│       │   └── delete.sh
│       ├── share/
│       │   └── share.sh
│       └── revoke/
│           └── revoke.sh
├── tests/
│   ├── test-storage.sh
│   ├── test-sharing.sh
│   └── test-security.sh
├── evidence/
│   ├── screenshots/
│   └── sanitized-logs/
├── logs/
├── samples/
└── downloads/
```

The deployment configuration, logs and download directories are generated or populated locally when required.

Local configuration, confidential documents, raw audit records and SAS credentials must not be committed to GitHub.

---

## 8. Prerequisites

The project requires:

- An active Microsoft Azure subscription.
- Azure CLI.
- Bash or Git Bash.
- Git.
- Python 3, accessible through the `python` command.
- cURL.
- Appropriate Azure management permissions.
- Appropriate Azure Blob data permissions.
- Internet connectivity.

### 8.1 Obtain the Project

Clone the LedgerPoint repository from GitHub and select the designated project branch.

Alternatively, download the repository as a ZIP file and extract it.

Execute all documented commands from the project root directory.

### 8.2 Authenticate to Azure

```bash
az login
```

Display available subscriptions:

```bash
az account list --output table
```

Retrieve the active subscription ID:

```bash
az account show --query id --output tsv
```

### 8.3 Azure Permissions

The deployment administrator requires permission to create Azure resources and assign the required RBAC roles.

Operational staff require appropriate Blob data permissions.

For the complete capstone demonstration, the deploying user can be assigned the Storage Blob Data Contributor role at Storage Account scope.

### 8.4 Azure Resource Providers

If required providers are not registered, an authorized administrator can register them:

```bash
az provider register --namespace Microsoft.Storage
az provider register --namespace Microsoft.Insights
az provider register --namespace Microsoft.OperationalInsights
```

Provider registration must complete before dependent resources can be provisioned.

---

## 9. Infrastructure Deployment

### 9.1 Validate the Deployment Script

```bash
bash -n scripts/deploy.sh
```

### 9.2 Deploy LedgerPoint

```bash
bash scripts/deploy.sh
```

The script requests:

```text
Enter Azure subscription ID:
Enter resource group name:
Enter storage account name:
```

Provide valid parameters belonging to your Azure subscription.

The script:

1. Selects the intended Azure subscription.
2. Creates the Resource Group.
3. Creates the Storage Account.
4. Configures storage security.
5. Configures the one-hour SAS expiration policy.
6. Creates the two private containers.
7. Displays the deployed security configuration.
8. Saves the deployment parameters locally.

### 9.3 Load Deployment Configuration

```bash
source config/ledgerpoint.env

export SUBSCRIPTION_ID RESOURCE_GROUP STORAGE_ACCOUNT LOCATION
```

### 9.4 Configure Blob Data Permissions

Retrieve the authenticated user's identity:

```bash
USER_ID=$(az ad signed-in-user show \
    --query id \
    --output tsv | tr -d '\r')
```

Retrieve the Storage Account resource ID:

```bash
STORAGE_ID=$(az storage account show \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RESOURCE_GROUP" \
    --query id \
    --output tsv | tr -d '\r')
```

Assign the required role:

```bash
MSYS2_ARG_CONV_EXCL='*' az role assignment create \
    --assignee-object-id "$USER_ID" \
    --assignee-principal-type User \
    --role "Storage Blob Data Contributor" \
    --scope "$STORAGE_ID" \
    --output table
```

Azure RBAC permissions may require time to propagate.

### 9.5 Verify Storage Access

```bash
bash scripts/ledgerpoint.sh list originals
```

For a newly deployed environment, the expected result is:

```json
[]
```

This indicates that the application successfully accessed the empty originals container.

### 9.6 Configure Centralized Auditing

```bash
bash scripts/audit-monitor.sh setup
```

Provide a Log Analytics Workspace name when requested.

The setup script configures:

- Log Analytics Workspace.
- Azure Blob diagnostic settings.
- Custom audit table.
- Data Collection Rule.
- Audit ingestion permissions.

For subsequent audit commands, retain the same workspace name:

```bash
export LOG_ANALYTICS_WORKSPACE="your-workspace-name"
```

Azure Storage and Azure Monitor usage may incur charges.

---

## 10. Application Commands

All operational commands are executed through `ledgerpoint.sh`.

Individual module files do not need to be executed directly.

### 10.1 Display Help

```bash
bash scripts/ledgerpoint.sh help
```

### 10.2 List Original Documents

```bash
bash scripts/ledgerpoint.sh list originals
```

### 10.3 List Temporary Auditor Copies

```bash
bash scripts/ledgerpoint.sh list temporary-shares
```

### 10.4 Create a Fictional Sample Document

```bash
mkdir -p samples

printf 'LedgerPoint fictional financial document\n' \
    > samples/example.txt
```

### 10.5 Upload a Document

```bash
bash scripts/ledgerpoint.sh upload samples/example.txt
```

Upload using a different Blob name:

```bash
bash scripts/ledgerpoint.sh upload \
    samples/example.txt financial-report.txt
```

### 10.6 Download a Document

```bash
bash scripts/ledgerpoint.sh download example.txt
```

Downloaded documents are saved in:

```text
downloads/
```

Existing local documents are protected against accidental overwriting.

### 10.7 Delete a Document

```bash
bash scripts/ledgerpoint.sh delete example.txt --confirm
```

Deletion requires explicit confirmation.

### 10.8 Create a Temporary Auditor Link

Generate a link with the default 15-minute duration:

```bash
SAS_URL="$(bash scripts/ledgerpoint.sh share example.txt)"
```

Alternatively, specify a duration:

```bash
SAS_URL="$(bash scripts/ledgerpoint.sh share example.txt 30)"
```

Execute only one sharing command for each intended auditor share.

The generated URL is stored in a shell variable to avoid unnecessarily displaying the credential.

Deliver the link privately to the intended auditor.

### 10.9 Identify the Temporary Auditor Copy

```bash
SHARE_BLOB="${SAS_URL%%\?*}"
SHARE_BLOB="${SHARE_BLOB##*/}"
```

Alternatively, list available temporary copies:

```bash
bash scripts/ledgerpoint.sh list temporary-shares
```

### 10.10 Verify Auditor Access

```bash
curl -sS -o /dev/null \
    -w 'HTTP status: %{http_code}\n' \
    "$SAS_URL"
```

Expected result:

```text
HTTP status: 200
```

### 10.11 Revoke Auditor Access

```bash
bash scripts/ledgerpoint.sh revoke "$SHARE_BLOB" --confirm
```

Verify the revoked link:

```bash
curl -sS -o /dev/null \
    -w 'HTTP status: %{http_code}\n' \
    "$SAS_URL"
```

The tested revocation mechanism returns:

```text
HTTP status: 404
```

The temporary copy is removed while the original document remains intact.

### 10.12 Clear Temporary Credentials

```bash
unset SAS_URL SHARE_BLOB
```

---

## 11. Expired-Share Cleanup

The cleanup script identifies expired temporary auditor copies using their naming convention and expiry metadata.

### 11.1 Preview Cleanup

```bash
bash scripts/cleanup.sh --dry-run
```

Dry-run mode does not delete documents.

### 11.2 Apply Cleanup

```bash
bash scripts/cleanup.sh --apply --confirm
```

The cleanup script only considers eligible documents within:

```text
temporary-shares
```

Eligible documents must:

- Begin with `auditor-`.
- Contain LedgerPoint management metadata.
- Contain a valid expiration timestamp.
- Have reached their expiration time.

The original documents are not targeted by cleanup.

Older temporary documents without the required metadata must be reviewed separately.

---

## 12. Centralized Audit Logging

LedgerPoint combines native Azure diagnostic records with application-level sharing lifecycle records.

### 12.1 Local Application Logging

Application audit events are recorded in:

```text
logs/ledgerpoint-audit.tsv
```

Records include:

- UTC timestamp.
- Actor.
- Operation.
- Target document.
- Operation result.
- Additional event details.

Complete SAS URLs and tokens must never be stored in audit logs.

### 12.2 Native Azure Diagnostic Logging

The following Azure Blob diagnostic categories are configured:

- `StorageRead`
- `StorageWrite`
- `StorageDelete`

Native storage records are collected in:

```text
StorageBlobLogs
```

These records provide visibility into operations across the Storage Account, including requests made outside the LedgerPoint application.

### 12.3 Custom Application Audit Records

Selected sharing and revocation events are synchronized with Azure Monitor.

The custom audit table is:

```text
LedgerPointShareAudit_CL
```

The Data Collection Rule processes the application records and delivers them to the Log Analytics Workspace.

### 12.4 Synchronize Audit Records

```bash
bash scripts/audit-monitor.sh sync
```

The synchronization process retains local records and tracks previously submitted events to reduce duplicate ingestion.

### 12.5 Execute and Synchronize an Operation

For example:

```bash
bash scripts/audit-monitor.sh run share example.txt 15
```

The wrapper executes the LedgerPoint operation and attempts to synchronize the associated application audit events.

### 12.6 Generate the Unified Audit Report

```bash
bash scripts/audit-monitor.sh report
```

Alternatively, save the generated query locally:

```bash
mkdir -p logs

bash scripts/audit-monitor.sh report \
    > logs/storage-audit-generated.kql
```

Open the generated query and execute it in the Logs section of the configured Log Analytics Workspace.

The query dynamically uses the configured Storage Account and available directory identity information.

### 12.7 Audit Report Coverage

| Information | Audit Source |
|---|---|
| Document upload and update | Azure Storage |
| Document listing | Azure Storage |
| Document retrieval | Azure Storage |
| Document deletion | Azure Storage |
| Document copying | Azure Storage |
| Delegation key requests | Azure Storage |
| SAS generation | Application audit |
| Sharing expiration timestamp | Application audit |
| Share revocation | Application and Azure Storage |
| Employee identity | Available Azure and application records |
| Request timestamp | Azure and application records |
| Request result | Azure and application records |
| Caller IP address | Azure Storage |
| Recorded sharing duration | Correlated lifecycle records |

### 12.8 Audit and Identity Limitations

SAS links are bearer credentials.

Azure can record SAS-authorized requests, request outcomes and available requester information. However, it cannot conclusively identify the individual possessing the link.

Successful document retrieval may represent viewing, downloading or partial-content retrieval.

Recorded sharing duration represents the observed or scheduled validity interval, not the time an auditor physically spent viewing a document.

Each independent LedgerPoint deployment should maintain separate local audit records and its own audit workspace to avoid mixing sharing lifecycle records between environments.

Azure diagnostic logging is not retroactive, and log ingestion may incur charges.

---

## 13. Automated Testing

LedgerPoint includes three automated regression test suites containing 32 tests.

The automated tests create disposable fictional documents and attempt to remove their test resources after execution.

### 13.1 Bash Syntax Validation

Validate all Bash scripts:

```bash
(
set -e

while IFS= read -r -d '' file
do
    bash -n "$file"
    echo "PASS: $file"
done < <(find scripts tests -type f -name '*.sh' -print0)

echo "SUCCESS: All Bash syntax checks passed."
)
```

### 13.2 Storage Functionality Tests

```bash
bash tests/test-storage.sh
```

The storage suite verifies:

1. Fictional document creation.
2. Document upload.
3. Blob existence.
4. Document listing.
5. Document download.
6. Document integrity.
7. Document deletion.
8. Successful deletion verification.

### 13.3 Sharing and Revocation Tests

```bash
bash tests/test-sharing.sh
```

The sharing suite verifies:

1. Fictional document creation.
2. Original document upload.
3. Secure SAS link generation.
4. Temporary auditor copy existence.
5. Authorized auditor access.
6. Rejection of unconfirmed revocation.
7. Successful revocation.
8. Temporary copy deletion.
9. Revoked link denial.
10. Original document preservation.
11. Disposable document deletion.
12. Successful cleanup verification.

### 13.4 Security Regression Tests

```bash
bash tests/test-security.sh
```

The security suite verifies:

1. Azure Storage security configuration and SAS policy settings.
2. Disposable document upload.
3. Anonymous access denial.
4. Rejection of unconfirmed deletion.
5. Original document protection.
6. Secure HTTPS SAS link generation.
7. Authorized document retrieval.
8. Unauthorized auditor deletion denial.
9. Temporary copy preservation.
10. Early access revocation.
11. Revoked link denial and original preservation.
12. Disposable document cleanup.

### 13.5 Run All Automated Regression Tests

```bash
bash tests/test-storage.sh && \
bash tests/test-sharing.sh && \
bash tests/test-security.sh
```

The next suite executes only when the preceding suite succeeds.

### 13.6 Historical Test Results

| Test Date | Storage | Sharing | Security | Total |
|---|---:|---:|---:|---:|
| November 23, 2026 | 8/8 | 12/12 | 12/12 | 32/32 |
| November 25, 2026 | 8/8 | 12/12 | 12/12 | 32/32 |
| December 3, 2026 | 8/8 | 12/12 | 12/12 | 32/32 |

### 13.7 Fresh Environment Validation — December 3, 2026

The revised LedgerPoint application was deployed and tested using newly provisioned Azure resources rather than relying on the original capstone environment.

| Validation | Result |
|---|---|
| Bash syntax validation | 13/13 passed |
| Fresh Resource Group deployment | Passed |
| Fresh Storage Account deployment | Passed |
| Private container creation | Passed |
| Storage security configuration | Passed |
| SAS expiration Block policy configuration | Passed |
| Automatic configuration generation | Passed |
| RBAC role assignment | Passed |
| Authenticated Blob access | Passed |
| Audit infrastructure setup | Completed |
| Storage regression tests | 8/8 passed |
| Sharing regression tests | 12/12 passed |
| Security regression tests | 12/12 passed |
| **Total automated regression tests** | **32/32 passed** |
| **Automated regression pass rate** | **100%** |

These results demonstrate that the revised application can provision and operate against a newly created LedgerPoint environment using configurable Azure parameters.

### 13.8 Document Integrity Verification

Document integrity was verified through file comparison using `cmp`.

Historical testing also used SHA-256 hashing to compare original and downloaded documents.

The automated storage tests confirmed that downloaded document contents matched the original uploaded contents.

### 13.9 Scope of Verification

The 32 automated tests cover the documented storage, sharing and security regression scenarios.

Natural SAS expiration, actual enforcement of out-of-policy SAS requests, expired-copy removal and centralized audit ingestion are separate verification scenarios.

---

## 14. Incident Report

The project incident report is available at:

```text
docs/incident-report.md
```

The report documents an Azure monitoring configuration failure associated with an unregistered Microsoft.Insights resource provider.

The incident highlights the importance of:

- Azure resource-provider registration.
- Infrastructure dependency verification.
- Diagnostic logging.
- Systematic troubleshooting.
- Root cause analysis.
- Corrective action documentation.
- Verification of incident resolution.

---

## 15. Known Limitations and Future Improvements

LedgerPoint is an educational cloud engineering capstone solution.

Potential production improvements include:

- Scheduled expired-share cleanup.
- More granular staff RBAC permissions.
- Dedicated external auditor identity verification.
- Automated infrastructure deployment pipelines.
- Enhanced audit record protection and retention.
- Stronger concurrency and failure recovery controls.
- Improved document viewing interfaces.
- Private endpoint connectivity where appropriate.
- Automated monitoring alerts.
- Additional disaster recovery and data retention controls.
- Account-specific custom audit record isolation.
- Further automated integration and security tests.

The current implementation is not represented as a production-certified financial document platform.

---

## 16. Demonstration Workflow

The LedgerPoint project demonstration follows this sequence:

1. Authenticate to Azure.
2. Deploy a new LedgerPoint environment.
3. Verify the Resource Group and Storage Account.
4. Verify private containers and security configurations.
5. Configure Azure RBAC.
6. Configure centralized auditing.
7. Upload a fictional document.
8. List and download the document.
9. Verify document integrity.
10. Generate a temporary auditor link.
11. Demonstrate authorized read access.
12. Demonstrate unauthorized deletion denial.
13. Revoke the temporary auditor link.
14. Confirm that the revoked link fails.
15. Verify that the original document remains intact.
16. Demonstrate SAS expiration and expired-share cleanup.
17. Synchronize application audit records.
18. Review centralized audit evidence.
19. Present automated regression test results.
20. Present the incident report and lessons learned.

Complete SAS credentials and confidential document contents must not be exposed during the demonstration.

---

## 17. Project Status

### Implementation

- Reusable Azure infrastructure deployment.
- Shared deployment configuration.
- Independent Azure environment support.
- Modular Bash application.
- Six operational document management modules.
- Private Blob containers.
- Microsoft Entra authentication.
- Azure RBAC authorization.
- Secure temporary auditor sharing.
- Individual access revocation.
- SAS expiration policy.
- Expired-share cleanup automation.
- Application audit logging.
- Azure diagnostic logging configuration.
- Custom audit ingestion infrastructure.
- Dynamic KQL audit reporting.
- Automated regression testing.
- Deployment and operational documentation.

### Latest Regression Results

| Category | Result |
|---|---|
| Bash scripts | 13/13 passed |
| Fresh infrastructure deployment | Passed |
| RBAC and storage access | Passed |
| Storage functionality | 8/8 passed |
| Sharing and revocation | 12/12 passed |
| Security regression | 12/12 passed |
| **Total automated regression tests** | **32/32 passed** |
| **Automated regression pass rate** | **100%** |

**Latest successful regression testing date: December 3, 2026.**

The LedgerPoint solution demonstrates reusable cloud infrastructure provisioning, secure document management, temporary external access, modular automation and automated security verification.

---

**TECHCRUSH Group 2 — LedgerPoint Secure Cloud File Storage System**
