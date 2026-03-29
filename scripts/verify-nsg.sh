#!/bin/bash
# =============================================================================
# verify-nsg.sh — Validates that NSG rules are correctly applied
# Run this after deployment to confirm security posture
# =============================================================================

set -euo pipefail

GREEN='\033[0;32m'; RED='\033[0;31m'; CYAN='\033[0;36m'; NC='\033[0m'
PASS="${GREEN}[PASS]${NC}"; FAIL="${RED}[FAIL]${NC}"

RESOURCE_GROUP="${1:-rg-vnet-project-prod}"
NSG_WEB="nsg-web-prod-001"
NSG_DB="nsg-db-prod-001"

echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  NSG Rule Verification Report${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

check_rule() {
  local nsg=$1 rule=$2 expected_access=$3 description=$4
  actual=$(az network nsg rule show \
    --resource-group "$RESOURCE_GROUP" \
    --nsg-name "$nsg" \
    --name "$rule" \
    --query access -o tsv 2>/dev/null || echo "NOT_FOUND")
  if [[ "$actual" == "$expected_access" ]]; then
    echo -e "$PASS $description"
  else
    echo -e "$FAIL $description (expected: $expected_access, got: $actual)"
  fi
}

echo "Web NSG ($NSG_WEB):"
check_rule "$NSG_WEB" "Allow-HTTP-Inbound"  "Allow" "  HTTP port 80 allowed from internet"
check_rule "$NSG_WEB" "Allow-HTTPS-Inbound" "Allow" "  HTTPS port 443 allowed from internet"
check_rule "$NSG_WEB" "Allow-Bastion-SSH"   "Allow" "  SSH port 22 allowed from Bastion subnet only"
check_rule "$NSG_WEB" "Deny-All-Inbound"    "Deny"  "  Explicit deny-all at priority 4000"

echo ""
echo "DB NSG ($NSG_DB):"
check_rule "$NSG_DB" "Allow-MySQL-From-Web" "Allow" "  MySQL port 3306 allowed from web subnet (10.10.1.0/24)"
check_rule "$NSG_DB" "Allow-Bastion-SSH"    "Allow" "  SSH port 22 allowed from Bastion subnet only"
check_rule "$NSG_DB" "Deny-All-Inbound"     "Deny"  "  Explicit deny-all at priority 4000"

echo ""
echo -e "${CYAN}Subnet associations:${NC}"
WEB_NSG=$(az network vnet subnet show -g "$RESOURCE_GROUP" \
  --vnet-name vnet-prod-eastus-001 --name snet-web-prod \
  --query networkSecurityGroup.id -o tsv 2>/dev/null | rev | cut -d'/' -f1 | rev)
DB_NSG=$(az network vnet subnet show -g "$RESOURCE_GROUP" \
  --vnet-name vnet-prod-eastus-001 --name snet-db-prod \
  --query networkSecurityGroup.id -o tsv 2>/dev/null | rev | cut -d'/' -f1 | rev)

[[ "$WEB_NSG" == "$NSG_WEB" ]] \
  && echo -e "$PASS Web subnet associated with $NSG_WEB" \
  || echo -e "$FAIL Web subnet not associated correctly (got: $WEB_NSG)"

[[ "$DB_NSG" == "$NSG_DB" ]] \
  && echo -e "$PASS DB subnet associated with $NSG_DB" \
  || echo -e "$FAIL DB subnet not associated correctly (got: $DB_NSG)"

echo ""
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
