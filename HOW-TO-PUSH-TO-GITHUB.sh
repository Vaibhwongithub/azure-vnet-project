# How to Push This Project to GitHub
# ====================================
# Follow these steps EXACTLY. Copy-paste each command.
# Time needed: ~10 minutes

# ── STEP 1: Install Git (if not installed) ─────────────────────────
# Windows:  https://git-scm.com/download/win  (download and install)
# Ubuntu/WSL: sudo apt-get install -y git
# macOS:    git comes with Xcode Command Line Tools

# Verify:
git --version


# ── STEP 2: Configure Git (first time only) ────────────────────────
git config --global user.name  "Your Full Name"
git config --global user.email "your-email@example.com"

# Verify:
git config --global --list


# ── STEP 3: Create the GitHub repository ──────────────────────────
# 1. Open https://github.com in your browser
# 2. Click the green "New" button (top left)
# 3. Repository name: azure-vnet-project
# 4. Description: Azure two-tier VNet with NSG isolation, Azure Bastion, nginx — Infrastructure as Code with Azure CLI + ARM templates
# 5. Visibility: Public  ← so recruiters can see it
# 6. Do NOT check "Add README" (we already have one)
# 7. Click "Create repository"
# 8. Copy the HTTPS URL shown: https://github.com/<your-username>/azure-vnet-project.git


# ── STEP 4: Set up your local folder ──────────────────────────────
# Navigate to where you want the project folder:
cd ~/Documents       # or wherever you keep projects

# Create the project folder and all subdirectories:
mkdir -p azure-vnet-project/scripts
mkdir -p azure-vnet-project/diagrams
mkdir -p azure-vnet-project/.github/workflows


# ── STEP 5: Copy all files into the folder ─────────────────────────
# Download or copy these files (from the guide you received) into:
#
#  azure-vnet-project/
#  ├── README.md
#  ├── arm-template.json
#  ├── diagrams/
#  │   └── architecture.svg
#  ├── scripts/
#  │   ├── deploy.sh
#  │   ├── teardown.sh
#  │   └── verify-nsg.sh
#  └── .github/
#      └── workflows/
#          └── validate.yml


# ── STEP 6: Initialize Git and push ────────────────────────────────
cd azure-vnet-project

# Initialize local git repo
git init

# Add all files
git add .

# Check what will be committed
git status

# Create the first commit
git commit -m "feat: Azure two-tier VNet project with NSG isolation and Azure Bastion

- VNet 10.10.0.0/16 with web (10.10.1.0/24) and db (10.10.2.0/24) subnets
- NSG rules: HTTP/HTTPS from internet to web, MySQL only from web to db
- Azure Bastion for zero-public-IP SSH access to both VMs
- nginx deployed on web VM via az vm run-command
- Both CLI deploy script and ARM template provided
- NSG verification script included
- Architecture SVG diagram
- GitHub Actions workflow for ARM template validation"

# Link to your GitHub repo (paste YOUR repo URL here)
git remote add origin https://github.com/<YOUR-USERNAME>/azure-vnet-project.git

# Rename branch to main (GitHub default)
git branch -M main

# Push!
git push -u origin main


# ── STEP 7: Verify on GitHub ────────────────────────────────────────
# Open https://github.com/<your-username>/azure-vnet-project
# You should see:
# ✅ README renders with the architecture diagram
# ✅ All files are visible in the file tree
# ✅ The GitHub Actions workflow is under .github/workflows/
# ✅ The Actions tab shows the validation workflow running


# ── STEP 8: Make your repo look great ──────────────────────────────
# On your GitHub repo page:
# 1. Click the gear icon (⚙) next to "About" (top right)
# 2. Add description: "Azure two-tier VNet with NSG isolation — IaC with Azure CLI + ARM"
# 3. Add topics (tags): azure, devops, networking, infrastructure-as-code, nsg, bastion, nginx, arm-template
# 4. Check "Use your README" for the social preview
# 5. Click Save changes


# ── COMMON ERRORS & FIXES ───────────────────────────────────────────

# Error: "remote: Repository not found"
# Fix: Check the URL in: git remote -v
#      Update with: git remote set-url origin https://github.com/CORRECT-USERNAME/azure-vnet-project.git

# Error: "Permission denied" or authentication failed
# Fix: GitHub no longer accepts passwords. Use a Personal Access Token:
#      GitHub → Settings → Developer settings → Personal access tokens → Tokens (classic)
#      → Generate new token → check "repo" scope → copy token
#      When git asks for password, paste the token instead.
#
# OR set up SSH keys (recommended):
#      ssh-keygen -t ed25519 -C "your-email@example.com"
#      cat ~/.ssh/id_ed25519.pub   # copy this
#      GitHub → Settings → SSH and GPG keys → New SSH key → paste
#      Then use: git remote set-url origin git@github.com:YOUR-USERNAME/azure-vnet-project.git

# Error: "nothing to commit"
# Fix: Make sure you ran: git add .   before: git commit

# Error: "src refspec main does not match any"
# Fix: You haven't committed yet. Run git add . && git commit -m "first commit" first.
