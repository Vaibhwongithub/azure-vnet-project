#!/bin/bash
# =============================================================================
# Teardown Script — Deletes all resources to avoid Azure charges
# Usage: ./scripts/teardown.sh [--resource-group <name>]
# =============================================================================

set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'

RESOURCE_GROUP="rg-vnet-project-prod"

while [[ $# -gt 0 ]]; do
  case $1 in
    --resource-group) RESOURCE_GROUP="$2"; shift 2 ;;
    *) shift ;;
  esac
done

echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${RED}  TEARDOWN: Will DELETE resource group: $RESOURCE_GROUP${NC}"
echo -e "${RED}  This deletes ALL resources inside it permanently.${NC}"
echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"

read -rp "Type the resource group name to confirm: " input
[[ "$input" == "$RESOURCE_GROUP" ]] || { echo -e "${YELLOW}Name mismatch. Aborting.${NC}"; exit 1; }

echo -e "${YELLOW}Deleting resource group (this takes 2-5 minutes)...${NC}"
az group delete \
  --name "$RESOURCE_GROUP" \
  --yes \
  --no-wait

echo -e "${GREEN}Deletion initiated. Resources will be removed in the background.${NC}"
echo -e "Monitor at: https://portal.azure.com/#blade/HubsExtension/BrowseResourceGroups"
