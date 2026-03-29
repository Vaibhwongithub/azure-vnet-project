# Azure Two-Tier VNet Architecture Project

[![Azure](https://img.shields.io/badge/Azure-Cloud-0078D4?logo=microsoftazure&logoColor=white)](https://azure.microsoft.com)
[![IaC](https://img.shields.io/badge/IaC-Azure%20CLI%20%2B%20ARM-CA5010?logo=json&logoColor=white)](./arm-template.json)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Status](https://img.shields.io/badge/Status-Complete-brightgreen)](.)

A production-grade Azure networking project demonstrating secure multi-tier architecture with NSG-enforced isolation, Azure Bastion for zero-public-IP access, and Infrastructure as Code via both Azure CLI and ARM templates.

---

## Architecture

![Architecture Diagram](./diagrams/architecture.svg)

### What was built

| Resource | Name | Purpose |
|---|---|---|
| Resource Group | `rg-vnet-project-prod` | Container for all resources |
| Virtual Network | `vnet-prod-eastus-001` | Private network `10.10.0.0/16` |
| Web Subnet | `snet-web-prod` | `10.10.1.0/24` — public-facing tier |
| DB Subnet | `snet-db-prod` | `10.10.2.0/24` — isolated data tier |
| Bastion Subnet | `AzureBastionSubnet` | `10.10.255.0/27` — required by Azure |
| NSG (Web) | `nsg-web-prod-001` | Allow HTTP/HTTPS from internet |
| NSG (DB) | `nsg-db-prod-001` | Allow MySQL only from web subnet |
| Web VM | `vm-web-prod-001` | Ubuntu 22.04, B1s, runs nginx |
| DB VM | `vm-db-prod-001` | Ubuntu 22.04, B1s, isolated |
| Azure Bastion | `bastion-prod-eastus-001` | Secure SSH — no public IP on VMs |

---

## Security Design

### NSG Rules — Web Tier (`nsg-web-prod-001`)

| Priority | Rule Name | Direction | Source | Port | Action |
|---|---|---|---|---|---|
| 100 | Allow-HTTP-Inbound | Inbound | Internet | 80 | **Allow** |
| 110 | Allow-HTTPS-Inbound | Inbound | Internet | 443 | **Allow** |
| 120 | Allow-Bastion-SSH | Inbound | `10.10.255.0/27` | 22 | **Allow** |
| 4000 | Deny-All-Inbound | Inbound | * | * | **Deny** |

### NSG Rules — DB Tier (`nsg-db-prod-001`)

| Priority | Rule Name | Direction | Source | Port | Action |
|---|---|---|---|---|---|
| 100 | Allow-MySQL-From-Web | Inbound | `10.10.1.0/24` | 3306 | **Allow** |
| 110 | Allow-Bastion-SSH | Inbound | `10.10.255.0/27` | 22 | **Allow** |
| 4000 | Deny-All-Inbound | Inbound | * | * | **Deny** |

> **Key security principle:** The database VM has no public IP and is unreachable from the internet. Only the web VM (identified by subnet CIDR `10.10.1.0/24`) can reach MySQL port 3306. SSH to both VMs is exclusively through Azure Bastion — no jump boxes, no bastion hosts, no open SSH ports to the internet.

---

## Repository Structure

```
azure-vnet-project/
├── README.md                   ← You are here
├── arm-template.json           ← Full ARM template (deploy with one command)
├── diagrams/
│   └── architecture.svg        ← Architecture diagram
└── scripts/
    ├── deploy.sh               ← Full Azure CLI deployment script
    ├── teardown.sh             ← Clean up all resources
    └── verify-nsg.sh           ← Validate NSG rules post-deployment
```

---

## Prerequisites

- Azure CLI ≥ 2.50: [Install guide](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)
- An Azure subscription (free tier works — stop VMs when not in use!)
- Bash shell (Linux/macOS/WSL)

```bash
# Verify Azure CLI
az --version

# Log in
az login

# Set your subscription (if you have multiple)
az account set --subscription "<your-subscription-name>"
```

---

## Deployment

### Option A — Azure CLI Script (recommended for learning)

The CLI script deploys step-by-step with clear output so you can see exactly what each command does.

```bash
# Clone the repo
git clone https://github.com/<your-username>/azure-vnet-project.git
cd azure-vnet-project

# Make scripts executable
chmod +x scripts/*.sh

# Deploy (interactive — confirms before creating resources)
./scripts/deploy.sh

# With custom options
./scripts/deploy.sh --resource-group rg-my-test --location westus2
```

**What the script does, in order:**

1. Creates the Resource Group with tags
2. Creates the VNet and 3 subnets (web, db, bastion)
3. Creates and configures both NSGs with all security rules
4. Associates NSGs with their subnets
5. Creates Azure Bastion (takes ~5 min)
6. Creates NICs (no public IPs)
7. Creates both VMs attached to correct subnets
8. Installs nginx on the web VM via `az vm run-command`
9. Prints a summary with private IPs

### Option B — ARM Template (one command deploy)

```bash
# Generate an SSH key if you don't have one
ssh-keygen -t rsa -b 4096 -f ~/.ssh/azure_vnet_key

# Deploy ARM template
az group create --name rg-vnet-project-prod --location eastus

az deployment group create \
  --resource-group rg-vnet-project-prod \
  --template-file arm-template.json \
  --parameters adminPublicKey="$(cat ~/.ssh/azure_vnet_key.pub)"

# View outputs (private IPs, bastion name)
az deployment group show \
  --resource-group rg-vnet-project-prod \
  --name arm-template \
  --query properties.outputs
```

---

## Post-Deployment Validation

### 1. Verify NSG rules are correctly applied

```bash
./scripts/verify-nsg.sh rg-vnet-project-prod
```

Expected output:
```
Web NSG (nsg-web-prod-001):
  [PASS] HTTP port 80 allowed from internet
  [PASS] HTTPS port 443 allowed from internet
  [PASS] SSH port 22 allowed from Bastion subnet only
  [PASS] Explicit deny-all at priority 4000

DB NSG (nsg-db-prod-001):
  [PASS] MySQL port 3306 allowed from web subnet (10.10.1.0/24)
  [PASS] SSH port 22 allowed from Bastion subnet only
  [PASS] Explicit deny-all at priority 4000
```

### 2. SSH to Web VM via Azure Bastion

```
Azure Portal → Virtual Machines → vm-web-prod-001
→ Connect → Bastion
→ Username: azureuser
→ Authentication type: SSH Private Key
→ Upload your private key → Connect
```

> No terminal client needed. Bastion opens a browser-based SSH session. The VM has no public IP — it is only reachable through Bastion.

### 3. Verify nginx is running

```bash
# Inside the web VM (after Bastion SSH):
systemctl status nginx
curl http://localhost
```

### 4. Test NSG isolation (from inside the web VM)

```bash
# From web VM: test MySQL port is reachable on DB VM
# Replace 10.10.2.4 with your actual DB VM private IP
nc -zv 10.10.2.4 3306
# Expected: Connection succeeded (NSG allows web→db:3306)

# From web VM: test internet cannot reach DB VM directly
nc -zv 10.10.2.4 22
# Expected: Connection refused (not from internet — NSG blocks it)
```

### 5. Effective security rules check

```bash
# Show all effective NSG rules on the web VM's NIC
az network nic show-effective-nsg \
  --resource-group rg-vnet-project-prod \
  --name nic-web-prod-001 \
  --output table
```

---

## Key Azure CLI Commands Used

### NSG Creation (the core of this project)

```bash
# Create NSG
az network nsg create \
  --resource-group rg-vnet-project-prod \
  --name nsg-web-prod-001 \
  --location eastus

# Allow HTTP from internet
az network nsg rule create \
  --resource-group rg-vnet-project-prod \
  --nsg-name nsg-web-prod-001 \
  --name "Allow-HTTP-Inbound" \
  --priority 100 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes Internet \
  --destination-port-ranges 80

# Allow MySQL ONLY from web subnet
az network nsg rule create \
  --resource-group rg-vnet-project-prod \
  --nsg-name nsg-db-prod-001 \
  --name "Allow-MySQL-From-Web" \
  --priority 100 \
  --direction Inbound \
  --access Allow \
  --protocol Tcp \
  --source-address-prefixes 10.10.1.0/24 \
  --destination-port-ranges 3306

# Associate NSG with subnet
az network vnet subnet update \
  --resource-group rg-vnet-project-prod \
  --vnet-name vnet-prod-eastus-001 \
  --name snet-web-prod \
  --network-security-group nsg-web-prod-001
```

### Install nginx remotely (no SSH needed)

```bash
az vm run-command invoke \
  --resource-group rg-vnet-project-prod \
  --name vm-web-prod-001 \
  --command-id RunShellScript \
  --scripts "sudo apt-get update -y && sudo apt-get install -y nginx && sudo systemctl enable nginx"
```

---

## Cost Management

> ⚠️ Always deallocate or delete resources when not in use. Azure Bastion alone costs ~$0.19/hour.

```bash
# Stop (deallocate) VMs to stop compute charges
az vm deallocate --resource-group rg-vnet-project-prod --name vm-web-prod-001
az vm deallocate --resource-group rg-vnet-project-prod --name vm-db-prod-001

# Full teardown (deletes everything)
./scripts/teardown.sh
```

**Estimated cost while running:** ~$0.30–$0.40/hour (2x B1s VMs + Bastion). Two B1s VMs are covered by Azure free tier (750 hours/month each for the first 12 months).

---

## Concepts Demonstrated

| Concept | Where it applies |
|---|---|
| VNet + Subnet design | Separate CIDR blocks for web and DB tiers |
| NSG rule priority | Lower number = evaluated first. Explicit deny-all at 4000 |
| Defense in depth | NSG on subnet + no public IP on VM + Bastion |
| Principle of least privilege | DB NSG allows ONLY web subnet on ONLY port 3306 |
| Infrastructure as Code | Bash script + ARM template — no portal clicks for NSG rules |
| Zero-trust networking | No resource is publicly accessible except Bastion's public IP |
| Azure Bastion | Browser-based SSH without exposing port 22 to internet |

---

## What I Learned / Interview Talking Points

- **Why subnet-level NSGs?** A subnet NSG protects ALL resources in that subnet, not just individual VMs. If more DB VMs are added later, they're automatically protected by the same NSG.
- **Why source address prefix `10.10.1.0/24` for the MySQL rule instead of the VM's IP?** VM private IPs can change after deallocation. Using the subnet CIDR is more resilient and also protects future VMs added to the web subnet.
- **Why no public IP on either VM?** Reduces attack surface to zero. There is nothing for an attacker to probe or scan. Bastion is the only entry point and it requires Azure AD authentication.
- **Why explicit deny-all at priority 4000?** Azure has implicit deny-all by default, but an explicit rule makes the intent clear and shows in audit logs. It's a defense-in-depth best practice.

---

## License

MIT — free to use, modify, and learn from.
