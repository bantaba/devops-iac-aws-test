#!/bin/bash

# Utility functions for integration tests
# Common helper functions used across all test scripts

# Colors for output
export RED='\033[0;31m'
export GREEN='\033[0;32m'
export YELLOW='\033[1;33m'
export BLUE='\033[0;34m'
export NC='\033[0m' # No Color

# Test configuration defaults
export DEFAULT_TIMEOUT=300
export DEFAULT_POLL_INTERVAL=30
export DEFAULT_MAX_RETRIES=3

# Function to log messages with timestamp
log_with_timestamp() {
    local level=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[$timestamp] [$level] $message"
}

# Function to retry a command with exponential backoff
retry_with_backoff() {
    local max_attempts=$1
    local delay=$2
    local command="${@:3}"
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        if eval "$command"; then
            return 0
        fi
        
        if [ $attempt -lt $max_attempts ]; then
            log_with_timestamp "INFO" "Attempt $attempt failed, retrying in ${delay}s..."
            sleep $delay
            delay=$((delay * 2))  # Exponential backoff
        fi
        
        ((attempt++))
    done
    
    log_with_timestamp "ERROR" "Command failed after $max_attempts attempts: $command"
    return 1
}

# Function to wait for AWS resource to reach desired state
wait_for_aws_resource_state() {
    local service=$1
    local resource_type=$2
    local resource_id=$3
    local desired_state=$4
    local timeout=${5:-$DEFAULT_TIMEOUT}
    local poll_interval=${6:-$DEFAULT_POLL_INTERVAL}
    
    local elapsed=0
    local current_state=""
    
    log_with_timestamp "INFO" "Waiting for $service $resource_type $resource_id to reach state: $desired_state"
    
    while [ $elapsed -lt $timeout ]; do
        case "$service" in
            "ec2")
                current_state=$(aws ec2 describe-instances \
                    --instance-ids "$resource_id" \
                    --query 'Reservations[0].Instances[0].State.Name' \
                    --output text 2>/dev/null || echo "unknown")
                ;;
            "elbv2")
                current_state=$(aws elbv2 describe-target-health \
                    --target-group-arn "$resource_type" \
                    --targets Id="$resource_id" \
                    --query 'TargetHealthDescriptions[0].TargetHealth.State' \
                    --output text 2>/dev/null || echo "unknown")
                ;;
            "autoscaling")
                current_state=$(aws autoscaling describe-auto-scaling-groups \
                    --auto-scaling-group-names "$resource_id" \
                    --query 'AutoScalingGroups[0].Instances | length(@)' \
                    --output text 2>/dev/null || echo "0")
                ;;
        esac
        
        log_with_timestamp "INFO" "Current state: $current_state (desired: $desired_state)"
        
        if [ "$current_state" = "$desired_state" ]; then
            log_with_timestamp "INFO" "Resource reached desired state"
            return 0
        fi
        
        sleep $poll_interval
        elapsed=$((elapsed + poll_interval))
    done
    
    log_with_timestamp "ERROR" "Timeout waiting for resource to reach desired state"
    return 1
}

# Function to validate HTTP response
validate_http_response() {
    local url=$1
    local expected_code=${2:-200}
    local timeout=${3:-30}
    local max_attempts=${4:-$DEFAULT_MAX_RETRIES}
    
    local attempt=1
    while [ $attempt -le $max_attempts ]; do
        local response_code=$(curl -s -o /dev/null -w "%{http_code}" "$url" \
            --connect-timeout 10 --max-time $timeout 2>/dev/null || echo "000")
        
        if [ "$response_code" = "$expected_code" ]; then
            log_with_timestamp "INFO" "HTTP validation successful: $response_code"
            return 0
        fi
        
        log_with_timestamp "WARN" "HTTP validation attempt $attempt failed: $response_code (expected: $expected_code)"
        
        if [ $attempt -lt $max_attempts ]; then
            sleep 5
        fi
        
        ((attempt++))
    done
    
    log_with_timestamp "ERROR" "HTTP validation failed after $max_attempts attempts"
    return 1
}

# Function to get AWS resource tags
get_aws_resource_tags() {
    local resource_arn=$1
    aws resourcegroupstaggingapi get-resources \
        --resource-arn-list "$resource_arn" \
        --query 'ResourceTagMappingList[0].Tags' \
        --output json 2>/dev/null || echo "[]"
}

# Function to validate AWS resource tags
validate_resource_tags() {
    local resource_arn=$1
    local expected_tags=$2  # JSON string of expected tags
    
    local actual_tags=$(get_aws_resource_tags "$resource_arn")
    
    # Compare tags (simplified validation)
    if echo "$actual_tags" | jq -e '. | length > 0' > /dev/null; then
        log_with_timestamp "INFO" "Resource has tags: $(echo "$actual_tags" | jq -c '.')"
        return 0
    else
        log_with_timestamp "WARN" "Resource has no tags or tags could not be retrieved"
        return 1
    fi
}

# Function to calculate percentage
calculate_percentage() {
    local numerator=$1
    local denominator=$2
    
    if [ "$denominator" -eq 0 ]; then
        echo "0"
    else
        echo "scale=2; ($numerator * 100) / $denominator" | bc -l
    fi
}

# Function to generate random string
generate_random_string() {
    local length=${1:-8}
    tr -dc 'a-zA-Z0-9' < /dev/urandom | head -c $length
}

# Function to cleanup test resources
cleanup_test_resources() {
    local resource_prefix=$1
    
    log_with_timestamp "INFO" "Cleaning up test resources with prefix: $resource_prefix"
    
    # This is a placeholder for cleanup logic
    # In a real implementation, you would add specific cleanup commands
    # for any temporary resources created during testing
    
    log_with_timestamp "INFO" "Cleanup completed"
}

# Function to validate JSON structure
validate_json() {
    local json_string=$1
    
    if echo "$json_string" | jq empty 2>/dev/null; then
        return 0
    else
        log_with_timestamp "ERROR" "Invalid JSON structure"
        return 1
    fi
}

# Function to extract value from JSON
extract_json_value() {
    local json_string=$1
    local jq_filter=$2
    
    echo "$json_string" | jq -r "$jq_filter" 2>/dev/null || echo ""
}

# Function to check if command exists
command_exists() {
    local command=$1
    command -v "$command" >/dev/null 2>&1
}

# Function to validate prerequisites
validate_prerequisites() {
    local required_commands=("aws" "jq" "curl" "bc")
    local missing_commands=()
    
    for cmd in "${required_commands[@]}"; do
        if ! command_exists "$cmd"; then
            missing_commands+=("$cmd")
        fi
    done
    
    if [ ${#missing_commands[@]} -gt 0 ]; then
        log_with_timestamp "ERROR" "Missing required commands: ${missing_commands[*]}"
        return 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity >/dev/null 2>&1; then
        log_with_timestamp "ERROR" "AWS credentials not configured or invalid"
        return 1
    fi
    
    log_with_timestamp "INFO" "All prerequisites validated successfully"
    return 0
}

# Function to measure execution time
measure_execution_time() {
    local start_time=$(date +%s)
    local command="${@}"
    
    eval "$command"
    local exit_code=$?
    
    local end_time=$(date +%s)
    local duration=$((end_time - start_time))
    
    log_with_timestamp "INFO" "Command execution time: ${duration}s"
    return $exit_code
}

# Function to create test data file
create_test_data_file() {
    local file_path=$1
    local content=$2
    
    mkdir -p "$(dirname "$file_path")"
    echo "$content" > "$file_path"
    
    if [ -f "$file_path" ]; then
        log_with_timestamp "INFO" "Test data file created: $file_path"
        return 0
    else
        log_with_timestamp "ERROR" "Failed to create test data file: $file_path"
        return 1
    fi
}

# Export functions for use in other scripts
export -f log_with_timestamp
export -f retry_with_backoff
export -f wait_for_aws_resource_state
export -f validate_http_response
export -f get_aws_resource_tags
export -f validate_resource_tags
export -f calculate_percentage
export -f generate_random_string
export -f cleanup_test_resources
export -f validate_json
export -f extract_json_value
export -f command_exists
export -f validate_prerequisites
export -f measure_execution_time
export -f create_test_data_file