#!/usr/bin/env bash
# Run from this contribution's root in Git Bash. No SAS URLs or tokens are uploaded.
set -euo pipefail
export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*'
# Load deployment configuration

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_ROOT"

CONFIG_FILE="$PROJECT_ROOT/config/ledgerpoint.env"

if [[ -f "$CONFIG_FILE" ]]; then
    source "$CONFIG_FILE"
fi

# Request missing parameters

if [[ -z "${SUBSCRIPTION_ID:-}" ]]; then
    read -rp "Enter Azure subscription ID: " SUBSCRIPTION_ID
fi

if [[ -z "${RESOURCE_GROUP:-}" ]]; then
    read -rp "Enter resource group name: " RESOURCE_GROUP
fi

if [[ -z "${STORAGE_ACCOUNT:-}" ]]; then
    read -rp "Enter storage account name: " STORAGE_ACCOUNT
fi

if [[ -z "${LOG_ANALYTICS_WORKSPACE:-}" ]]; then
    read -rp "Enter Log Analytics workspace name: " LOG_ANALYTICS_WORKSPACE
fi

az account set --subscription "$SUBSCRIPTION_ID"

export SUBSCRIPTION_ID RESOURCE_GROUP STORAGE_ACCOUNT
export LOG_ANALYTICS_WORKSPACE

RG="$RESOURCE_GROUP"
WS="$LOG_ANALYTICS_WORKSPACE"
RULE=ledgerpoint-lifecycle-dcr
TABLE=LedgerPointShareAudit_CL
STREAM=Custom-LedgerPointShareAudit
API=2024-03-11
TMP=$(mktemp -d .audit-monitor.XXXXXX)
trap 'rm -rf "$TMP"' EXIT
[[ -f scripts/ledgerpoint.sh && -f queries/storage-audit.kql ]] || { echo 'Run from the LedgerPoint contribution root.' >&2; exit 1; }
workspace_id() { az monitor log-analytics workspace show -g "$RG" -n "$WS" --query id -o tsv | tr -d '\r'; }
rule_id() { printf '%s/providers/Microsoft.Insights/dataCollectionRules/%s' "${1%/providers/*}" "$RULE"; }
setup() {
  local ws location dcr oid storage_id

  # Retrieve the storage account location
  location=$(az storage account show \
      --name "$STORAGE_ACCOUNT" \
      --resource-group "$RG" \
      --query location \
      --output tsv | tr -d '\r')

  # Create or reuse Log Analytics workspace
  az monitor log-analytics workspace create \
      --resource-group "$RG" \
      --workspace-name "$WS" \
      --location "$location" \
      --output none

  ws=$(workspace_id)
  # Retrieve storage account resource ID

storage_id=$(az storage account show \
    --name "$STORAGE_ACCOUNT" \
    --resource-group "$RG" \
    --query id \
    --output tsv | tr -d '\r')

# Enable Azure Blob diagnostic logging

az monitor diagnostic-settings create \
    --name ledgerpoint-storage-audit \
    --resource "$storage_id/blobServices/default" \
    --workspace "$ws" \
    --export-to-resource-specific true \
    --logs '[
        {"category":"StorageRead","enabled":true},
        {"category":"StorageWrite","enabled":true},
        {"category":"StorageDelete","enabled":true}
    ]' \
    --output none
  location=$(az monitor log-analytics workspace show -g "$RG" -n "$WS" --query location -o tsv | tr -d '\r')
  dcr=$(rule_id "$ws")
  python - "$TMP" "$ws" "$location" <<'PY'
import json,sys,pathlib
p=pathlib.Path(sys.argv[1]); ws,loc=sys.argv[2:]
cols=[{'name':n,'type':'datetime'} for n in ('TimeGenerated','EventTime')]+[{'name':n,'type':'string'} for n in ['EventId','Actor','Operation','Target','Result']]+[{'name':'Expiry','type':'datetime'}]
(p/'table.json').write_text(json.dumps({'properties':{'schema':{'name':'LedgerPointShareAudit_CL','columns':cols}}}))
(p/'dcr.json').write_text(json.dumps({'location':loc,'kind':'Direct','properties':{'streamDeclarations':{'Custom-LedgerPointShareAudit':{'columns':cols}},'destinations':{'logAnalytics':[{'workspaceResourceId':ws,'name':'workspace'}]},'dataFlows':[{'streams':['Custom-LedgerPointShareAudit'],'destinations':['workspace'],'transformKql':'source','outputStream':'Custom-LedgerPointShareAudit_CL'}]}}))
PY
  az rest --method put --url "https://management.azure.com${ws}/tables/${TABLE}?api-version=2022-10-01" --body "@$TMP/table.json" -o none
  # The table can take a moment to become usable by the DCR.
  for i in {1..12}; do
    state=$(az rest --method get --url "https://management.azure.com${ws}/tables/${TABLE}?api-version=2022-10-01" --query properties.provisioningState -o tsv | tr -d '\r')
    [[ "$state" == Succeeded ]] && break
    sleep 5
  done
  [[ "$state" == Succeeded ]] || { echo "Table state: $state; rerun setup later." >&2; return 1; }
  az rest --method put --url "https://management.azure.com${dcr}?api-version=${API}" --body "@$TMP/dcr.json" -o none
  oid=$(az ad signed-in-user show --query id -o tsv | tr -d '\r')
  [[ -n "$oid" ]] || return 1
  if [[ $(az role assignment list --assignee "$oid" --scope "$dcr" --query "[?roleDefinitionName=='Monitoring Metrics Publisher'] | length(@)" -o tsv | tr -d '\r') == 0 ]]; then
    az role assignment create --assignee-object-id "$oid" --assignee-principal-type User --role 'Monitoring Metrics Publisher' --scope "$dcr" -o none
  fi
  echo 'Custom table and ingestion rule configured. RBAC propagation may take a few minutes.'
}
sync_logs() {
  local ws dcr endpoint immutable token count
  [[ -f logs/ledgerpoint-audit.tsv ]] || { echo 'No local audit log found.' >&2; return 1; }
  mkdir -p logs
  python - "$TMP" <<'PY'
import csv,datetime,hashlib,json,pathlib,re,sys
p=pathlib.Path(sys.argv[1]); state=pathlib.Path('logs/.azure-audit-sent')
sent=set(state.read_text().splitlines()) if state.exists() else set()
records=[]; ids=set()
with open('logs/ledgerpoint-audit.tsv',encoding='utf-8-sig',newline='') as f:
    for r in csv.DictReader(f,delimiter='\t'):
        if not {'timestamp_utc','actor','operation','target','result','details'} <= r.keys():
            raise SystemExit('Unexpected audit TSV header; no data sent.')
        op=(r['operation'] or '').lower(); result=(r['result'] or '').upper(); target=r['target'] or ''
        if op not in ('share-copy','revoke','revoke-copy'): continue
        # Do not upload URLs, credentials or arbitrary details.
        if not target or '://' in target or '?' in target or 'sig=' in target.lower(): continue
        expiry=re.search(r'\bexpiry=(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ)',r['details'] or '')
        ts=(r['timestamp_utc'] or '').strip()
        try: dt=datetime.datetime.fromisoformat(ts.replace('Z','+00:00'))
        except ValueError: raise SystemExit('Unexpected timestamp format: inspect the local audit log.')
        if dt.tzinfo is None: dt=dt.replace(tzinfo=datetime.timezone.utc)
        rec={'EventTime':dt.astimezone(datetime.timezone.utc).isoformat(),'Actor':r['actor'] or '', 'Operation':'share-copy' if op=='share-copy' else 'revoke','Target':target,'Result':result,'Expiry':expiry.group(1) if expiry else None}
        eventid=hashlib.sha256(json.dumps(rec,sort_keys=True).encode()).hexdigest()
        if eventid in sent or eventid in ids: continue
        rec['EventId']=eventid; rec['TimeGenerated']=datetime.datetime.now(datetime.timezone.utc).isoformat(); records.append(rec); ids.add(eventid)
# Keep requests below ingestion limits, even if importing many historical rows.
for i in range(0,len(records),100):
    batch=records[i:i+100]; (p/f'batch-{i:08}.json').write_text(json.dumps(batch)); (p/f'batch-{i:08}.ids').write_text(''.join(r['EventId']+'\n' for r in batch))
(p/'count').write_text(str(len(records)))
PY
  count=$(cat "$TMP/count")
  [[ "$count" != 0 ]] || { echo 'No new share/revoke audit events to upload.'; return 0; }
  ws=$(workspace_id); dcr=$(rule_id "$ws")
  endpoint=$(az rest --method get --url "https://management.azure.com${dcr}?api-version=${API}" --query properties.endpoints.logsIngestion -o tsv | tr -d '\r')
  immutable=$(az rest --method get --url "https://management.azure.com${dcr}?api-version=${API}" --query properties.immutableId -o tsv | tr -d '\r')
  [[ "$endpoint" == https://* && -n "$immutable" ]] || { echo 'DCR ingestion endpoint not ready.' >&2; return 1; }
  token=$(az account get-access-token --resource https://monitor.azure.com/ --query accessToken -o tsv | tr -d '\r')
  for batch in "$TMP"/batch-*.json; do
    curl --fail --silent --show-error --request POST --header "Authorization: Bearer $token" --header 'Content-Type: application/json' --data-binary "@$batch" "${endpoint%/}/dataCollectionRules/$immutable/streams/$STREAM?api-version=2023-01-01" >/dev/null || { echo 'Ingestion failed. Local log is preserved; rerun sync after checking RBAC.' >&2; return 1; }
    cat "${batch%.json}.ids" >> logs/.azure-audit-sent
  done
  echo "Sent $count share/revoke audit events to Azure Monitor."
}
report() {
  # Names are fetched privately at runtime, never committed to Git.
  if ! az ad user list --query '[].{id:id,name:displayName,upn:userPrincipalName,mail:mail,otherMails:otherMails}' -o json > "$TMP/users.json"; then printf '[]' > "$TMP/users.json"; echo 'Directory lookup unavailable; using native identifiers.' >&2; fi
  python - "$TMP/users.json" <<'PY'
import json,sys,pathlib,re
users=json.load(open(sys.argv[1],encoding='utf-8-sig')); names={}; emails={}; ambiguous=set()
for u in users:
    upn=u.get('upn') or ''
    # B2B guest UPNs encode the external address; only use a derived alias
    # when no explicit mail is available. Ambiguous aliases are discarded.
    guest=re.match(r'^(.*)_([^_]+)#ext#@',upn,re.I)
    alias=(guest.group(1)+'@'+guest.group(2)) if guest else ''
    preferred=u.get('mail') or alias or upn
    for key in [u.get('id'),upn,u.get('mail'),*(u.get('otherMails') or []),alias]:
        if key:
            k=key.lower()
            name=u.get('name') or key
            if k in names and (names[k]!=name or emails[k]!=preferred):
                ambiguous.add(k)
            names[k]=name
            emails[k]=preferred
for k in ambiguous:
    names.pop(k,None); emails.pop(k,None)
q=pathlib.Path('queries/storage-audit.kql').read_text()
import os
q = q.replace('__STORAGE_ACCOUNT__', os.environ['STORAGE_ACCOUNT'])
print(q.replace('__NAMES__',json.dumps(names,ensure_ascii=True)).replace('__EMAILS__',json.dumps(emails,ensure_ascii=True)))
PY
}
case "${1:-}" in
  setup) setup ;;
  sync) sync_logs ;;
  report) report ;;
  run) shift; rc=0; bash scripts/ledgerpoint.sh "$@" || rc=$?; sync_logs || { echo 'Audit sync failed; rerun sync.' >&2; exit 1; }; exit "$rc" ;;
  *) echo 'Usage: bash scripts/audit-monitor.sh {setup|sync|report|run <ledgerpoint arguments>}' >&2; exit 2 ;;
esac
