#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

BREW_CMD=${BREW_CMD:-brew}
ANSIBLE_CMD=${ANSIBLE_CMD:-ansible}
GALAXY_CMD=${GALAXY_CMD:-ansible-galaxy}
VENV_DIR="${VENV_DIR:-$HOME/.virtualenvs/ansible}"
LOG_FILE="setup.stdout"
SCRIPT_START_TIME=$(date +%s)

log_to_file() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
}

info()   { 
    local msg="[ansible-setup]${BLUE}[INFO]${NC} $*"
    log_to_file "$msg"
}

warn()  { 
    local msg="[ansible-setup]${YELLOW}[WARN]${NC} $*"
    log_to_file "$msg"
}

error() { 
    local msg="[ansible-setup]${RED}[ERROR]${NC} $*"
    log_to_file "$msg"
}

success() {
    local msg="[ansible-setup]${GREEN}[SUCCESS]${NC} $*"
    log_to_file "$msg"
}

section() {
    local msg="[ansible-setup]${CYAN}[SECTION]${NC} $*"
    log_to_file "$msg"
}

log_metadata() {
    section "SETUP METADATA"
    log_to_file "Script: $0"
    log_to_file "Start time: $(date)"
    log_to_file "User: $(whoami)"
    log_to_file "Working directory: $(pwd)"
    log_to_file "Shell: $SHELL"
    log_to_file "Operating System: $(uname -a)"
    log_to_file "Python version: $(python3 --version 2>&1 || echo 'Not installed')"
    log_to_file "Homebrew path: $(which brew 2>/dev/null || echo 'Not installed')"
    log_to_file "Environment variables:"
    log_to_file "  BREW_CMD=$BREW_CMD"
    log_to_file "  ANSIBLE_CMD=$ANSIBLE_CMD"
    log_to_file "  GALAXY_CMD=$GALAXY_CMD"
    log_to_file "  VENV_DIR=$VENV_DIR"
    log_to_file "  PATH=$PATH"
    echo "" | tee -a "$LOG_FILE"
}

ensure_installed() {
    local cmd=$1 install_desc=$2 install_cmd=("${@:3}")
    
    section "CHECKING: $install_desc"
    log_to_file "Command to check: $cmd"
    
    case "$install_desc" in
        "Homebrew")
            log_to_file "Install method: Homebrew official installer script"
            ;;
        "Python 3")
            log_to_file "Install command: brew install python"
            ;;
        "pip3")
            log_to_file "Install command: brew postinstall python"
            ;;
        "Ansible")
            log_to_file "Install command: brew install ansible"
            ;;
        *)
            # For other commands, log safely (truncate if too long)
            local cmd_str="${install_cmd[*]}"
            if [[ ${#cmd_str} -gt 100 ]]; then
                log_to_file "Install command: ${cmd_str:0:100}... (truncated)"
            else
                log_to_file "Install command: $cmd_str"
            fi
            ;;
    esac
    
    if command -v "$cmd" &>/dev/null; then
        local version_info
        case "$cmd" in
            brew) version_info=$(brew --version 2>&1 | head -1) ;;
            python3) version_info=$(python3 --version 2>&1) ;;
            pip3) version_info=$(pip3 --version 2>&1) ;;
            ansible) version_info=$(ansible --version 2>&1 | head -1) ;;
            *) version_info="Unknown version" ;;
        esac
        success "$install_desc is already installed: $version_info"
        log_to_file "Location: $(which "$cmd")"
    else
        info "Installing $install_desc..."
        
        # Log what we're actually doing
        case "$install_desc" in
            "Homebrew")
                log_to_file "Downloading and running Homebrew installer from GitHub"
                ;;
            *)
                log_to_file "Running installation command"
                ;;
        esac
        
        # Capture both stdout and stderr of installation
        if "${install_cmd[@]}" 2>&1 | tee -a "$LOG_FILE"; then
            success "$install_desc installation complete."
        else
            error "$install_desc installation failed!"
            exit 1
        fi
    fi
    echo "" | tee -a "$LOG_FILE"
}

ensure_python_pkg() {
    local pkg=$1
    
    section "PYTHON PACKAGE: $pkg"
    log_to_file "Checking Python package: $pkg"
    
    # Use pip (not pip3) inside virtual environment
    if pip show "$pkg" &>/dev/null; then
        local version_info=$(pip show "$pkg" | grep Version | head -1)
        success "Python package '$pkg' is already installed: $version_info"
        log_to_file "Package details:"
        pip show "$pkg" | tee -a "$LOG_FILE"
    else
        info "Installing Python package '$pkg'..."
        log_to_file "Running: pip install $pkg"
        
        if pip install "$pkg" 2>&1 | tee -a "$LOG_FILE"; then
            success "Package '$pkg' installed."
        else
            error "Failed to install package '$pkg'"
            exit 1
        fi
    fi
    echo "" | tee -a "$LOG_FILE"
}

make_executable() {
    local file="$1"
    
    section "MAKING EXECUTABLE: $file"
    log_to_file "Target file: $file"
    
    if [[ ! -e "$file" ]]; then
        warn "File not found: $file — skipping"
        log_to_file "File status: Not found"
        return 0
    fi
    
    # Log file details
    log_to_file "File details:"
    ls -la "$file" | tee -a "$LOG_FILE"
    
    if [[ ! -w "$file" ]]; then
        warn "No write permission on $file — FUCK IT WE BALL"
        log_to_file "Permission status: No write access"
    fi
    
    if chmod +x "$file" 2>&1 | tee -a "$LOG_FILE"; then
        success "$file is now executable"
        log_to_file "New permissions:"
        ls -la "$file" | tee -a "$LOG_FILE"
    else
        error "Failed to make $file executable"
        exit 1
    fi
    echo "" | tee -a "$LOG_FILE"
}

make_ansible_cfg() {
  INTERPRETER="${VENV_DIR}/bin/python3"

  cat > "ansible.cfg" << EOF
[defaults]
interpreter_python = ${INTERPRETER}
EOF

  cat './ansible.cfg' | log_to_file
}

setup_logging() {
    cat > "$LOG_FILE" << EOF
================================================================================
CIEL - ANSIBLE SETUP LOG
Generated by: $0
Start time: $(date)
================================================================================
EOF
    
    trap 'log_completion' EXIT
    
    log_metadata
}


log_completion() {
    local end_time=$(date +%s)
    local duration=$((end_time - SCRIPT_START_TIME))
    
    section "SETUP COMPLETION"
    log_to_file "Script completed at: $(date)"
    log_to_file "Total duration: ${duration} seconds"
    log_to_file "Final status: ${1:-SUCCESS}"
    
    if [[ -f "$LOG_FILE" ]]; then
        local log_size=$(wc -c < "$LOG_FILE")
        log_to_file "Log file size: $log_size bytes"
        success "Complete logs saved to: $LOG_FILE"
    fi
}

main() {
    setup_logging
    
    section "STARTING ANSIBLE SETUP"
    
    section "VERIFYING DEPENDENCIES"
    ensure_installed "$BREW_CMD" "Homebrew" /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    ensure_installed python3 "Python 3" "$BREW_CMD" install python
    ensure_installed pip3 "pip3" "$BREW_CMD" postinstall python
    ensure_installed "$ANSIBLE_CMD" "Ansible" "$BREW_CMD" install ansible
    
    section "PYTHON VIRTUAL ENVIRONMENT"
    log_to_file "Target venv directory: $VENV_DIR"
    
    if [[ -d "$VENV_DIR" ]]; then
        success "Venv already exists at $VENV_DIR"
        log_to_file "Venv contents:"
        ls -la "$VENV_DIR" | tee -a "$LOG_FILE"
    else
        info "Creating Python virtualenv at $VENV_DIR"
        log_to_file "Running: python3 -m venv $VENV_DIR"
        
        if python3 -m venv "$VENV_DIR" 2>&1 | tee -a "$LOG_FILE"; then
            success "Venv created."
        else
            error "Failed to create venv"
            exit 1
        fi
    fi
    
    section "ACTIVATING VIRTUAL ENVIRONMENT"
    log_to_file "Activating venv: $VENV_DIR/bin/activate"
    
    if source "$VENV_DIR/bin/activate" 2>&1 | tee -a "$LOG_FILE"; then
        success "Virtual environment activated"
        log_to_file "Python path: $(which python)"
        log_to_file "Pip path: $(which pip)"
    else
        error "Failed to activate virtual environment"
        exit 1
    fi
    
    section "UPGRADING PIP"
    info "Upgrading pip in virtualenv..."
    log_to_file "Running: pip install --upgrade pip"
    pip install --upgrade pip 2>&1 | tee -a "$LOG_FILE"
    
    section "PYTHON DEPENDENCIES"
    ensure_python_pkg requests
    ensure_python_pkg ansible
    ensure_python_pkg jmespath

    section "ANSIBLE GALAXY COLLECTIONS"
    collections=(
        community.general
        community.docker
    )
    
    for col in "${collections[@]}"; do
        section "GALAXY COLLECTION: $col"
        log_to_file "Checking collection: $col"
        
        if $GALAXY_CMD collection list "$col" 2>&1 | grep -q "^${col}" | tee -a "$LOG_FILE"; then
            success "Galaxy collection '$col' is already installed."
            $GALAXY_CMD collection list "$col" 2>&1 | tee -a "$LOG_FILE"
        else
            info "Installing Galaxy collection '$col'..."
            log_to_file "Running: $GALAXY_CMD collection install $col"
            
            if $GALAXY_CMD collection install "$col" 2>&1 | tee -a "$LOG_FILE"; then
                success "Collection '$col' installed."
            else
                error "Failed to install collection '$col'"
                exit 1
            fi
        fi
        echo "" | tee -a "$LOG_FILE"
    done

    
    section "CREATE ansible.cfg"
    make_ansible_cfg

    section "FINAL SETUP TASKS"
    make_executable "./manage.sh"
    
    section "VERIFICATION"
    log_to_file "Final verification:"
    log_to_file "Ansible version: $(ansible --version | head -1)"
    log_to_file "Python version: $(python3 --version)"
    log_to_file "Pip version: $(pip --version)"
    log_to_file "Available collections:"
    ansible-galaxy collection list 2>&1 | tee -a "$LOG_FILE"
    
    success "Setup complete! View complete logs at $LOG_FILE"
}

main "$@"
