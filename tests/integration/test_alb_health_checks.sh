#!/bin/bash

# Integration test for ALB health check functionality
# Tests Application Load Balancer health checks and target group monitoring

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_TIMEOUT=300
HEALTH_CHECK_INTERVAL=30

echo -e "${YELLOW}Starting ALB Health Check Integration Tests${NC}"
echo "=============================================="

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

if [ -z "$ALB_DNS_NAME" ] || [ -z "$TARGET_GROUP_ARN" ] || [ -z "$ASG_NAME" ]; then
    log_test "FAIL" "Could not retrieve required Terraform outputs. Ensure infrastructure is deployed."
fi

log_test "INFO" "ALB DNS Name: $ALB_DNS_NAME"
log_test "INFO" "Target Group ARN: $TARGET_GROUP_ARN"
log_test "INFO" "Auto Scaling Group: $ASG_NAME"

# Test 1: Verify ALB is accessible and responding
echo -e "\n${YELLOW}Test 1: ALB Accessibility${NC}"
echo "------------------------"

response_code=$(curl -s -o /dev/null -w "%{http_code}" "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
if [ "$response_code" = "200" ]; then
    log_test "PASS" "ALB is accessible and returning HTTP 200"
else
    log_test "FAIL" "ALB returned HTTP $response_code instead of 200"
fi

# Test 2: Verify health check endpoint
echo -e "\n${YELLOW}Test 2: Health Check Endpoint${NC}"
echo "-----------------------------"

health_response=$(curl -s "http://$ALB_DNS_NAME/health" --connect-timeout 10 --max-time 30)
if echo "$health_response" | grep -q "OK"; then
    log_test "PASS" "Health check endpoint is responding correctly"
else
    log_test "FAIL" "Health check endpoint not responding as expected"
fi

# Test 3: Verify target group health status
echo -e "\n${YELLOW}Test 3: Target Group Health Status${NC}"
echo "----------------------------------"

# Get target group health
target_health=$(aws elbv2 describe-target-health --target-group-arn "$TARGET_GROUP_ARN" --output json)
healthy_targets=$(echo "$target_health" | jq -r '.TargetHealthDescriptions[] | select(.TargetHealth.State == "healthy") | .Target.Id' | wc -l)
total_targets=$(echo "$target_health" | jq -r '.TargetHealthDescriptions | length')

log_test "INFO" "Healthy targets: $healthy_targets/$total_targets"

if [ "$healthy_targets" -ge 2 ]; then
    log_test "PASS" "At least 2 targets are healthy (meeting minimum requirement)"
else
    log_test "FAIL" "Less than 2 targets are healthy (minimum requirement not met)"
fi

# Test 4: Verify health check configuration matches requirements
echo -e "\n${YELLOW}Test 4: Health Check Configuration${NC}"
echo "---------------------------------"

target_group_config=$(aws elbv2 describe-target-groups --target-group-arns "$TARGET_GROUP_ARN" --output json)
health_check_interval=$(echo "$target_group_config" | jq -r '.TargetGroups[0].HealthCheckIntervalSeconds')
health_check_timeout=$(echo "$target_group_config" | jq -r '.TargetGroups[0].HealthCheckTimeoutSeconds')
healthy_threshold=$(echo "$target_group_config" | jq -r '.TargetGroups[0].HealthyThresholdCount')
unhealthy_threshold=$(echo "$target_group_config" | jq -r '.TargetGroups[0].UnhealthyThresholdCount')
health_check_path=$(echo "$target_group_config" | jq -r '.TargetGroups[0].HealthCheckPath')

log_test "INFO" "Health check interval: ${health_check_interval}s (expected: 30s)"
log_test "INFO" "Health check timeout: ${health_check_timeout}s (expected: 5s)"
log_test "INFO" "Healthy threshold: $healthy_threshold (expected: 2)"
log_test "INFO" "Unhealthy threshold: $unhealthy_threshold (expected: 2)"
log_test "INFO" "Health check path: $health_check_path (expected: /)"

# Validate configuration against requirements
if [ "$health_check_interval" = "30" ]; then
    log_test "PASS" "Health check interval matches requirement (30 seconds)"
else
    log_test "FAIL" "Health check interval ($health_check_interval) does not match requirement (30 seconds)"
fi

if [ "$health_check_timeout" = "5" ]; then
    log_test "PASS" "Health check timeout matches requirement (5 seconds)"
else
    log_test "FAIL" "Health check timeout ($health_check_timeout) does not match requirement (5 seconds)"
fi

if [ "$healthy_threshold" = "2" ] && [ "$unhealthy_threshold" = "2" ]; then
    log_test "PASS" "Health check thresholds match requirements (2 consecutive checks)"
else
    log_test "FAIL" "Health check thresholds do not match requirements"
fi

if [ "$health_check_path" = "/" ]; then
    log_test "PASS" "Health check path matches requirement (/)"
else
    log_test "FAIL" "Health check path ($health_check_path) does not match requirement (/)"
fi

# Test 5: Response time validation
echo -e "\n${YELLOW}Test 5: Response Time Validation${NC}"
echo "--------------------------------"

total_time=0
request_count=5

for i in $(seq 1 $request_count); do
    response_time=$(curl -s -o /dev/null -w "%{time_total}" "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
    total_time=$(echo "$total_time + $response_time" | bc -l)
    log_test "INFO" "Request $i response time: ${response_time}s"
done

average_time=$(echo "scale=3; $total_time / $request_count" | bc -l)
log_test "INFO" "Average response time: ${average_time}s"

# Check if average response time is reasonable (under 1 second)
if (( $(echo "$average_time < 1.0" | bc -l) )); then
    log_test "PASS" "Average response time is acceptable (< 1.0s)"
else
    log_test "FAIL" "Average response time is too high (>= 1.0s)"
fi

# Test 6: Verify load distribution across targets
echo -e "\n${YELLOW}Test 6: Load Distribution Test${NC}"
echo "-----------------------------"

# Make multiple requests and check if they hit different instances
declare -A instance_hits
total_requests=20

for i in $(seq 1 $total_requests); do
    response=$(curl -s "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
    # Extract instance ID from the response (assuming it's displayed on the page)
    instance_id=$(echo "$response" | grep -o 'i-[a-f0-9]\{8,17\}' | head -1)
    if [ -n "$instance_id" ]; then
        ((instance_hits["$instance_id"]++))
    fi
done

log_test "INFO" "Request distribution across instances:"
unique_instances=0
for instance in "${!instance_hits[@]}"; do
    log_test "INFO" "  Instance $instance: ${instance_hits[$instance]} requests"
    ((unique_instances++))
done

if [ "$unique_instances" -ge 2 ]; then
    log_test "PASS" "Load is being distributed across multiple instances ($unique_instances instances)"
else
    log_test "FAIL" "Load is not being distributed properly (only $unique_instances instance(s) receiving traffic)"
fi

echo -e "\n${GREEN}ALB Health Check Integration Tests Completed Successfully${NC}"
echo "========================================================"