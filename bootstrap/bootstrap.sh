#!/bin/bash

# AWS Cybersecurity Playground bootstrap.
# Lays templates/aws out as projects/<name>/ (FILE_MAPPING_* below), applies the
# bootstrap stack (state bucket, domain admin secret) and writes the lab's
# backend.tf and terraform.tfvars. Then: cd projects/<name> && ./deploy.sh;
# remove everything with ./destroy.sh.
#
# Usage: bash bootstrap/bootstrap.sh            create a project
#        bash bootstrap/bootstrap.sh --update   copy the templates into an existing
#                                               project again (after a template
#                                               change); settings, backend and the
#                                               bootstrap stack are left alone

set -e  # Exit on any error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration variables
PROJECT_NAME="${CYBERSEC_PLAYGROUND_PROJECT:-aws-cybersec-lab}"
AWS_REGION="${CYBERSEC_PLAYGROUND_AWS_REGION:-eu-west-1}"
DOMAIN_ADMIN_PASSWORD="${CYBERSEC_PLAYGROUND_DOMAIN_ADMIN_PASSWORD:-}"
DOMAIN_NAME="${CYBERSEC_PLAYGROUND_DOMAIN_NAME:-cybersec.local}"
MANAGEMENT_IP="${CYBERSEC_PLAYGROUND_MANAGEMENT_IP:-}"
OWNER="${CYBERSEC_PLAYGROUND_OWNER:-$(whoami)}"
VPN_USERNAME="${CYBERSEC_PLAYGROUND_VPN_USERNAME:-cybersec-vpnuser}"

# File mapping for organizing Terraform files
FILE_MAPPING_KEYS=(
	# Bootstrap files
	"bootstrap-main.tf"
	"bootstrap-variables.tf"
	"bootstrap-outputs.tf"
	# Main files (use updated versions with Secrets Manager)
	"main.tf"
	"variables.tf"
	"outputs.tf"
	# Network module
	"network-main.tf"
	"network-variables.tf"
	"network-outputs.tf"
	# Security module
	"security-main.tf"
	"security-variables.tf"
	"security-outputs.tf"
	# pfSense module
	"pfsense-main.tf"
	"pfsense-variables.tf"
	"pfsense-outputs.tf"
	"pfsense-config.php.tftpl"
	"openvpn-client.ovpn.tftpl"
	"pfsense-wait.sh"
	# JuiceShop module
	"juiceshop-main.tf"
	"juiceshop-variables.tf"
	"juiceshop-outputs.tf"
	"juiceshop-setup.sh.tftpl"
	# Windows module
	"windows-main.tf"
	"windows-variables.tf"
	"windows-outputs.tf"
	"windows-dc-setup.ps1.tftpl"
	"windows-client-setup.ps1.tftpl"
	# Lab scripts
	"lab-deploy.sh"
	"lab-destroy.sh"
	# Documentation
	"README.md"
	"DEPLOYMENT_GUIDE.md"
)

FILE_MAPPING_VALUES=(
	# Bootstrap files
	"bootstrap/main.tf"
	"bootstrap/variables.tf"
	"bootstrap/outputs.tf"
	# Main files (updated versions with Secrets Manager)
	"main.tf"
	"variables.tf"
	"outputs.tf"
	# Network module
	"modules/network/main.tf"
	"modules/network/variables.tf"
	"modules/network/outputs.tf"
	# Security module
	"modules/security/main.tf"
	"modules/security/variables.tf"
	"modules/security/outputs.tf"
	# pfSense module
	"modules/pfsense/main.tf"
	"modules/pfsense/variables.tf"
	"modules/pfsense/outputs.tf"
	"modules/pfsense/scripts/pfsense-config.php"
	"modules/pfsense/scripts/openvpn-client.ovpn"
	"modules/pfsense/scripts/wait-for-ssh.sh"
	# JuiceShop module
	"modules/juiceshop/main.tf"
	"modules/juiceshop/variables.tf"
	"modules/juiceshop/outputs.tf"
	"modules/juiceshop/scripts/juiceshop-setup.sh"
	# Windows module
	"modules/windows/main.tf"
	"modules/windows/variables.tf"
	"modules/windows/outputs.tf"
	"modules/windows/scripts/dc-setup.ps1"
	"modules/windows/scripts/client-setup.ps1"
	# Lab scripts
	"deploy.sh"
	"destroy.sh"
	# Documentation
	"README.md"
	"docs/DEPLOYMENT_GUIDE.md"
)

get_file_mapping() {
  local key="$1"
  for i in "${!FILE_MAPPING_KEYS[@]}"; do
    if [[ "${FILE_MAPPING_KEYS[i]}" == "$key" ]]; then
      echo "${FILE_MAPPING_VALUES[i]}"
      return 0
    fi
  done
  echo ""
  return 1
}


# Function to print colored output
print_status() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Function to get user's public IP
get_public_ip() {
    if [ -z "$MANAGEMENT_IP" ]; then
        print_status "Detecting your public IP address..."
        MANAGEMENT_IP=$(curl -s https://api.ipify.org 2>/dev/null || curl -s https://icanhazip.com 2>/dev/null | tr -d '\n')
        if [ -n "$MANAGEMENT_IP" ]; then
            print_success "Detected public IP: $MANAGEMENT_IP"
            read -p "Use this IP for management access? (y/N): " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                read -p "Enter your public IP address: " MANAGEMENT_IP
            fi
        else
            print_warning "Could not detect public IP automatically"
            read -p "Enter your public IP address for management access: " MANAGEMENT_IP
        fi
    fi
    local octet ip_ok="true"
    if [[ "$MANAGEMENT_IP" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
        for octet in ${MANAGEMENT_IP//./ }; do
            ((10#$octet <= 255)) || ip_ok="false"
        done
    else
        ip_ok="false"
    fi
    if [[ "$ip_ok" != "true" ]]; then
        print_error "Not an IPv4 address: '$MANAGEMENT_IP'. Set CYBERSEC_PLAYGROUND_MANAGEMENT_IP and run again."
        exit 1
    fi
}

# Function to check prerequisites
check_prerequisites() {
    print_status "Checking prerequisites..."
    
    local missing_tools=()
    
    # Check AWS CLI
    if ! command -v aws &> /dev/null; then
        missing_tools+=("aws-cli")
    elif ! aws sts get-caller-identity &> /dev/null; then
        print_error "AWS CLI is installed but not configured properly"
        echo "Please run 'aws configure' to set up your credentials"
        exit 1
    fi
    
    # Check Terraform
    if ! command -v terraform &> /dev/null; then
        missing_tools+=("terraform")
    fi
    
    # Check jq (for JSON parsing)
    if ! command -v jq &> /dev/null; then
        missing_tools+=("jq")
    fi
    
    # Check curl
    if ! command -v curl &> /dev/null; then
        missing_tools+=("curl")
    fi
    
    if [ ${#missing_tools[@]} -ne 0 ]; then
        print_error "Missing required tools: ${missing_tools[*]}"
        echo "Please install the missing tools and try again"
        exit 1
    fi
    
    local account_id
    account_id=$(aws sts get-caller-identity --output text --query 'Account')
    print_success "Prerequisites check passed. AWS Account ID: $account_id"
}

# Function to generate secure password
generate_password() {
    if [ -z "$DOMAIN_ADMIN_PASSWORD" ]; then
        print_status "Generating secure domain administrator password..."
        # Generate a complex password that meets Windows requirements
        DOMAIN_ADMIN_PASSWORD="CyberSec$(openssl rand -base64 20 | tr -d "=+/!" | cut -c1-8)!"
        print_success "Password generated. It will be stored securely in AWS Secrets Manager."
    fi
}

# Function to create directory structure
create_directory_structure() {
    print_status "Boostrap basename: $(dirname "$0")"
    # Define a marker file or condition that identifies the expected directory
    marker="templates"

    # Check if the marker exists in the current directory
    if [[ -d "$marker" ]]; then
        print_status "Working in current directory: $(pwd)"
    else
	if [[ "$(dirname "$0")" == "." ]]; then
            print_warning "Marker not found in $(pwd). Going up one level."
            cd ..
            print_status "Now in: $(pwd)"
        else
            print_warning "Directory $marker does not exists. No folder to copy initial terraform configuration!  "
            read -p "Continue? (y/N): " -n 1 -r
            echo
            if [[ ! $REPLY =~ ^[Yy]$ ]]; then
                print_status "Operation cancelled."
                exit 0
            fi
        fi
    fi
    
    print_status "Creating project directory structure..."
    
    if [ -d "projects/$PROJECT_NAME" ]; then
        print_warning "Directory projects/$PROJECT_NAME already exists. Contents may be overwritten."
        read -p "Continue? (y/N): " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            print_status "Operation cancelled."
            exit 0
        fi
    fi
    
    local dirs=(
        "${PROJECT_NAME}"
        "${PROJECT_NAME}/bootstrap"
        "${PROJECT_NAME}/modules/network"
        "${PROJECT_NAME}/modules/security"
        "${PROJECT_NAME}/modules/pfsense/scripts"
        "${PROJECT_NAME}/modules/juiceshop/scripts"
        "${PROJECT_NAME}/modules/windows/scripts"
        "${PROJECT_NAME}/scripts"
        "${PROJECT_NAME}/docs"
    )
    
    for dir in "${dirs[@]}"; do
        mkdir -p "projects/$dir"
    done
    
    print_success "Directory structure created"
}

# Function to organize Terraform files
organize_terraform_files() {
    print_status "Organizing Terraform files..."
    
    local files_moved=0
    local missing_files=()
    local source_folder="templates/aws"
    
    for source_file in "${FILE_MAPPING_KEYS[@]}"; do
	local target_path_value
	target_path_value=$(get_file_mapping "$source_file")
	local target_path="projects/${PROJECT_NAME}/${target_path_value}"

        if [ -f "$source_folder/$source_file" ]; then
            # Create target directory if it doesn't exist
            mkdir -p "$(dirname "$target_path")"
            
            # Move and rename the file
            cp "$source_folder/$source_file" "$target_path"
            files_moved=$((files_moved + 1))
            print_status "Moved: $source_file → $target_path"
        else
            missing_files+=("$source_file")
        fi
    done
    
    if [ "${#missing_files[@]}" -ne 0 ]; then
        print_warning "Missing files \(will need to be added manually\):"
        for file in "${missing_files[@]}"; do
            echo "  - $file"
        done
    fi
    
    print_success "Organized $files_moved Terraform files"
}

# Function to make scripts executable
make_scripts_executable() {
    chmod 755 "$PROJECT_DIR/deploy.sh" "$PROJECT_DIR/destroy.sh"
    print_status "Made executable: deploy.sh, destroy.sh"
}

# Function to deploy bootstrap resources
deploy_bootstrap_resources() {
    print_status "Deploying bootstrap Terraform resources..."

    cat > "$PROJECT_DIR/bootstrap/terraform.tfvars" <<EOF
aws_region = "$AWS_REGION"
project_name = "$PROJECT_NAME"
domain_name = "$DOMAIN_NAME"
domain_admin_password = "$DOMAIN_ADMIN_PASSWORD"
EOF
    chmod 600 "$PROJECT_DIR/bootstrap/terraform.tfvars"

    terraform -chdir="$PROJECT_DIR/bootstrap" init -input=false
    terraform -chdir="$PROJECT_DIR/bootstrap" plan -input=false

    read -p "Deploy bootstrap resources? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_error "The lab needs the bootstrap stack (state bucket, domain admin secret). Nothing more was done."
        exit 1
    fi
    print_status "Deploying bootstrap resources. This may take a few minutes..."
    if ! terraform -chdir="$PROJECT_DIR/bootstrap" apply -auto-approve -input=false; then
        print_error "Failed to deploy bootstrap resources"
        exit 1
    fi
    print_success "Bootstrap resources deployed successfully"
}

# Function to create main project configuration
create_main_config() {
    print_status "Creating main project configuration..."

    local secret_arn s3_bucket
    secret_arn=$(terraform -chdir="$PROJECT_DIR/bootstrap" output -raw domain_password_secret_arn)
    s3_bucket=$(terraform -chdir="$PROJECT_DIR/bootstrap" output -raw terraform_state_bucket)

    cat > "$PROJECT_DIR/backend.tf" <<EOF
# Terraform backend, written by bootstrap/bootstrap.sh
terraform {
  backend "s3" {
    bucket       = "$s3_bucket"
    key          = "terraform.tfstate"
    region       = "$AWS_REGION"
    encrypt      = true
    use_lockfile = true
  }
}
EOF

    cat > "$PROJECT_DIR/terraform.tfvars" <<EOF
# Written by bootstrap/bootstrap.sh; every other variable has a default
# (variables.tf).
aws_region  = "$AWS_REGION"
environment = "$PROJECT_NAME"
owner       = "$OWNER"

# The only address allowed to reach pfSense SSH and its web interface
management_cidr = "${MANAGEMENT_IP}/32"

vpn_username = "$VPN_USERNAME"

domain_name                = "$DOMAIN_NAME"
domain_password_secret_arn = "$secret_arn"
EOF
    chmod 600 "$PROJECT_DIR/terraform.tfvars"

    # projects/ is another repository: keep the lab's secrets out of it.
    cat > "$PROJECT_DIR/.gitignore" <<'EOF'
# Written by bootstrap/bootstrap.sh: keys, VPN profiles, variables, state, plans
*.pem
*.ovpn
*.tfvars
*.tfstate
*.tfstate.*
*.tfplan
.terraform/
EOF
    print_success "Wrote backend.tf, terraform.tfvars and .gitignore"
}

# Function to display summary
display_summary() {
    echo
    echo "========================================"
    echo -e "${GREEN}Bootstrap complete${NC}"
    echo "========================================"
    echo
    echo "Project: $PROJECT_DIR"
    echo "   bootstrap/        bootstrap stack (state bucket, domain admin secret)"
    echo "   modules/          lab modules"
    echo "   terraform.tfvars  your settings"
    echo "   deploy.sh         create the lab"
    echo "   destroy.sh        remove the lab and the bootstrap stack"
    echo
    echo "Next:"
    echo "   cd $PROJECT_DIR && ./deploy.sh"
    echo
    echo "Management access (pfSense SSH and web interface) is limited to ${MANAGEMENT_IP}/32."
    echo "The VPN profile and an SSH key are written into the project directory by the apply."
    echo "The lab costs money while it runs: ./destroy.sh removes all of it."
}

# Copy the templates into an existing project again; nothing else changes.
update_project() {
    [[ -d templates ]] || cd ..
    [[ -d templates ]] || { print_error "run this from the repository root"; exit 1; }
    PROJECT_DIR="$(pwd)/projects/$PROJECT_NAME"
    if [[ ! -f "$PROJECT_DIR/backend.tf" ]]; then
        print_error "no project at $PROJECT_DIR (set CYBERSEC_PLAYGROUND_PROJECT, or run without --update to create one)"
        exit 1
    fi
    organize_terraform_files
    make_scripts_executable
    print_success "Templates copied into $PROJECT_DIR. terraform.tfvars, backend.tf and bootstrap/ are unchanged."
    echo "Next: cd $PROJECT_DIR && ./deploy.sh"
}

# Main execution
main() {
    echo "========================================"
    echo -e "${BLUE}🔧 AWS Cybersecurity Lab Bootstrap 🔧${NC}"
    echo "========================================"
    echo
    if [[ ! "$PROJECT_NAME" =~ ^[a-z][a-z0-9-]{1,30}$ ]]; then
        print_error "CYBERSEC_PLAYGROUND_PROJECT must be 2-31 lower-case letters, digits or hyphens: '$PROJECT_NAME'"
        exit 1
    fi
    if [[ "${1:-}" == "--update" ]]; then
        update_project
        return
    fi
    [[ -z "${1:-}" ]] || { print_error "unknown argument: $1 (only --update)"; exit 2; }
    check_prerequisites
    get_public_ip
    generate_password
    create_directory_structure
    PROJECT_DIR="$(pwd)/projects/$PROJECT_NAME"
    organize_terraform_files
    make_scripts_executable
    deploy_bootstrap_resources
    create_main_config
    display_summary
}

# Execute main function, unless the file is sourced (tools/verify.local.sh
# reads the file mapping from it).
if [[ "${BASH_SOURCE[0]:-$0}" == "$0" ]]; then
    main "$@"
fi
