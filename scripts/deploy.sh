#!/bin/bash
# =============================================================================
# Azure VNet Project - Full Deployment Script
# Author: Your Name
# Description: Deploys a two-tier VNet (web + db) with NSG rules, VMs,
#              Azure Bastion, and nginx on the web VM.
# Usage: ./scripts/deploy.sh [--resource-group <name>] [--location <region>]
# =============================================================================

set -euo pipefail

# ─── Color output ─────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

log()   { echo -e "${BLUE}[$(date '+%H:%M:%S')]${NC} $1"; }
ok()    { echo -e "${GREEN}[OK]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# ─── Default variables ────────────────────────────────────────────
RESOURCE_GROUP="rg-vnet-project-prod"
LOCATION="eastus"
VNET_NAME="vnet-prod-eastus-001"
VNET_CIDR="10.10.0.0/16"

WEB_SUBNET_NAME="snet-web-prod"
WEB_SUBNET_CIDR="10.10.1.0/24"

DB_SUBNET_NAME="snet-db-prod"
DB_SUBNET_CIDR="10.10.2.0/24"

BASTION_SUBNET_CIDR="10.10.255.0/27"   # Azure Bastion requires /27 minimum
BASTION_NAME="bastion-prod-eastus-001"
BASTION_PIP_NAME="pip-bastion-prod-001"

NSG_WEB_NAME="nsg-web-prod-001"
NSG_DB_NAME="nsg-db-prod-001"

WEB_VM_NAME="vm-web-prod-001"
DB_VM_NAME="vm-db-prod-001"
VM_SIZE="Standard_B1s"
VM_IMAGE="Ubuntu2204"
ADMIN_USER="azureuser"

WEB_NIC_NAME="nic-web-prod-001"
DB_NIC_NAME="nic-db-prod-001"

# ─── Parse arguments ─────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case $1 in
    --resource-group) RESOURCE_GROUP="$2"; shift 2 ;;
    --location)       LOCATION="$2";       shift 2 ;;
    --admin-user)     ADMIN_USER="$2";     shift 2 ;;
    *) warn "Unknown argument: $1"; shift ;;
  esac
done

# ─── Pre-flight checks ────────────────────────────────────────────
log "Running pre-flight checks..."

if ! command -v az &>/dev/null; then
  error "Azure CLI not found. Install from: https://aka.ms/installazurecli"
fi

ACCOUNT=$(az account show --query "{name:name, id:id, user:user.name}" -o json 2>/dev/null) \
  || error "Not logged in to Azure. Run: az login"

SUBSCRIPTION=$(echo $ACCOUNT | python3 -c "import sys,json; a=json.load(sys.stdin); print(a['name'])")
SUBSCRIPTION_ID=$(echo $ACCOUNT | python3 -c "import sys,json; a=json.load(sys.stdin); print(a['id'])")
USER_NAME=$(echo $ACCOUNT | python3 -c "import sys,json; a=json.load(sys.stdin); print(a['user'])")

echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  Azure VNet Two-Tier Deployment${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "  Subscription : ${GREEN}$SUBSCRIPTION${NC}"
echo -e "  Account      : ${GREEN}$USER_NAME${NC}"
echo -e "  Resource Group: ${GREEN}$RESOURCE_GROUP${NC}"
echo -e "  Location     : ${GREEN}$LOCATION${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

read -rp "Proceed with deployment? (y/N): " confirm
[[ "$confirm" =~ ^[Yy]$ ]] || { log "Deployment cancelled."; exit 0; }

# ─── STEP 1: Resource Group ───────────────────────────────────────
log "STEP 1/9 — Creating Resource Group: $RESOURCE_GROUP"
az group create \
  --name "$RESOURCE_GROUP" \
  --location "$LOCATION" \
  --tags \
    Project="vnet-two-tier" \
    Environment="Production" \
    Owner="$USER_NAME" \
    DeployedBy="azure-cli" \
    CreatedDate="$(date -u +%Y-%m-%d)" \
  --output none
ok "Resource group created"

# ─── STEP 2: Virtual Network + Subnets ───────────────────────────
log "STEP 2/9 — Creating VNet: $VNET_NAME ($VNET_CIDR)"
az network vnet create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$VNET_NAME" \
  --address-prefix "$VNET_CIDR" \
  --location "$LOCATION" \
  --output none
ok "VNet created"

log "  Creating subnet: $WEB_SUBNET_NAME ($WEB_SUBNET_CIDR)"
az network vnet subnet create \
  --resource-group "$RESOURCE_GROUP" \
  --vnet-name "$VNET_NAME" \
  --name "$WEB_SUBNET_NAME" \
  --address-prefix "$WEB_SUBNET_CIDR" \
  --output none
ok "Web subnet created"

log "  Creating subnet: $DB_SUBNET_NAME ($DB_SUBNET_CIDR)"
az network vnet subnet create \
  --resource-group "$RESOURCE_GROUP" \
  --vnet-name "$VNET_NAME" \
  --name "$DB_SUBNET_NAME" \
  --address-prefix "$DB_SUBNET_CIDR" \
  --output none
ok "DB subnet created"

log "  Creating subnet: AzureBastionSubnet ($BASTION_SUBNET_CIDR)"
az network vnet subnet create \
  --resource-group "$RESOURCE_GROUP" \
  --vnet-name "$VNET_NAME" \
  --name "AzureBastionSubnet" \
  --address-prefix "$BASTION_SUBNET_CIDR" \
  --output none
ok "Bastion subnet created"

# ─── STEP 3: Network Security Groups ──────────────────────────────
log "STEP 3/9 — Creating NSG for Web Tier: $NSG_WEB_NAME"
az network nsg create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$NSG_WEB_NAME" \
  --location "$LOCATION" \
  --output none

# Rule 100: Allow HTTP from internet
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_WEB_NAME" \
  --name "Allow-HTTP-Inbound" \
  --priority 100 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes Internet \
  --source-port-ranges '*' \
  --destination-address-prefixes "$WEB_SUBNET_CIDR" \
  --destination-port-ranges 80 \
  --description "Allow HTTP traffic from internet to web tier" \
  --output none

# Rule 110: Allow HTTPS from internet
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_WEB_NAME" \
  --name "Allow-HTTPS-Inbound" \
  --priority 110 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes Internet \
  --source-port-ranges '*' \
  --destination-address-prefixes "$WEB_SUBNET_CIDR" \
  --destination-port-ranges 443 \
  --description "Allow HTTPS traffic from internet to web tier" \
  --output none

# Rule 120: Allow Azure Bastion (required for Bastion to reach VMs)
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_WEB_NAME" \
  --name "Allow-Bastion-SSH" \
  --priority 120 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes "$BASTION_SUBNET_CIDR" \
  --source-port-ranges '*' \
  --destination-address-prefixes "$WEB_SUBNET_CIDR" \
  --destination-port-ranges 22 \
  --description "Allow SSH from Azure Bastion subnet only" \
  --output none

# Rule 4000: Deny all other inbound (explicit)
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_WEB_NAME" \
  --name "Deny-All-Inbound" \
  --priority 4000 \
  --direction Inbound \
  --access Deny \
  --protocol '*' \
  --source-address-prefixes '*' \
  --source-port-ranges '*' \
  --destination-address-prefixes '*' \
  --destination-port-ranges '*' \
  --description "Deny all other inbound traffic" \
  --output none

ok "Web NSG created with rules: HTTP(80), HTTPS(443), Bastion-SSH, Deny-All"

log "STEP 3/9 — Creating NSG for DB Tier: $NSG_DB_NAME"
az network nsg create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$NSG_DB_NAME" \
  --location "$LOCATION" \
  --output none

# Rule 100: Allow MySQL ONLY from web subnet
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_DB_NAME" \
  --name "Allow-MySQL-From-Web" \
  --priority 100 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes "$WEB_SUBNET_CIDR" \
  --source-port-ranges '*' \
  --destination-address-prefixes "$DB_SUBNET_CIDR" \
  --destination-port-ranges 3306 \
  --description "Allow MySQL port 3306 ONLY from web subnet (10.10.1.0/24)" \
  --output none

# Rule 110: Allow Bastion to reach DB VM
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_DB_NAME" \
  --name "Allow-Bastion-SSH" \
  --priority 110 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes "$BASTION_SUBNET_CIDR" \
  --source-port-ranges '*' \
  --destination-address-prefixes "$DB_SUBNET_CIDR" \
  --destination-port-ranges 22 \
  --description "Allow SSH from Azure Bastion subnet only" \
  --output none

# Rule 4000: Deny everything else
az network nsg rule create \
  --resource-group "$RESOURCE_GROUP" \
  --nsg-name "$NSG_DB_NAME" \
  --name "Deny-All-Inbound" \
  --priority 4000 \
  --direction Inbound \
  --access Deny \
  --protocol '*' \
  --source-address-prefixes '*' \
  --source-port-ranges '*' \
  --destination-address-prefixes '*' \
  --destination-port-ranges '*' \
  --description "Deny all inbound not explicitly allowed" \
  --output none

ok "DB NSG created with rules: MySQL-from-web-only, Bastion-SSH, Deny-All"

# ─── STEP 4: Associate NSGs with Subnets ──────────────────────────
log "STEP 4/9 — Associating NSGs with subnets"
az network vnet subnet update \
  --resource-group "$RESOURCE_GROUP" \
  --vnet-name "$VNET_NAME" \
  --name "$WEB_SUBNET_NAME" \
  --network-security-group "$NSG_WEB_NAME" \
  --output none
ok "NSG $NSG_WEB_NAME -> $WEB_SUBNET_NAME"

az network vnet subnet update \
  --resource-group "$RESOURCE_GROUP" \
  --vnet-name "$VNET_NAME" \
  --name "$DB_SUBNET_NAME" \
  --network-security-group "$NSG_DB_NAME" \
  --output none
ok "NSG $NSG_DB_NAME -> $DB_SUBNET_NAME"

# ─── STEP 5: Azure Bastion ────────────────────────────────────────
log "STEP 5/9 — Creating Azure Bastion (takes ~5 minutes)"
az network public-ip create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$BASTION_PIP_NAME" \
  --sku Standard \
  --allocation-method Static \
  --location "$LOCATION" \
  --output none

az network bastion create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$BASTION_NAME" \
  --public-ip-address "$BASTION_PIP_NAME" \
  --vnet-name "$VNET_NAME" \
  --location "$LOCATION" \
  --sku Basic \
  --output none
ok "Azure Bastion deployed (no public IPs needed on VMs)"

# ─── STEP 6: NICs ─────────────────────────────────────────────────
log "STEP 6/9 — Creating Network Interface Cards"
az network nic create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$WEB_NIC_NAME" \
  --vnet-name "$VNET_NAME" \
  --subnet "$WEB_SUBNET_NAME" \
  --location "$LOCATION" \
  --output none
ok "Web NIC created (no public IP — Bastion only)"

az network nic create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$DB_NIC_NAME" \
  --vnet-name "$VNET_NAME" \
  --subnet "$DB_SUBNET_NAME" \
  --location "$LOCATION" \
  --output none
ok "DB NIC created (no public IP — Bastion only)"

# ─── STEP 7: Virtual Machines ─────────────────────────────────────
log "STEP 7/9 — Creating Web VM: $WEB_VM_NAME"
az vm create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$WEB_VM_NAME" \
  --nics "$WEB_NIC_NAME" \
  --image "$VM_IMAGE" \
  --size "$VM_SIZE" \
  --admin-username "$ADMIN_USER" \
  --generate-ssh-keys \
  --os-disk-name "osdisk-web-prod-001" \
  --storage-sku StandardSSD_LRS \
  --tags \
    Tier="web" \
    Project="vnet-two-tier" \
  --output none
ok "Web VM created: $WEB_VM_NAME"

log "STEP 7/9 — Creating DB VM: $DB_VM_NAME"
az vm create \
  --resource-group "$RESOURCE_GROUP" \
  --name "$DB_VM_NAME" \
  --nics "$DB_NIC_NAME" \
  --image "$VM_IMAGE" \
  --size "$VM_SIZE" \
  --admin-username "$ADMIN_USER" \
  --generate-ssh-keys \
  --os-disk-name "osdisk-db-prod-001" \
  --storage-sku StandardSSD_LRS \
  --tags \
    Tier="database" \
    Project="vnet-two-tier" \
  --output none
ok "DB VM created: $DB_VM_NAME"

# ─── STEP 8: Install nginx on Web VM via run-command ──────────────
log "STEP 8/9 — Installing nginx on $WEB_VM_NAME via az vm run-command"
az vm run-command invoke \
  --resource-group "$RESOURCE_GROUP" \
  --name "$WEB_VM_NAME" \
  --command-id RunShellScript \
  --scripts "
    sudo apt-get update -y
    sudo apt-get install -y nginx
    sudo systemctl enable nginx
    sudo systemctl start nginx

    # Custom index page showing server info
    sudo tee /var/www/html/index.html > /dev/null <<'EOF'
<!DOCTYPE html>
<html>
<head>
  <title>Azure VNet Project - Web Tier</title>
  <style>
    body { font-family: Arial, sans-serif; max-width: 600px; margin: 60px auto;
           background: #f0f4f8; }
    .card { background: white; padding: 32px; border-radius: 8px;
            box-shadow: 0 2px 8px rgba(0,0,0,0.1); }
    h1 { color: #0078d4; }
    .badge { background: #0078d4; color: white; padding: 4px 12px;
             border-radius: 4px; font-size: 12px; }
  </style>
</head>
<body>
  <div class='card'>
    <h1>Azure Two-Tier VNet Project</h1>
    <p><span class='badge'>WEB TIER</span></p>
    <p>Server: <strong>\$(hostname)</strong></p>
    <p>Private IP: <strong>\$(hostname -I | awk '{print \$1}')</strong></p>
    <p>Subnet: <strong>10.10.1.0/24 (snet-web-prod)</strong></p>
    <hr>
    <p>This VM is accessible via Azure Bastion only (no public IP).</p>
    <p>HTTP traffic allowed from internet on port 80.</p>
  </div>
</body>
</html>
EOF

    echo 'nginx_installed_ok'
  " \
  --output none
ok "nginx installed and running on $WEB_VM_NAME"

# ─── STEP 9: Print summary ────────────────────────────────────────
log "STEP 9/9 — Gathering deployment summary"

WEB_PRIVATE_IP=$(az vm show \
  --resource-group "$RESOURCE_GROUP" \
  --name "$WEB_VM_NAME" \
  --show-details \
  --query privateIps -o tsv)

DB_PRIVATE_IP=$(az vm show \
  --resource-group "$RESOURCE_GROUP" \
  --name "$DB_VM_NAME" \
  --show-details \
  --query privateIps -o tsv)

echo ""
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${GREEN}  DEPLOYMENT COMPLETE${NC}"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "  Resource Group : $RESOURCE_GROUP"
echo -e "  VNet           : $VNET_NAME ($VNET_CIDR)"
echo -e "  Web VM         : $WEB_VM_NAME  (Private IP: $WEB_PRIVATE_IP)"
echo -e "  DB VM          : $DB_VM_NAME   (Private IP: $DB_PRIVATE_IP)"
echo -e "  Bastion        : $BASTION_NAME"
echo ""
echo -e "${CYAN}  Next steps:${NC}"
echo -e "  1. SSH to web VM via Bastion in Azure Portal"
echo -e "  2. Verify nginx: curl http://$WEB_PRIVATE_IP"
echo -e "  3. Test NSG isolation: curl -m 3 telnet $DB_PRIVATE_IP 3306 (from web VM only)"
echo -e "  4. Run teardown: ./scripts/teardown.sh"
echo -e "${GREEN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
