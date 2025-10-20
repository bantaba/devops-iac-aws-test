#!/bin/bash

# Master test runner for all high availability integration tests
# Executes all test suites in sequence with proper error handling

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Test configuration
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOG_DIR="$SCRIPT_DIR/logs"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")

# Create logs directory
mkdir -p "$LOG_DIR"

echo -e "${BLUE}High Availability Integration Test Suite${NC}"
echo -e "${BLUE}=======================================${NC}"
echo "Timestamp: $(date)"
echo "Project Root: $PROJECT_ROOT"
echo "Log Directory: $LOG_DIR"
echo ""

# Function to log test results
log_result() {
    local status=$1
    local message=$2
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    
    if [ "$status" = "PASS" ]; then
        echo -e "${GREEN}[PASS]${NC} $message"
        echo "[$timestamp] [PASS] $message" >> "$LOG_DIR/test_summary_$TIMESTAMP.log"
    elif [ "$status" = "FAIL" ]; then
        echo -e "${RED}[FAIL]${NC} $message"
        echo "[$timestamp] [FAIL] $message" >> "$LOG_DIR/test_summary_$TIMESTAMP.log"
    else
        echo -e "${YELLOW}[INFO]${NC} $message"
        echo "[$timestamp] [INFO] $message" >> "$LOG_DIR/test_summary_$TIMESTAMP.log"
    fi
}

# Function to run a test script
run_test() {
    local test_name=$1
    local test_script=$2
    local log_file="$LOG_DIR/${test_name}_$TIMESTAMP.log"
    
    echo -e "\n${YELLOW}Running: $test_name${NC}"
    echo "========================================"
    log_result "INFO" "Starting $test_name"
    
    if [ ! -f "$test_script" ]; then
        log_result "FAIL" "$test_name - Test script not found: $test_script"
        return 1
    fi
    
    # Make script executable
    chmod +x "$test_script"
    
    # Run the test and capture output
    if "$test_script" 2>&1 | tee "$log_file"; then
        log_result "PASS" "$test_name completed successfully"
        return 0
    else
        log_result "FAIL" "$test_name failed - check log: $log_file"
        return 1
    fi
}

# Function to check prerequisites
check_prerequisites() {
    echo -e "${YELLOW}Checking Prerequisites${NC}"
    echo "====================="
    
    # Check if AWS CLI is installed and configured
    if ! command -v aws &> /dev/null; then
        log_result "FAIL" "AWS CLI is not installed"
        return 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity &> /dev/null; then
        log_result "FAIL" "AWS credentials not configured or invalid"
        return 1
    fi
    
    # Check if jq is installed
    if ! command -v jq &> /dev/null; then
        log_result "FAIL" "jq is not installed (required for JSON parsing)"
        return 1
    fi
    
    # Check if curl is installed
    if ! command -v curl &> /dev/null; then
        log_result "FAIL" "curl is not installed (required for HTTP testing)"
        return 1
    fi
    
    # Check if bc is installed (for floating point calculations)
    if ! command -v bc &> /dev/null; then
        log_result "FAIL" "bc is not installed (required for calculations)"
        return 1
    fi
    
    # Check if Terraform is available and infrastructure is deployed
    cd "$PROJECT_ROOT"
    if ! terraform output alb_dns_name &> /dev/null; then
        log_result "FAIL" "Terraform infrastructure not deployed or outputs not available"
        return 1
    fi
    
    log_result "PASS" "All prerequisites met"
    return 0
}

# Function to generate test report
generate_report() {
    local report_file="$LOG_DIR/test_report_$TIMESTAMP.html"
    
    cat > "$report_file" << EOF
<!DOCTYPE html>
<html>
<head>
    <title>High Availability Integration Test Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        .header { background-color: #f0f0f0; padding: 10px; border-radius: 5px; }
        .pass { color: green; font-weight: bold; }
        .fail { color: red; font-weight: bold; }
        .info { color: blue; }
        .test-section { margin: 20px 0; padding: 10px; border: 1px solid #ddd; border-radius: 5px; }
        pre { background-color: #f5f5f5; padding: 10px; border-radius: 3px; overflow-x: auto; }
    </style>
</head>
<body>
    <div class="header">
        <h1>High Availability Integration Test Report</h1>
        <p><strong>Timestamp:</strong> $(date)</p>
        <p><strong>Project:</strong> Web Frontend High Availability</p>
    </div>
    
    <div class="test-section">
        <h2>Test Summary</h2>
        <pre>$(cat "$LOG_DIR/test_summary_$TIMESTAMP.log" 2>/dev/null || echo "No summary available")</pre>
    </div>
    
    <div class="test-section">
        <h2>Test Results</h2>
EOF

    # Add individual test results
    for test_log in "$LOG_DIR"/*_$TIMESTAMP.log; do
        if [ -f "$test_log" ] && [[ "$test_log" != *"test_summary"* ]]; then
            local test_name=$(basename "$test_log" "_$TIMESTAMP.log")
            cat >> "$report_file" << EOF
        <h3>$test_name</h3>
        <pre>$(cat "$test_log")</pre>
EOF
        fi
    done
    
    cat >> "$report_file" << EOF
    </div>
</body>
</html>
EOF
    
    log_result "INFO" "Test report generated: $report_file"
}

# Main execution
main() {
    local overall_result=0
    local tests_passed=0
    local tests_failed=0
    
    # Check prerequisites
    if ! check_prerequisites; then
        log_result "FAIL" "Prerequisites check failed - aborting test suite"
        exit 1
    fi
    
    # Define test suite
    declare -a test_suite=(
        "ALB_Health_Checks:$SCRIPT_DIR/test_alb_health_checks.sh"
        "ASG_Instance_Replacement:$SCRIPT_DIR/test_asg_instance_replacement.sh"
        "Scaling_Policies:$SCRIPT_DIR/test_scaling_policies.sh"
        "Cross_AZ_Failover:$SCRIPT_DIR/test_cross_az_failover.sh"
    )
    
    log_result "INFO" "Starting test suite with ${#test_suite[@]} tests"
    
    # Run each test
    for test_entry in "${test_suite[@]}"; do
        IFS=':' read -r test_name test_script <<< "$test_entry"
        
        if run_test "$test_name" "$test_script"; then
            ((tests_passed++))
        else
            ((tests_failed++))
            overall_result=1
        fi
    done
    
    # Generate summary
    echo -e "\n${BLUE}Test Suite Summary${NC}"
    echo "=================="
    log_result "INFO" "Tests Passed: $tests_passed"
    log_result "INFO" "Tests Failed: $tests_failed"
    log_result "INFO" "Total Tests: $((tests_passed + tests_failed))"
    
    # Generate report
    generate_report
    
    if [ $overall_result -eq 0 ]; then
        echo -e "\n${GREEN}All tests passed successfully!${NC}"
        log_result "PASS" "Test suite completed successfully"
    else
        echo -e "\n${RED}Some tests failed. Check logs for details.${NC}"
        log_result "FAIL" "Test suite completed with failures"
    fi
    
    echo -e "\nLogs available in: $LOG_DIR"
    echo "Test summary: $LOG_DIR/test_summary_$TIMESTAMP.log"
    
    exit $overall_result
}

# Handle script interruption
trap 'echo -e "\n${RED}Test suite interrupted${NC}"; exit 130' INT TERM

# Run main function
main "$@"