#!/bin/bash

# Integration test for cross-AZ failover scenarios
# Tests high availability during Availability Zone failures

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_TIMEOUT=600  # 10 minutes for failover operations
POLL_INTERVAL=30

echo -e "${YELLOW}Starting Cross-AZ Failover Integration Tests${NC}"
echo "============================================"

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
VPC_ID=$(get_terraform_output "vpc_id")

if [ -z "$ALB_DNS_NAME" ] || [ -z "$TARGET_GROUP_ARN" ] || [ -z "$ASG_NAME" ] || [ -z "$VPC_ID" ]; then
    log_test "FAIL" "Could not retrieve required Terraform outputs. Ensure infrastructure is deployed."
fi

log_test "INFO" "ALB DNS Name: $ALB_DNS_NAME"
log_test "INFO" "Target Group ARN: $TARGET_GROUP_ARN"
log_test "INFO" "Auto Scaling Group: $ASG_NAME"
log_test "INFO" "VPC ID: $VPC_ID"

# Function to get ASG instances with AZ information
get_asg_instances_by_az() {
    aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query 'AutoScalingGroups[0].Instances[].[InstanceId,AvailabilityZone]' \
        --output text
}

# Function to get healthy targets by AZ
get_healthy_targets_by_az() {
    local target_health=$(aws elbv2 describe-target-health --target-group-arn "$TARGET_GROUP_ARN" --output json)
    
    # Get healthy target instance IDs
    local healthy_instances=$(echo "$target_health" | jq -r '.TargetHealthDescriptions[] | select(.TargetHealth.State == "healthy") | .Target.Id')
    
    # Get AZ for each healthy instance
    for instance_id in $healthy_instances; do
        local az=$(aws ec2 describe-instances \
            --instance-ids "$instance_id" \
            --query 'Reservations[0].Instances[0].Placement.AvailabilityZone' \
            --output text 2>/dev/null || echo "unknown")
        echo "$instance_id $az"
    done
}

# Function to get available AZs in VPC
get_vpc_availability_zones() {
    aws ec2 describe-subnets \
        --filters "Name=vpc-id,Values=$VPC_ID" \
        --query 'Subnets[].AvailabilityZone' \
        --output text | tr '\t' '\n' | sort -u
}

# Function to simulate AZ failure by stopping instances
simulate_az_failure() {
    local target_az=$1
    log_test "INFO" "Simulating failure in AZ: $target_az"
    
    # Get instances in the target AZ
    local instances_in_az=$(aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query "AutoScalingGroups[0].Instances[?AvailabilityZone=='$target_az'].InstanceId" \
        --output text)
    
    if [ -n "$instances_in_az" ]; then
        log_test "INFO" "Stopping instances in AZ $target_az: $instances_in_az"
        aws ec2 stop-instances --instance-ids $instances_in_az > /dev/null
        echo "$instances_in_az"
    else
        log_test "INFO" "No instances found in AZ $target_az"
        echo ""
    fi
}

# Function to restore instances after AZ failure simulation
restore_az_instances() {
    local stopped_instances=$1
    if [ -n "$stopped_instances" ]; then
        log_test "INFO" "Restoring instances: $stopped_instances"
        aws ec2 start-instances --instance-ids $stopped_instances > /dev/null
    fi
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

# Function to get healthy target count
get_healthy_target_count() {
    aws elbv2 describe-target-health \
        --target-group-arn "$TARGET_GROUP_ARN" \
        --query 'TargetHealthDescriptions[?TargetHealth.State==`healthy`] | length(@)' \
        --output text
}

# Function to test application availability
test_application_availability() {
    local max_attempts=3
    local attempt=1
    
    while [ $attempt -le $max_attempts ]; do
        local response_code=$(curl -s -o /dev/null -w "%{http_code}" "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
        if [ "$response_code" = "200" ]; then
            return 0
        fi
        log_test "INFO" "Attempt $attempt: HTTP $response_code"
        ((attempt++))
        sleep 5
    done
    return 1
}

# Test 1: Verify initial multi-AZ distribution
echo -e "\n${YELLOW}Test 1: Initial Multi-AZ Distribution${NC}"
echo "------------------------------------"

# Get current instance distribution
instance_az_data=$(get_asg_instances_by_az)
log_test "INFO" "Current ASG instances and their AZs:"
echo "$instance_az_data" | while read instance_id az; do
    log_test "INFO" "  Instance $instance_id in AZ $az"
done

# Count unique AZs
unique_azs=$(echo "$instance_az_data" | awk '{print $2}' | sort -u | wc -l)
total_instances=$(echo "$instance_az_data" | wc -l)

log_test "INFO" "Total instances: $total_instances"
log_test "INFO" "Unique AZs: $unique_azs"

if [ "$unique_azs" -ge 2 ]; then
    log_test "PASS" "Instances are distributed across multiple AZs ($unique_azs AZs)"
else
    log_test "FAIL" "Instances are not distributed across multiple AZs (only $unique_azs AZ)"
fi

if [ "$total_instances" -ge 2 ]; then
    log_test "PASS" "Minimum instance count met for high availability testing"
else
    log_test "FAIL" "Insufficient instances for high availability testing"
fi

# Test 2: Verify healthy targets distribution
echo -e "\n${YELLOW}Test 2: Healthy Targets Distribution${NC}"
echo "-----------------------------------"

healthy_targets_az=$(get_healthy_targets_by_az)
log_test "INFO" "Healthy targets and their AZs:"
echo "$healthy_targets_az" | while read instance_id az; do
    log_test "INFO" "  Target $instance_id in AZ $az"
done

healthy_azs=$(echo "$healthy_targets_az" | awk '{print $2}' | sort -u | wc -l)
healthy_count=$(echo "$healthy_targets_az" | wc -l)

log_test "INFO" "Healthy targets: $healthy_count"
log_test "INFO" "AZs with healthy targets: $healthy_azs"

if [ "$healthy_azs" -ge 2 ]; then
    log_test "PASS" "Healthy targets are distributed across multiple AZs"
else
    log_test "FAIL" "Healthy targets are not distributed across multiple AZs"
fi

# Test 3: Baseline application availability
echo -e "\n${YELLOW}Test 3: Baseline Application Availability${NC}"
echo "----------------------------------------"

if test_application_availability; then
    log_test "PASS" "Application is available before failover test"
else
    log_test "FAIL" "Application is not available before failover test"
fi

# Test 4: Simulate AZ failure
echo -e "\n${YELLOW}Test 4: AZ Failure Simulation${NC}"
echo "-----------------------------"

# Select an AZ with instances for failure simulation
target_az=$(echo "$instance_az_data" | awk '{print $2}' | sort -u | head -1)
log_test "INFO" "Selected AZ for failure simulation: $target_az"

# Record initial state
initial_healthy_count=$(get_healthy_target_count)
log_test "INFO" "Initial healthy target count: $initial_healthy_count"

# Simulate AZ failure
stopped_instances=$(simulate_az_failure "$target_az")

if [ -n "$stopped_instances" ]; then
    log_test "INFO" "AZ failure simulation initiated for AZ: $target_az"
    
    # Wait for health checks to detect the failure
    log_test "INFO" "Waiting for health checks to detect instance failures..."
    sleep 120  # Wait 2 minutes for health checks to detect failure
    
    # Check if healthy target count decreased
    current_healthy_count=$(get_healthy_target_count)
    log_test "INFO" "Current healthy target count: $current_healthy_count"
    
    if [ "$current_healthy_count" -lt "$initial_healthy_count" ]; then
        log_test "PASS" "Health checks detected AZ failure (healthy targets decreased)"
    else
        log_test "INFO" "Health checks may not have detected failure yet (targets still healthy)"
    fi
else
    log_test "FAIL" "No instances found in selected AZ for failure simulation"
fi

# Test 5: Application availability during AZ failure
echo -e "\n${YELLOW}Test 5: Application Availability During AZ Failure${NC}"
echo "-------------------------------------------------"

if test_application_availability; then
    log_test "PASS" "Application remained available during AZ failure"
else
    log_test "FAIL" "Application became unavailable during AZ failure"
fi

# Test 6: ASG response to AZ failure
echo -e "\n${YELLOW}Test 6: ASG Response to AZ Failure${NC}"
echo "---------------------------------"

log_test "INFO" "Waiting for ASG to respond to instance failures..."

# Wait for ASG to launch replacement instances
sleep 300  # Wait 5 minutes for ASG to respond

# Check if ASG launched replacement instances
current_instance_count=$(aws autoscaling describe-auto-scaling-groups \
    --auto-scaling-group-names "$ASG_NAME" \
    --query 'AutoScalingGroups[0].Instances | length(@)' \
    --output text)

log_test "INFO" "Current ASG instance count: $current_instance_count"

# Get new instance distribution
new_instance_az_data=$(get_asg_instances_by_az)
log_test "INFO" "Current instance distribution after AZ failure:"
echo "$new_instance_az_data" | while read instance_id az; do
    local state=$(aws ec2 describe-instances \
        --instance-ids "$instance_id" \
        --query 'Reservations[0].Instances[0].State.Name' \
        --output text 2>/dev/null || echo "unknown")
    log_test "INFO" "  Instance $instance_id in AZ $az (state: $state)"
done

# Check if ASG maintained desired capacity
asg_desired_capacity=$(aws autoscaling describe-auto-scaling-groups \
    --auto-scaling-group-names "$ASG_NAME" \
    --query 'AutoScalingGroups[0].DesiredCapacity' \
    --output text)

if [ "$current_instance_count" -ge "$asg_desired_capacity" ]; then
    log_test "PASS" "ASG maintained desired capacity during AZ failure"
else
    log_test "INFO" "ASG is working to restore desired capacity (current: $current_instance_count, desired: $asg_desired_capacity)"
fi

# Test 7: Traffic redistribution verification
echo -e "\n${YELLOW}Test 7: Traffic Redistribution Verification${NC}"
echo "------------------------------------------"

# Make multiple requests to verify traffic distribution
declare -A az_hits
total_requests=20
successful_requests=0

for i in $(seq 1 $total_requests); do
    response=$(curl -s "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30 2>/dev/null || echo "")
    if echo "$response" | grep -q "Three-Tier Web Application"; then
        ((successful_requests++))
        
        # Try to extract AZ information from response (if available)
        az_info=$(echo "$response" | grep -o 'us-west-[0-9][a-z]' | head -1)
        if [ -n "$az_info" ]; then
            ((az_hits["$az_info"]++))
        fi
    fi
    sleep 1
done

log_test "INFO" "Successful requests: $successful_requests/$total_requests"

if [ "$successful_requests" -ge $((total_requests * 80 / 100)) ]; then
    log_test "PASS" "Traffic redistribution successful (>80% success rate)"
else
    log_test "FAIL" "Traffic redistribution failed (<80% success rate)"
fi

# Show AZ distribution if available
if [ ${#az_hits[@]} -gt 0 ]; then
    log_test "INFO" "Traffic distribution by AZ:"
    for az in "${!az_hits[@]}"; do
        log_test "INFO" "  AZ $az: ${az_hits[$az]} requests"
    done
fi

# Test 8: Recovery after AZ restoration
echo -e "\n${YELLOW}Test 8: Recovery After AZ Restoration${NC}"
echo "------------------------------------"

# Restore stopped instances
if [ -n "$stopped_instances" ]; then
    restore_az_instances "$stopped_instances"
    log_test "INFO" "Initiated restoration of stopped instances"
    
    # Wait for instances to start
    log_test "INFO" "Waiting for instances to start and become healthy..."
    sleep 300  # Wait 5 minutes for instances to start and pass health checks
    
    # Check final state
    final_healthy_count=$(get_healthy_target_count)
    final_instance_count=$(aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query 'AutoScalingGroups[0].Instances | length(@)' \
        --output text)
    
    log_test "INFO" "Final healthy target count: $final_healthy_count"
    log_test "INFO" "Final ASG instance count: $final_instance_count"
    
    if [ "$final_healthy_count" -ge "$initial_healthy_count" ]; then
        log_test "PASS" "System recovered to initial healthy state"
    else
        log_test "INFO" "System is still recovering (current: $final_healthy_count, initial: $initial_healthy_count)"
    fi
fi

# Test 9: Final application availability
echo -e "\n${YELLOW}Test 9: Final Application Availability${NC}"
echo "-------------------------------------"

if test_application_availability; then
    log_test "PASS" "Application is available after AZ failure and recovery"
else
    log_test "FAIL" "Application is not available after AZ failure and recovery"
fi

# Test 10: Multi-AZ distribution verification
echo -e "\n${YELLOW}Test 10: Final Multi-AZ Distribution Verification${NC}"
echo "------------------------------------------------"

final_instance_az_data=$(get_asg_instances_by_az)
final_unique_azs=$(echo "$final_instance_az_data" | awk '{print $2}' | sort -u | wc -l)

log_test "INFO" "Final instance distribution:"
echo "$final_instance_az_data" | while read instance_id az; do
    local state=$(aws ec2 describe-instances \
        --instance-ids "$instance_id" \
        --query 'Reservations[0].Instances[0].State.Name' \
        --output text 2>/dev/null || echo "unknown")
    log_test "INFO" "  Instance $instance_id in AZ $az (state: $state)"
done

if [ "$final_unique_azs" -ge 2 ]; then
    log_test "PASS" "Multi-AZ distribution maintained after failover test"
else
    log_test "FAIL" "Multi-AZ distribution not maintained after failover test"
fi

echo -e "\n${GREEN}Cross-AZ Failover Integration Tests Completed Successfully${NC}"
echo "=========================================================="