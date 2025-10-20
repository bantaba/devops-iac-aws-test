#!/bin/bash

# Integration test for Auto Scaling Group instance replacement
# Tests ASG instance launch, termination, and health check integration

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_TIMEOUT=600  # 10 minutes for instance replacement
POLL_INTERVAL=30

echo -e "${YELLOW}Starting ASG Instance Replacement Integration Tests${NC}"
echo "=================================================="

# Function to log test results
log_test() {
    local status=$1
    local message=$2
    if [ "$status" = "PASS" ]; then
        echo -e "${GREEN}[PASS]${NC} $message"
    elif [ "$status" = "FAIL" ]; then
        echo -e "${RED}[FAIL]${NC} $message"
        exit 1
    else
        echo -e "${YELLOW}[INFO]${NC} $message"
    fi
}

# Function to get Terraform outputs
get_terraform_output() {
    local output_name=$1
    cd "$PROJECT_ROOT"
    terraform output -raw "$output_name" 2>/dev/null || echo ""
}

# Get infrastructure details from Terraform outputs
ALB_DNS_NAME=$(get_terraform_output "alb_dns_name")
TARGET_GROUP_ARN=$(get_terraform_output "target_group_arn")
ASG_NAME=$(get_terraform_output "autoscaling_group_name")
LAUNCH_TEMPLATE_ID=$(get_terraform_output "launch_template_id")

if [ -z "$ALB_DNS_NAME" ] || [ -z "$TARGET_GROUP_ARN" ] || [ -z "$ASG_NAME" ]; then
    log_test "FAIL" "Could not retrieve required Terraform outputs. Ensure infrastructure is deployed."
fi

log_test "INFO" "ALB DNS Name: $ALB_DNS_NAME"
log_test "INFO" "Target Group ARN: $TARGET_GROUP_ARN"
log_test "INFO" "Auto Scaling Group: $ASG_NAME"
log_test "INFO" "Launch Template ID: $LAUNCH_TEMPLATE_ID"

# Function to get ASG instance count
get_asg_instance_count() {
    aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query 'AutoScalingGroups[0].Instances | length(@)' \
        --output text
}

# Function to get healthy target count
get_healthy_target_count() {
    aws elbv2 describe-target-health \
        --target-group-arn "$TARGET_GROUP_ARN" \
        --query 'TargetHealthDescriptions[?TargetHealth.State==`healthy`] | length(@)' \
        --output text
}

# Function to get ASG instance IDs
get_asg_instance_ids() {
    aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query 'AutoScalingGroups[0].Instances[].InstanceId' \
        --output text
}

# Function to wait for condition with timeout
wait_for_condition() {
    local condition_func=$1
    local expected_value=$2
    local timeout=$3
    local description=$4
    
    local elapsed=0
    while [ $elapsed -lt $timeout ]; do
        local current_value=$($condition_func)
        log_test "INFO" "$description: $current_value (expected: $expected_value)"
        
        if [ "$current_value" = "$expected_value" ]; then
            return 0
        fi
        
        sleep $POLL_INTERVAL
        elapsed=$((elapsed + POLL_INTERVAL))
    done
    
    return 1
}

# Test 1: Verify initial ASG state
echo -e "\n${YELLOW}Test 1: Initial ASG State Verification${NC}"
echo "-------------------------------------"

initial_instance_count=$(get_asg_instance_count)
initial_healthy_count=$(get_healthy_target_count)

log_test "INFO" "Initial ASG instance count: $initial_instance_count"
log_test "INFO" "Initial healthy target count: $initial_healthy_count"

if [ "$initial_instance_count" -ge 2 ]; then
    log_test "PASS" "ASG has minimum required instances ($initial_instance_count >= 2)"
else
    log_test "FAIL" "ASG does not have minimum required instances ($initial_instance_count < 2)"
fi

if [ "$initial_healthy_count" -ge 2 ]; then
    log_test "PASS" "Target group has minimum healthy targets ($initial_healthy_count >= 2)"
else
    log_test "FAIL" "Target group does not have minimum healthy targets ($initial_healthy_count < 2)"
fi

# Test 2: Terminate an instance and verify replacement
echo -e "\n${YELLOW}Test 2: Instance Termination and Replacement${NC}"
echo "-------------------------------------------"

# Get current instance IDs
instance_ids=($(get_asg_instance_ids))
log_test "INFO" "Current instances: ${instance_ids[*]}"

if [ ${#instance_ids[@]} -eq 0 ]; then
    log_test "FAIL" "No instances found in ASG"
fi

# Terminate the first instance
target_instance=${instance_ids[0]}
log_test "INFO" "Terminating instance: $target_instance"

aws ec2 terminate-instances --instance-ids "$target_instance" > /dev/null
log_test "INFO" "Instance termination initiated"

# Wait for ASG to detect the termination and launch replacement
log_test "INFO" "Waiting for ASG to replace terminated instance..."

# The instance count might temporarily drop, then return to original
if wait_for_condition get_asg_instance_count "$initial_instance_count" $TEST_TIMEOUT "ASG instance count"; then
    log_test "PASS" "ASG successfully replaced terminated instance"
else
    log_test "FAIL" "ASG failed to replace terminated instance within timeout"
fi

# Verify new instance is different from terminated one
new_instance_ids=($(get_asg_instance_ids))
log_test "INFO" "New instances: ${new_instance_ids[*]}"

if [[ ! " ${new_instance_ids[*]} " =~ " ${target_instance} " ]]; then
    log_test "PASS" "Terminated instance was successfully replaced with new instance"
else
    log_test "FAIL" "Terminated instance still appears in ASG"
fi

# Test 3: Verify health check integration
echo -e "\n${YELLOW}Test 3: Health Check Integration${NC}"
echo "--------------------------------"

# Wait for new instance to become healthy in target group
log_test "INFO" "Waiting for replacement instance to become healthy..."

if wait_for_condition get_healthy_target_count "$initial_healthy_count" $TEST_TIMEOUT "Healthy target count"; then
    log_test "PASS" "Replacement instance became healthy in target group"
else
    log_test "FAIL" "Replacement instance failed to become healthy within timeout"
fi

# Test 4: Verify application availability during replacement
echo -e "\n${YELLOW}Test 4: Application Availability During Replacement${NC}"
echo "--------------------------------------------------"

# Test application accessibility
response_code=$(curl -s -o /dev/null -w "%{http_code}" "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
if [ "$response_code" = "200" ]; then
    log_test "PASS" "Application remained accessible during instance replacement"
else
    log_test "FAIL" "Application became inaccessible during instance replacement (HTTP $response_code)"
fi

# Test 5: Verify ASG configuration compliance
echo -e "\n${YELLOW}Test 5: ASG Configuration Compliance${NC}"
echo "-----------------------------------"

asg_config=$(aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names "$ASG_NAME" --output json)
min_size=$(echo "$asg_config" | jq -r '.AutoScalingGroups[0].MinSize')
max_size=$(echo "$asg_config" | jq -r '.AutoScalingGroups[0].MaxSize')
desired_capacity=$(echo "$asg_config" | jq -r '.AutoScalingGroups[0].DesiredCapacity')
health_check_type=$(echo "$asg_config" | jq -r '.AutoScalingGroups[0].HealthCheckType')
health_check_grace_period=$(echo "$asg_config" | jq -r '.AutoScalingGroups[0].HealthCheckGracePeriod')

log_test "INFO" "ASG Min Size: $min_size (expected: 2)"
log_test "INFO" "ASG Max Size: $max_size (expected: 6)"
log_test "INFO" "ASG Desired Capacity: $desired_capacity (expected: 2)"
log_test "INFO" "Health Check Type: $health_check_type (expected: ELB)"
log_test "INFO" "Health Check Grace Period: $health_check_grace_period (expected: 300)"

# Validate configuration
if [ "$min_size" = "2" ] && [ "$max_size" = "6" ] && [ "$desired_capacity" = "2" ]; then
    log_test "PASS" "ASG capacity configuration matches requirements"
else
    log_test "FAIL" "ASG capacity configuration does not match requirements"
fi

if [ "$health_check_type" = "ELB" ]; then
    log_test "PASS" "ASG health check type matches requirement (ELB)"
else
    log_test "FAIL" "ASG health check type ($health_check_type) does not match requirement (ELB)"
fi

if [ "$health_check_grace_period" = "300" ]; then
    log_test "PASS" "ASG health check grace period matches requirement (300 seconds)"
else
    log_test "FAIL" "ASG health check grace period ($health_check_grace_period) does not match requirement (300 seconds)"
fi

# Test 6: Verify launch template integration
echo -e "\n${YELLOW}Test 6: Launch Template Integration${NC}"
echo "----------------------------------"

launch_template_config=$(echo "$asg_config" | jq -r '.AutoScalingGroups[0].LaunchTemplate')
template_id=$(echo "$launch_template_config" | jq -r '.LaunchTemplateId')
template_version=$(echo "$launch_template_config" | jq -r '.Version')

log_test "INFO" "Launch Template ID: $template_id (expected: $LAUNCH_TEMPLATE_ID)"
log_test "INFO" "Launch Template Version: $template_version (expected: \$Latest)"

if [ "$template_id" = "$LAUNCH_TEMPLATE_ID" ]; then
    log_test "PASS" "ASG is using correct launch template"
else
    log_test "FAIL" "ASG is not using expected launch template"
fi

if [ "$template_version" = "\$Latest" ]; then
    log_test "PASS" "ASG is using latest launch template version"
else
    log_test "FAIL" "ASG is not using latest launch template version"
fi

# Test 7: Verify instance distribution across AZs
echo -e "\n${YELLOW}Test 7: Multi-AZ Instance Distribution${NC}"
echo "------------------------------------"

instance_azs=$(aws autoscaling describe-auto-scaling-groups \
    --auto-scaling-group-names "$ASG_NAME" \
    --query 'AutoScalingGroups[0].Instances[].AvailabilityZone' \
    --output text)

unique_azs=$(echo "$instance_azs" | tr ' ' '\n' | sort -u | wc -l)
log_test "INFO" "Instances distributed across $unique_azs availability zones"
log_test "INFO" "AZs in use: $(echo "$instance_azs" | tr ' ' '\n' | sort -u | tr '\n' ' ')"

if [ "$unique_azs" -ge 2 ]; then
    log_test "PASS" "Instances are distributed across multiple AZs for high availability"
else
    log_test "FAIL" "Instances are not properly distributed across multiple AZs"
fi

echo -e "\n${GREEN}ASG Instance Replacement Integration Tests Completed Successfully${NC}"
echo "================================================================="