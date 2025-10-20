# High Availability Integration Tests

This directory contains comprehensive integration tests for the web frontend high availability infrastructure using AWS Auto Scaling Groups and Application Load Balancer.

## Test Categories

### 1. ALB Health Check Tests (`test_alb_health_checks.sh`)
**Purpose:** Validates Application Load Balancer health check functionality and configuration compliance

**Test Coverage:**
- ALB accessibility and HTTP response validation
- Health check endpoint functionality (`/health` and `/`)
- Target group health status monitoring
- Health check configuration validation (30s interval, 5s timeout, 2 thresholds)
- Response time performance testing
- Load distribution across multiple instances

**Requirements Validated:**
- Requirement 2.4: Health checks every 30 seconds with 5-second timeout
- Requirement 4.2: HTTP health checks on root path with HTTP 200 response

### 2. Auto Scaling Group Tests (`test_asg_instance_replacement.sh`)
**Purpose:** Tests Auto Scaling Group instance lifecycle management and health integration

**Test Coverage:**
- Initial ASG state verification (2-6 instance capacity)
- Instance termination and automatic replacement
- Health check integration between ELB and EC2
- Application availability during instance replacement
- ASG configuration compliance validation
- Launch template integration verification
- Multi-AZ instance distribution validation

**Requirements Validated:**
- Requirement 1.2: ASG with 2 min, 6 max, 2 desired capacity
- Requirement 1.3: Multi-AZ distribution
- Requirement 4.3: Automatic unhealthy instance replacement

### 3. Load Testing and Scaling (`test_scaling_policies.sh`)
**Purpose:** Validates CPU-based auto scaling policies and CloudWatch integration

**Test Coverage:**
- Scaling policy configuration validation
- CloudWatch alarm configuration verification
- CPU load generation for scale-up testing (>70% threshold)
- Scale-up policy execution and timing
- Application availability during scaling operations
- CPU load reduction for scale-down testing (<25% threshold)
- Scale-down policy execution validation
- Scaling policy parameter validation (1 instance adjustment, 300s cooldown)

**Requirements Validated:**
- Requirement 3.1: Scale-up when CPU > 70% for 2 periods
- Requirement 3.2: Scale-down when CPU < 25% for 2 periods
- Requirement 3.4: Scale up by 1 instance
- Requirement 3.5: Scale down by 1 instance

### 4. Cross-AZ Failover Tests (`test_cross_az_failover.sh`)
**Purpose:** Validates high availability during Availability Zone failure scenarios

**Test Coverage:**
- Initial multi-AZ distribution verification
- Healthy target distribution across AZs
- AZ failure simulation (instance termination)
- Application availability during AZ failure
- ASG response to AZ failure (instance replacement)
- Traffic redistribution validation
- Recovery after AZ restoration
- Final multi-AZ distribution verification

**Requirements Validated:**
- Requirement 1.3: Multi-AZ distribution for high availability
- Requirement 4.3: Automatic instance replacement
- High availability during infrastructure failures

## Prerequisites

### Required Tools
- **AWS CLI**: Configured with appropriate IAM permissions
- **jq**: JSON parsing and manipulation
- **curl**: HTTP testing and response validation
- **bc**: Floating-point calculations for thresholds
- **stress-ng**: CPU load generation (auto-installed by test scripts)

### AWS Permissions Required
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "autoscaling:Describe*",
        "ec2:Describe*",
        "ec2:StopInstances",
        "ec2:StartInstances",
        "ec2:TerminateInstances",
        "elbv2:Describe*",
        "cloudwatch:Describe*",
        "cloudwatch:GetMetricStatistics",
        "ssm:SendCommand",
        "ssm:GetCommandInvocation"
      ],
      "Resource": "*"
    }
  ]
}
```

### Infrastructure Requirements
- Terraform infrastructure deployed and outputs available
- Database credentials configured (TF_VAR_db_username, TF_VAR_db_password)
- At least 2 healthy instances in the Auto Scaling Group
- Application Load Balancer accessible and responding

## Usage

### Run All Tests
```bash
# Execute complete test suite with logging and reporting
./tests/integration/run_all_tests.sh
```

### Run Individual Test Categories
```bash
# ALB health check validation
./tests/integration/test_alb_health_checks.sh

# ASG instance replacement testing
./tests/integration/test_asg_instance_replacement.sh

# Auto scaling policy validation
./tests/integration/test_scaling_policies.sh

# Cross-AZ failover testing
./tests/integration/test_cross_az_failover.sh
```

### Test Configuration
Tests automatically discover infrastructure resources using Terraform outputs:
```bash
# Required Terraform outputs
terraform output alb_dns_name           # ALB endpoint for testing
terraform output target_group_arn       # Target group for health checks
terraform output autoscaling_group_name # ASG for scaling tests
terraform output launch_template_id     # Launch template validation
terraform output vpc_id                 # Network configuration
```

## Test Configuration

### Environment Variables
Tests use the following configuration (defined in `config/test_config.sh`):

```bash
# Test execution settings
TEST_TIMEOUT=600              # 10 minutes for operations
POLL_INTERVAL=30              # 30 seconds between checks
MAX_RETRIES=3                 # Maximum retry attempts

# Scaling thresholds (matching requirements)
CPU_SCALE_UP_THRESHOLD=70     # Scale up at 70% CPU
CPU_SCALE_DOWN_THRESHOLD=25   # Scale down at 25% CPU
SCALING_EVALUATION_PERIODS=2  # 2 consecutive periods
SCALING_COOLDOWN=300          # 5 minutes cooldown

# Health check settings (matching requirements)
ALB_HEALTH_CHECK_INTERVAL=30  # 30 seconds
ALB_HEALTH_CHECK_TIMEOUT=5    # 5 seconds
ALB_HEALTHY_THRESHOLD=2       # 2 consecutive successes
ALB_UNHEALTHY_THRESHOLD=2     # 2 consecutive failures

# ASG configuration (matching requirements)
ASG_MIN_SIZE=2                # Minimum 2 instances
ASG_MAX_SIZE=6                # Maximum 6 instances
ASG_DESIRED_CAPACITY=2        # Desired 2 instances
```

### Test Data and Logging
- **Log Directory**: `tests/integration/logs/`
- **Test Reports**: HTML reports generated for each test run
- **Log Retention**: Timestamped logs for troubleshooting
- **Success Threshold**: 80% success rate for load testing

## Test Execution Flow

### 1. Prerequisites Validation
- AWS CLI configuration and credentials
- Required tools installation verification
- Terraform infrastructure deployment validation
- Infrastructure resource accessibility

### 2. Test Execution
- Individual test script execution with error handling
- Real-time logging and progress reporting
- Automatic cleanup of temporary resources
- Comprehensive result validation

### 3. Reporting
- Test summary with pass/fail status
- Detailed logs for each test category
- HTML report generation with metrics
- Performance and timing measurements

## Troubleshooting

### Common Issues

**Test Failures:**
```bash
# Check AWS credentials
aws sts get-caller-identity

# Verify Terraform outputs
terraform output

# Check infrastructure status
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $(terraform output -raw autoscaling_group_name)
```

**Permission Issues:**
- Ensure IAM user/role has required permissions
- Verify AWS CLI configuration: `aws configure list`
- Check region configuration matches Terraform deployment

**Infrastructure Issues:**
- Confirm all Terraform resources are deployed successfully
- Verify security group rules allow required traffic
- Check CloudWatch alarms are configured and active

### Debug Mode
Enable verbose logging for troubleshooting:
```bash
export TEST_LOG_LEVEL=DEBUG
./tests/integration/run_all_tests.sh
```

### Manual Validation
Verify infrastructure manually if tests fail:
```bash
# Check ALB status
aws elbv2 describe-load-balancers --names $(terraform output -raw alb_dns_name | cut -d'-' -f1-2)

# Verify target health
aws elbv2 describe-target-health --target-group-arn $(terraform output -raw target_group_arn)

# Check scaling policies
aws autoscaling describe-policies --auto-scaling-group-name $(terraform output -raw autoscaling_group_name)
```

## Integration with CI/CD

### GitHub Actions Example
```yaml
name: Infrastructure Tests
on: [push, pull_request]
jobs:
  integration-tests:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v2
      - name: Configure AWS credentials
        uses: aws-actions/configure-aws-credentials@v1
        with:
          aws-access-key-id: ${{ secrets.AWS_ACCESS_KEY_ID }}
          aws-secret-access-key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          aws-region: us-west-1
      - name: Run Integration Tests
        run: ./tests/integration/run_all_tests.sh
```

### Test Metrics
- **Execution Time**: Typically 15-25 minutes for full suite
- **Success Rate**: Target >95% pass rate
- **Coverage**: All requirements from specifications validated
- **Reliability**: Automated retry logic for transient failures