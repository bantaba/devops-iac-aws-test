#!/bin/bash

# Configuration file for integration tests
# Contains common settings and environment variables

# Test execution settings
export TEST_TIMEOUT=600          # Default timeout for test operations (10 minutes)
export POLL_INTERVAL=30          # Default polling interval (30 seconds)
export MAX_RETRIES=3             # Maximum retry attempts for operations
export LOAD_TEST_DURATION=600    # Duration for load testing (10 minutes)

# AWS specific settings
export AWS_DEFAULT_REGION=${AWS_DEFAULT_REGION:-us-west-1}
export AWS_CLI_OUTPUT=${AWS_CLI_OUTPUT:-json}

# Application specific settings
export EXPECTED_HTTP_CODE=200
export HEALTH_CHECK_PATH="/health"
export HEALTH_CHECK_RESPONSE="OK"

# Auto Scaling Group settings (from requirements)
export ASG_MIN_SIZE=2
export ASG_MAX_SIZE=6
export ASG_DESIRED_CAPACITY=2
export HEALTH_CHECK_GRACE_PERIOD=300

# Scaling policy thresholds (from requirements)
export CPU_SCALE_UP_THRESHOLD=70
export CPU_SCALE_DOWN_THRESHOLD=25
export SCALING_EVALUATION_PERIODS=2
export SCALING_PERIOD=300
export SCALING_COOLDOWN=300

# Load balancer settings (from requirements)
export ALB_HEALTH_CHECK_INTERVAL=30
export ALB_HEALTH_CHECK_TIMEOUT=5
export ALB_HEALTHY_THRESHOLD=2
export ALB_UNHEALTHY_THRESHOLD=2

# Test data and logging
export TEST_LOG_LEVEL=${TEST_LOG_LEVEL:-INFO}
export TEST_PARALLEL_REQUESTS=20
export TEST_SUCCESS_THRESHOLD=80  # Percentage of successful requests required

# Colors for output (if not already defined)
export RED='\033[0;31m'
export GREEN='\033[0;32m'
export YELLOW='\033[1;33m'
export BLUE='\033[0;34m'
export NC='\033[0m'

# Function to validate configuration
validate_test_config() {
    local errors=0
    
    # Check required environment variables
    if [ -z "$AWS_DEFAULT_REGION" ]; then
        echo "ERROR: AWS_DEFAULT_REGION not set"
        ((errors++))
    fi
    
    # Validate numeric values
    if ! [[ "$TEST_TIMEOUT" =~ ^[0-9]+$ ]] || [ "$TEST_TIMEOUT" -le 0 ]; then
        echo "ERROR: TEST_TIMEOUT must be a positive integer"
        ((errors++))
    fi
    
    if ! [[ "$POLL_INTERVAL" =~ ^[0-9]+$ ]] || [ "$POLL_INTERVAL" -le 0 ]; then
        echo "ERROR: POLL_INTERVAL must be a positive integer"
        ((errors++))
    fi
    
    # Validate threshold values
    if ! [[ "$CPU_SCALE_UP_THRESHOLD" =~ ^[0-9]+$ ]] || [ "$CPU_SCALE_UP_THRESHOLD" -le 0 ] || [ "$CPU_SCALE_UP_THRESHOLD" -gt 100 ]; then
        echo "ERROR: CPU_SCALE_UP_THRESHOLD must be between 1 and 100"
        ((errors++))
    fi
    
    if ! [[ "$CPU_SCALE_DOWN_THRESHOLD" =~ ^[0-9]+$ ]] || [ "$CPU_SCALE_DOWN_THRESHOLD" -le 0 ] || [ "$CPU_SCALE_DOWN_THRESHOLD" -gt 100 ]; then
        echo "ERROR: CPU_SCALE_DOWN_THRESHOLD must be between 1 and 100"
        ((errors++))
    fi
    
    if [ "$CPU_SCALE_DOWN_THRESHOLD" -ge "$CPU_SCALE_UP_THRESHOLD" ]; then
        echo "ERROR: CPU_SCALE_DOWN_THRESHOLD must be less than CPU_SCALE_UP_THRESHOLD"
        ((errors++))
    fi
    
    return $errors
}

# Function to display configuration
display_test_config() {
    echo "Integration Test Configuration:"
    echo "=============================="
    echo "Test Timeout: ${TEST_TIMEOUT}s"
    echo "Poll Interval: ${POLL_INTERVAL}s"
    echo "Max Retries: $MAX_RETRIES"
    echo "Load Test Duration: ${LOAD_TEST_DURATION}s"
    echo ""
    echo "AWS Region: $AWS_DEFAULT_REGION"
    echo "AWS CLI Output: $AWS_CLI_OUTPUT"
    echo ""
    echo "ASG Configuration:"
    echo "  Min Size: $ASG_MIN_SIZE"
    echo "  Max Size: $ASG_MAX_SIZE"
    echo "  Desired Capacity: $ASG_DESIRED_CAPACITY"
    echo "  Health Check Grace Period: ${HEALTH_CHECK_GRACE_PERIOD}s"
    echo ""
    echo "Scaling Thresholds:"
    echo "  Scale Up CPU: ${CPU_SCALE_UP_THRESHOLD}%"
    echo "  Scale Down CPU: ${CPU_SCALE_DOWN_THRESHOLD}%"
    echo "  Evaluation Periods: $SCALING_EVALUATION_PERIODS"
    echo "  Period: ${SCALING_PERIOD}s"
    echo "  Cooldown: ${SCALING_COOLDOWN}s"
    echo ""
    echo "Load Balancer Settings:"
    echo "  Health Check Interval: ${ALB_HEALTH_CHECK_INTERVAL}s"
    echo "  Health Check Timeout: ${ALB_HEALTH_CHECK_TIMEOUT}s"
    echo "  Healthy Threshold: $ALB_HEALTHY_THRESHOLD"
    echo "  Unhealthy Threshold: $ALB_UNHEALTHY_THRESHOLD"
    echo ""
}

# Export functions
export -f validate_test_config
export -f display_test_config