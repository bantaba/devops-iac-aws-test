#!/bin/bash

# Integration test for Auto Scaling policies and load testing
# Tests CPU-based scaling policies and CloudWatch alarm integration

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEST_TIMEOUT=900  # 15 minutes for scaling operations
POLL_INTERVAL=60  # Check every minute
LOAD_DURATION=600 # 10 minutes of load
CPU_THRESHOLD_HIGH=70
CPU_THRESHOLD_LOW=25

echo -e "${YELLOW}Starting Auto Scaling Policies Integration Tests${NC}"
echo "==============================================="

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
ASG_NAME=$(get_terraform_output "autoscaling_group_name")

if [ -z "$ALB_DNS_NAME" ] || [ -z "$ASG_NAME" ]; then
    log_test "FAIL" "Could not retrieve required Terraform outputs. Ensure infrastructure is deployed."
fi

log_test "INFO" "ALB DNS Name: $ALB_DNS_NAME"
log_test "INFO" "Auto Scaling Group: $ASG_NAME"

# Function to get ASG instance count
get_asg_instance_count() {
    aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query 'AutoScalingGroups[0].Instances | length(@)' \
        --output text
}

# Function to get ASG instance IDs
get_asg_instance_ids() {
    aws autoscaling describe-auto-scaling-groups \
        --auto-scaling-group-names "$ASG_NAME" \
        --query 'AutoScalingGroups[0].Instances[].InstanceId' \
        --output text
}

# Function to get average CPU utilization for ASG
get_asg_cpu_utilization() {
    local end_time=$(date -u +"%Y-%m-%dT%H:%M:%S")
    local start_time=$(date -u -d '5 minutes ago' +"%Y-%m-%dT%H:%M:%S")
    
    aws cloudwatch get-metric-statistics \
        --namespace "AWS/EC2" \
        --metric-name "CPUUtilization" \
        --dimensions Name=AutoScalingGroupName,Value="$ASG_NAME" \
        --start-time "$start_time" \
        --end-time "$end_time" \
        --period 300 \
        --statistics Average \
        --query 'Datapoints[0].Average' \
        --output text 2>/dev/null || echo "0"
}

# Function to install stress-ng on instances
install_stress_tools() {
    local instance_ids=($1)
    log_test "INFO" "Installing stress-ng on instances for load testing..."
    
    for instance_id in "${instance_ids[@]}"; do
        log_test "INFO" "Installing stress-ng on instance: $instance_id"
        
        # Create stress installation script
        cat > /tmp/install_stress.sh << 'EOF'
#!/bin/bash
sudo apt-get update -y
sudo apt-get install -y stress-ng
EOF
        
        # Copy and execute script on instance
        aws ssm send-command \
            --instance-ids "$instance_id" \
            --document-name "AWS-RunShellScript" \
            --parameters 'commands=["sudo apt-get update -y", "sudo apt-get install -y stress-ng"]' \
            --output text > /dev/null 2>&1 || true
    done
    
    # Wait for installation to complete
    sleep 60
}

# Function to generate CPU load on instances
generate_cpu_load() {
    local instance_ids=($1)
    local duration=$2
    
    log_test "INFO" "Generating CPU load on instances for $duration seconds..."
    
    for instance_id in "${instance_ids[@]}"; do
        log_test "INFO" "Starting CPU stress on instance: $instance_id"
        
        # Start CPU stress (use all available cores at 80% load)
        aws ssm send-command \
            --instance-ids "$instance_id" \
            --document-name "AWS-RunShellScript" \
            --parameters "commands=[\"nohup stress-ng --cpu 0 --cpu-load 80 --timeout ${duration}s > /dev/null 2>&1 &\"]" \
            --output text > /dev/null 2>&1 || true
    done
}

# Function to stop CPU load on instances
stop_cpu_load() {
    local instance_ids=($1)
    
    log_test "INFO" "Stopping CPU load on instances..."
    
    for instance_id in "${instance_ids[@]}"; do
        log_test "INFO" "Stopping CPU stress on instance: $instance_id"
        
        # Kill stress-ng processes
        aws ssm send-command \
            --instance-ids "$instance_id" \
            --document-name "AWS-RunShellScript" \
            --parameters 'commands=["sudo pkill -f stress-ng"]' \
            --output text > /dev/null 2>&1 || true
    done
}

# Function to wait for scaling action
wait_for_scaling() {
    local expected_count=$1
    local timeout=$2
    local description=$3
    
    local elapsed=0
    while [ $elapsed -lt $timeout ]; do
        local current_count=$(get_asg_instance_count)
        log_test "INFO" "$description: $current_count instances (expected: $expected_count)"
        
        if [ "$current_count" = "$expected_count" ]; then
            return 0
        fi
        
        sleep $POLL_INTERVAL
        elapsed=$((elapsed + POLL_INTERVAL))
    done
    
    return 1
}

# Test 1: Verify scaling policies exist
echo -e "\n${YELLOW}Test 1: Scaling Policies Configuration${NC}"
echo "-------------------------------------"

# Get scaling policies
scale_up_policy=$(aws autoscaling describe-policies \
    --auto-scaling-group-name "$ASG_NAME" \
    --query 'ScalingPolicies[?contains(PolicyName, `scale-up`)].PolicyARN' \
    --output text)

scale_down_policy=$(aws autoscaling describe-policies \
    --auto-scaling-group-name "$ASG_NAME" \
    --query 'ScalingPolicies[?contains(PolicyName, `scale-down`)].PolicyARN' \
    --output text)

if [ -n "$scale_up_policy" ]; then
    log_test "PASS" "Scale-up policy exists: $scale_up_policy"
else
    log_test "FAIL" "Scale-up policy not found"
fi

if [ -n "$scale_down_policy" ]; then
    log_test "PASS" "Scale-down policy exists: $scale_down_policy"
else
    log_test "FAIL" "Scale-down policy not found"
fi

# Test 2: Verify CloudWatch alarms exist
echo -e "\n${YELLOW}Test 2: CloudWatch Alarms Configuration${NC}"
echo "--------------------------------------"

# Check for CPU high alarm
cpu_high_alarm=$(aws cloudwatch describe-alarms \
    --alarm-names "*cpu-high*" \
    --query 'MetricAlarms[?contains(AlarmName, `cpu-high`)].AlarmName' \
    --output text)

cpu_low_alarm=$(aws cloudwatch describe-alarms \
    --alarm-names "*cpu-low*" \
    --query 'MetricAlarms[?contains(AlarmName, `cpu-low`)].AlarmName' \
    --output text)

if [ -n "$cpu_high_alarm" ]; then
    log_test "PASS" "CPU high alarm exists: $cpu_high_alarm"
else
    log_test "FAIL" "CPU high alarm not found"
fi

if [ -n "$cpu_low_alarm" ]; then
    log_test "PASS" "CPU low alarm exists: $cpu_low_alarm"
else
    log_test "FAIL" "CPU low alarm not found"
fi

# Test 3: Verify initial state
echo -e "\n${YELLOW}Test 3: Initial State Verification${NC}"
echo "---------------------------------"

initial_instance_count=$(get_asg_instance_count)
initial_cpu=$(get_asg_cpu_utilization)

log_test "INFO" "Initial instance count: $initial_instance_count"
log_test "INFO" "Initial CPU utilization: $initial_cpu%"

if [ "$initial_instance_count" -ge 2 ]; then
    log_test "PASS" "ASG has minimum required instances"
else
    log_test "FAIL" "ASG does not have minimum required instances"
fi

# Test 4: Scale-up test (CPU load generation)
echo -e "\n${YELLOW}Test 4: Scale-Up Policy Test${NC}"
echo "----------------------------"

# Get current instances
instance_ids=($(get_asg_instance_ids))
log_test "INFO" "Current instances: ${instance_ids[*]}"

# Install stress tools
install_stress_tools "${instance_ids[*]}"

# Generate high CPU load
log_test "INFO" "Generating high CPU load to trigger scale-up..."
generate_cpu_load "${instance_ids[*]}" $LOAD_DURATION

# Monitor CPU utilization
log_test "INFO" "Monitoring CPU utilization for scale-up trigger..."
scale_up_triggered=false

for i in $(seq 1 10); do
    sleep 60  # Wait 1 minute between checks
    current_cpu=$(get_asg_cpu_utilization)
    log_test "INFO" "Current CPU utilization: $current_cpu% (threshold: $CPU_THRESHOLD_HIGH%)"
    
    if (( $(echo "$current_cpu > $CPU_THRESHOLD_HIGH" | bc -l) )); then
        log_test "INFO" "CPU threshold exceeded, waiting for scaling action..."
        scale_up_triggered=true
        break
    fi
done

if [ "$scale_up_triggered" = true ]; then
    # Wait for scale-up action
    expected_count=$((initial_instance_count + 1))
    if wait_for_scaling $expected_count $TEST_TIMEOUT "Scale-up progress"; then
        log_test "PASS" "Scale-up policy successfully triggered and executed"
        new_instance_count=$(get_asg_instance_count)
    else
        log_test "FAIL" "Scale-up policy did not execute within timeout"
    fi
else
    log_test "FAIL" "CPU load did not exceed threshold to trigger scale-up"
fi

# Test 5: Application availability during scaling
echo -e "\n${YELLOW}Test 5: Application Availability During Scale-Up${NC}"
echo "-----------------------------------------------"

response_code=$(curl -s -o /dev/null -w "%{http_code}" "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
if [ "$response_code" = "200" ]; then
    log_test "PASS" "Application remained available during scale-up"
else
    log_test "FAIL" "Application became unavailable during scale-up (HTTP $response_code)"
fi

# Test 6: Scale-down test (stop CPU load)
echo -e "\n${YELLOW}Test 6: Scale-Down Policy Test${NC}"
echo "------------------------------"

# Stop CPU load
current_instance_ids=($(get_asg_instance_ids))
stop_cpu_load "${current_instance_ids[*]}"

log_test "INFO" "CPU load stopped, waiting for CPU utilization to decrease..."

# Wait for CPU to drop and trigger scale-down
scale_down_triggered=false
for i in $(seq 1 15); do
    sleep 60  # Wait 1 minute between checks
    current_cpu=$(get_asg_cpu_utilization)
    log_test "INFO" "Current CPU utilization: $current_cpu% (threshold: $CPU_THRESHOLD_LOW%)"
    
    if (( $(echo "$current_cpu < $CPU_THRESHOLD_LOW" | bc -l) )); then
        log_test "INFO" "CPU below threshold, waiting for scale-down action..."
        scale_down_triggered=true
        break
    fi
done

if [ "$scale_down_triggered" = true ]; then
    # Wait for scale-down action (back to original count)
    if wait_for_scaling $initial_instance_count $TEST_TIMEOUT "Scale-down progress"; then
        log_test "PASS" "Scale-down policy successfully triggered and executed"
    else
        log_test "FAIL" "Scale-down policy did not execute within timeout"
    fi
else
    log_test "FAIL" "CPU utilization did not drop below threshold to trigger scale-down"
fi

# Test 7: Verify scaling policy configuration
echo -e "\n${YELLOW}Test 7: Scaling Policy Configuration Validation${NC}"
echo "----------------------------------------------"

# Get detailed policy configuration
scale_up_config=$(aws autoscaling describe-policies \
    --auto-scaling-group-name "$ASG_NAME" \
    --query 'ScalingPolicies[?contains(PolicyName, `scale-up`)]' \
    --output json)

scale_down_config=$(aws autoscaling describe-policies \
    --auto-scaling-group-name "$ASG_NAME" \
    --query 'ScalingPolicies[?contains(PolicyName, `scale-down`)]' \
    --output json)

# Validate scale-up policy
scale_up_adjustment=$(echo "$scale_up_config" | jq -r '.[0].ScalingAdjustment')
scale_up_cooldown=$(echo "$scale_up_config" | jq -r '.[0].Cooldown')

log_test "INFO" "Scale-up adjustment: $scale_up_adjustment (expected: 1)"
log_test "INFO" "Scale-up cooldown: $scale_up_cooldown (expected: 300)"

if [ "$scale_up_adjustment" = "1" ]; then
    log_test "PASS" "Scale-up adjustment matches requirement"
else
    log_test "FAIL" "Scale-up adjustment does not match requirement"
fi

if [ "$scale_up_cooldown" = "300" ]; then
    log_test "PASS" "Scale-up cooldown matches requirement"
else
    log_test "FAIL" "Scale-up cooldown does not match requirement"
fi

# Validate scale-down policy
scale_down_adjustment=$(echo "$scale_down_config" | jq -r '.[0].ScalingAdjustment')
scale_down_cooldown=$(echo "$scale_down_config" | jq -r '.[0].Cooldown')

log_test "INFO" "Scale-down adjustment: $scale_down_adjustment (expected: -1)"
log_test "INFO" "Scale-down cooldown: $scale_down_cooldown (expected: 300)"

if [ "$scale_down_adjustment" = "-1" ]; then
    log_test "PASS" "Scale-down adjustment matches requirement"
else
    log_test "FAIL" "Scale-down adjustment does not match requirement"
fi

if [ "$scale_down_cooldown" = "300" ]; then
    log_test "PASS" "Scale-down cooldown matches requirement"
else
    log_test "FAIL" "Scale-down cooldown does not match requirement"
fi

# Test 8: Final state verification
echo -e "\n${YELLOW}Test 8: Final State Verification${NC}"
echo "--------------------------------"

final_instance_count=$(get_asg_instance_count)
final_cpu=$(get_asg_cpu_utilization)

log_test "INFO" "Final instance count: $final_instance_count"
log_test "INFO" "Final CPU utilization: $final_cpu%"

if [ "$final_instance_count" = "$initial_instance_count" ]; then
    log_test "PASS" "ASG returned to initial instance count after scaling test"
else
    log_test "INFO" "ASG instance count: $final_instance_count (initial: $initial_instance_count)"
fi

# Final application availability check
response_code=$(curl -s -o /dev/null -w "%{http_code}" "http://$ALB_DNS_NAME" --connect-timeout 10 --max-time 30)
if [ "$response_code" = "200" ]; then
    log_test "PASS" "Application is available after scaling tests"
else
    log_test "FAIL" "Application is not available after scaling tests (HTTP $response_code)"
fi

echo -e "\n${GREEN}Auto Scaling Policies Integration Tests Completed Successfully${NC}"
echo "=============================================================="