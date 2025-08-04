#!/usr/bin/env bash

# Service Management Script with Enhanced Logging
# Usage: ./manage.sh <service> <action> [options]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INVENTORY="${SCRIPT_DIR}/inventories/services.ini"
PLAYBOOKS_DIR="${SCRIPT_DIR}"
LOG_FILE="manage.stdout"
SCRIPT_START_TIME=$(date +%s)

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
PURPLE='\033[0;35m'
NC='\033[0m' # No Color

VALID_SERVICES=("redis" "firecrawl" "all")
VALID_ACTIONS=("deploy" "start" "stop" "restart" "status" "destroy" "logs")

log_to_file() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
}

log_file_only() {
    echo -e "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG_FILE"
}

info() {
    local msg="${BLUE}[INFO]${NC} $1"
    log_to_file "$msg"
}

success() {
    local msg="${GREEN}[SUCCESS]${NC} $1"
    log_to_file "$msg"
}

warn() {
    local msg="${YELLOW}[WARN]${NC} $1"
    log_to_file "$msg"
}

error() {
    local msg="${RED}[ERROR]${NC} $1"
    log_to_file "$msg"
}

section() {
    local msg="${CYAN}[SECTION]${NC} $*"
    log_to_file "$msg"
}

command_log() {
    local msg="${PURPLE}[COMMAND]${NC} $1"
    log_to_file "$msg"
}

log_metadata() {
    section "SERVICE MANAGEMENT METADATA"
    log_to_file "Script: $0"
    log_to_file "Start time: $(date)"
    log_to_file "User: $(whoami)"
    log_to_file "Working directory: $(pwd)"
    log_to_file "Script directory: $SCRIPT_DIR"
    log_to_file "Inventory file: $INVENTORY"
    log_to_file "Playbooks directory: $PLAYBOOKS_DIR"
    log_to_file "Shell: $SHELL"
    log_to_file "Operating System: $(uname -a)"
    log_to_file "Python version: $(python3 --version 2>&1 || echo 'Not available')"
    log_to_file "Ansible version: $(ansible --version 2>&1 | head -1 || echo 'Not available')"
    log_to_file "Docker version: $(docker --version 2>&1 || echo 'Not available')"
    log_to_file "Available services: ${VALID_SERVICES[*]}"
    log_to_file "Available actions: ${VALID_ACTIONS[*]}"
    
    # Log system resources
    log_to_file "System resources:"
    log_to_file "  Memory: $(vm_stat | head -5 | tr '\n' ' ' || echo 'Not available')"
    log_to_file "  Disk: $(df -h . | tail -1)"
    log_to_file "  Load: $(uptime)"
    
    # Log Docker status
    log_to_file "Docker status:"
    if docker info >/dev/null 2>&1; then
        log_to_file "  Docker: Running"
        log_to_file "  Containers: $(docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' 2>/dev/null | wc -l) running"
        log_to_file "  Networks: $(docker network ls 2>/dev/null | wc -l) available"
    else
        log_to_file "  Docker: Not running or not accessible"
    fi
    
    log_to_file ""
}

log_service_status() {
    local service="$1"
    
    section "PRE-OPERATION SERVICE STATUS"
    log_to_file "Checking status for: $service"
    
    case "$service" in
        "redis")
            log_to_file "Redis port check:"
            if lsof -i :5555 >/dev/null 2>&1; then
                log_to_file "  Port 5555: In use"
            else
                log_to_file "  Port 5555: Available"
            fi
            
            local redis_containers=$(docker ps --filter "name=redis" --quiet | wc -l)
            log_to_file "Redis containers: $redis_containers running"
            ;;
        "firecrawl")
            log_to_file "Firecrawl ports check:"
            for port in 3002 3000; do
                if lsof -i :$port >/dev/null 2>&1; then
                    log_to_file "  Port $port: In use"
                else
                    log_to_file "  Port $port: Available"
                fi
            done
            
            local firecrawl_containers=$(docker ps --filter "name=firecrawl" --quiet | wc -l)
            log_to_file "Firecrawl containers: $firecrawl_containers running"
            ;;
        "all")
            log_service_status "redis"
            log_service_status "firecrawl"
            return
            ;;
    esac
    
    log_to_file ""
}

validate_inputs() {
    local service="$1"
    local action="$2"
    
    section "INPUT VALIDATION"
    log_to_file "Service: $service"
    log_to_file "Action: $action"
    
    # Validate service
    if [[ ! " ${VALID_SERVICES[@]} " =~ " ${service} " ]]; then
        error "Invalid service '${service}'. Valid services: ${VALID_SERVICES[*]}"
        log_to_file "Validation failed: Invalid service"
        return 1
    fi
    
    # Validate action
    if [[ ! " ${VALID_ACTIONS[@]} " =~ " ${action} " ]]; then
        error "Invalid action '${action}'. Valid actions: ${VALID_ACTIONS[*]}"
        log_to_file "Validation failed: Invalid action"
        return 1
    fi
    
    success "Input validation passed"
    log_to_file "Validation: SUCCESS"
    log_to_file ""
    return 0
}

build_ansible_command() {
    local service="$1"
    local action="$2"
    shift 2
    
    echo -e "${CYAN} [SECTION]${NC} BUILDING ANSIBLE COMMAND" >&2
    log_file_only "BUILDING ANSIBLE COMMAND"
    log_file_only "Service: $service"
    log_file_only "Action: $action"
    log_file_only "Additional arguments: $*"
        
    local playbook
    case "$service" in
        "redis")     playbook="${PLAYBOOKS_DIR}/redis.yaml" ;;
        "firecrawl") playbook="${PLAYBOOKS_DIR}/firecrawl.yaml" ;;
        "all")       playbook="${PLAYBOOKS_DIR}/services.yaml" ;;
    esac
    
    log_file_only "Selected playbook: $playbook"
    
    # Verify playbook exists
    if [[ ! -f "$playbook" ]]; then
        echo -e "${RED} [ERROR]${NC} Playbook not found: $playbook" >&2
        log_file_only "ERROR: Playbook file missing"
        exit 1
    fi
    
    local cmd="ansible-playbook -i ${INVENTORY} ${playbook} -e svc_action=${action}"
    log_file_only "Base command: $cmd"

    # Parse additional options
    local options_count=0
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --redis-port=*)
                local port="${1#*=}"
                cmd="${cmd} -e redis_port=${port}"
                log_file_only "Added Redis port override: $port"
                options_count=$((options_count + 1))
                shift
                ;;
            --firecrawl-port=*)
                local port="${1#*=}"
                cmd="${cmd} -e firecrawl_port=${port}"
                log_file_only "Added Firecrawl port override: $port"
                options_count=$((options_count + 1))
                shift
                ;;
            --redis-enabled=*)
                local enabled="${1#*=}"
                cmd="${cmd} -e redis_enabled=${enabled}"
                log_file_only "Added Redis enabled flag: $enabled"
                options_count=$((options_count + 1))
                shift
                ;;
            --verbose)
                cmd="${cmd} -v"
                log_file_only "Added verbose flag"
                options_count=$((options_count + 1))
                shift
                ;;
            --dry-run)
                cmd="${cmd} --check"
                log_file_only "Added dry-run flag"
                options_count=$((options_count + 1))
                shift
                ;;
            --ask-become-pass)
                cmd="${cmd} --ask-become-pass"
                log_file_only "Added sudo password prompt"
                options_count=$((options_count + 1))
                shift
                ;;
            *)
                echo -e "${YELLOW} [WARN]${NC} Unknown option: $1" >&2
                log_file_only "WARNING: Unknown option ignored: $1"
                shift
                ;;
        esac
    done
    
    log_file_only "Total options processed: $options_count"
    log_file_only "Final command: $cmd"
    log_file_only ""
    
    # Only the command should go to stdout for capture
    echo "$cmd"
}

execute_ansible_command() {
    local cmd="$1"
    local start_time=$(date +%s)

    section "EXECUTING ANSIBLE COMMAND"
    command_log "$cmd"
    log_to_file "Execution start time: $(date)"

    local exit_code=0
    if eval "$cmd" 2>&1 | tee -a "$LOG_FILE"; then
        exit_code=0
    else
        exit_code=$?
    fi

    local end_time=$(date +%s)
    local duration=$((end_time - start_time))

    log_to_file "Execution completed at: $(date)"
    log_to_file "Duration: ${duration} seconds"
    log_to_file ""

    return $exit_code
}

log_postmortem() {
    local service="$1"
    local action="$2"
    
    section "POST-MORTEM SERVICE STATUS"
    log_to_file "Checking status after: $action on $service"
    
    case "$service" in
        "redis")
            log_to_file "Redis status check:"
            if docker ps --filter "name=shared-redis" --quiet | grep -q .; then
                log_to_file "  Container: Running"
                
                if redis-cli -p 5555 ping >/dev/null 2>&1; then
                    log_to_file "  Connectivity: SUCCESS (PONG received)"
                else
                    log_to_file "  Connectivity: FAILED (no response)"
                fi
            else
                log_to_file "  Container: Not running"
            fi
            ;;
        "firecrawl")
            log_to_file "Firecrawl status check:"
            for container in firecrawl-api firecrawl-playwright; do
                if docker ps --filter "name=$container" --quiet | grep -q .; then
                    log_to_file "  $container: Running"
                else
                    log_to_file "  $container: Not running"
                fi
            done
            
            # Test API connectivity
            if curl -s http://localhost:3002/health >/dev/null 2>&1; then
                log_to_file "  API Health: SUCCESS"
            else
                log_to_file "  API Health: FAILED or not available"
            fi
            ;;
        "all")
            log_postmortem "redis" "$action"
            log_postmortem "firecrawl" "$action"
            return
            ;;
    esac
    
    log_to_file ""
}

setup_logging() {
    cat > "$LOG_FILE" << EOF
================================================================================
CIEL - SERVICE MANAGEMENT LOG
Generated by: $0
Start time: $(date)
================================================================================

EOF
    
    trap 'log_completion' EXIT
    log_metadata
}

log_completion() {
    local exit_code=$?
    local end_time=$(date +%s)
    local duration=$((end_time - SCRIPT_START_TIME))
    
    section "OPERATION COMPLETION SUMMARY"
    log_to_file "Script completed at: $(date)"
    log_to_file "Total duration: ${duration} seconds"
    log_to_file "Final exit code: $exit_code"
    log_to_file "Status: $([ $exit_code -eq 0 ] && echo "SUCCESS" || echo "FAILED")"
    
    # Log final system state
    log_to_file "Final Docker containers: $(docker ps --quiet | wc -l) running"
    
    if [[ -f "$LOG_FILE" ]]; then
        local log_size=$(wc -c < "$LOG_FILE" 2>/dev/null || echo "unknown")
        log_to_file "Log file size: $log_size bytes"
        
        if [ $exit_code -eq 0 ]; then
            success "Operation completed successfully! Full logs: $LOG_FILE"
        else
            error "Operation failed! Check logs: $LOG_FILE"
        fi
    fi
}

show_help() {
    cat << EOF
🔧 Service Management Tool

Usage:
    $0 <service> <action> [options]

Services:
    redis       - Shared Redis instance
    firecrawl   - Firecrawl Simple web scraper
    all         - All services

Actions:
    deploy      - Install and start service
    start       - Start service
    stop        - Stop service
    restart     - Restart service
    status      - Show service status
    destroy     - Remove service completely
    logs        - Show service logs

Options:
    --redis-port PORT           Set Redis port (default: 5555)
    --firecrawl-port PORT      Set Firecrawl port (default: 3002)
    --redis-enabled true/false  Enable/disable Redis for Firecrawl
    --verbose                   Enable verbose Ansible output
    --dry-run                   Show what would be executed
    --ask-become-pass          Prompt for sudo password

Logging:
    All operations are logged to: $LOG_FILE
    Includes metadata, timing, and complete Ansible output

Examples:
    $0 redis deploy
    $0 firecrawl start --verbose
    $0 all status
    $0 firecrawl deploy --redis-enabled=false
    $0 redis deploy --redis-port=9999 --dry-run

EOF
}

main() {
    setup_logging
    
    if [[ $# -eq 0 ]] || [[ "$1" == "help" ]] || [[ "$1" == "--help" ]] || [[ "$1" == "-h" ]]; then
        show_help
        exit 0
    fi
    
    if [[ $# -lt 2 ]]; then
        error "Missing required arguments"
        show_help
        exit 1
    fi
    
    local service="$1"
    local action="$2"
    shift 2
     
    if ! validate_inputs "$service" "$action"; then
        exit 1
    fi
    
    log_service_status "$service"
    
    local cmd
    cmd=$(build_ansible_command "$service" "$action" "$@")
    
    section "OPERATION SUMMARY"
    info "Service: ${service}"
    info "Action: ${action}"
    info "Command: ${cmd}"
    echo
    
    if execute_ansible_command "$cmd"; then
        success "Ansible execution completed successfully"
        log_postmortem "$service" "$action"
        success "Operation completed successfully"
        exit 0
    else
        error "Ansible execution failed"
        log_postmortem "$service" "$action"
        error "Operation failed"
        exit 1
    fi
}

main "$@"
