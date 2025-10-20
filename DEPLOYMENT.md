# Deployment Guide

This guide provides step-by-step instructions for deploying the high availability web frontend infrastructure.

## Prerequisites

### Required Tools
- **Terraform**: Version 1.13.4 or later
- **AWS CLI**: Version 2.x recommended
- **Git**: For repository management

### AWS Account Setup
1. **AWS Account**: Active AWS account with billing enabled
2. **IAM User/Role**: With appropriate permissions (see [IAM Permissions](#iam-permissions))
3. **AWS CLI Configuration**: Configured with credentials and region

### System Requirements
- **Operating System**: Linux, macOS, or Windows with WSL
- **Memory**: Minimum 2GB RAM for Terraform operations
- **Storage**: At least 1GB free space for Terraform state and modules

## IAM Permissions

Create an IAM policy with the following permissions for Terraform deployment:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ec2:*",
        "elasticloadbalancing:*",
        "autoscaling:*",
        "rds:*",
        "cloudwatch:*",
        "sns:*",
        "iam:ListInstanceProfiles",
        "iam:PassRole"
      ],
      "Resource": "*"
    }
  ]
}
```

## Quick Start Deployment

### 1. Repository Setup
```bash
# Clone the repository
git clone <repository-url>
cd <project-directory>

# Initialize Terraform
terraform init
```

### 2. Configure Variables
```bash
# Set required database credentials
export TF_VAR_db_username="admin"
export TF_VAR_db_password="YourSecurePassword123!"

# Optional: Set AWS region if different from default
export AWS_DEFAULT_REGION="us-west-1"
```

### 3. Deploy Infrastructure
```bash
# Review the deployment plan
terraform plan

# Apply the configuration
terraform apply
```

### 4. Verify Deployment
```bash
# Get the application URL
terraform output alb_dns_name

# Test the application
curl http://$(terraform output -raw alb_dns_name)
```

## Detailed Configuration

### Environment Variables

#### Required Variables
```bash
# Database credentials (required)
export TF_VAR_db_username="admin"
export TF_VAR_db_password="YourSecurePassword123!"
```

#### Optional Variables
```bash
# Infrastructure customization
export TF_VAR_instance_type="t3.micro"
export TF_VAR_environment="production"
export TF_VAR_project="my-web-app"
export TF_VAR_ec2_root_volume_size="10"

# Security configuration
export TF_VAR_ssh_allowed_cidr="10.0.0.0/8"  # Restrict SSH access
```

### Terraform Variables File

Create a `terraform.tfvars` file for persistent configuration:

```hcl
# terraform.tfvars
db_username = "admin"
# Note: db_password should be set via environment variable for security

# Infrastructure configuration
instance_type = "t3.micro"
environment   = "production"
project       = "my-web-app"

# Storage configuration
ec2_root_volume_size = 10

# Security configuration
ssh_allowed_cidr = "203.0.113.0/24"  # Replace with your IP range
```

### Variable Validation

The configuration includes built-in validation:

- **Database Name**: Must start with 'devopsdb'
- **Instance Type**: Must be valid EC2 instance type
- **Volume Size**: Must be positive integer
- **CIDR Blocks**: Must be valid CIDR notation

## Deployment Scenarios

### Development Environment
```bash
# Minimal cost configuration
export TF_VAR_instance_type="t2.micro"
export TF_VAR_environment="development"
export TF_VAR_ec2_root_volume_size="8"

terraform apply
```

### Production Environment
```bash
# Enhanced performance and security
export TF_VAR_instance_type="t3.small"
export TF_VAR_environment="production"
export TF_VAR_ec2_root_volume_size="20"
export TF_VAR_ssh_allowed_cidr="10.0.0.0/8"

terraform apply
```

### High Performance Environment
```bash
# Optimized for higher loads
export TF_VAR_instance_type="t3.medium"
export TF_VAR_environment="production"
export TF_VAR_ec2_root_volume_size="30"

# Modify autoscaling.tf to increase max_size if needed
terraform apply
```

## Step-by-Step Deployment

### Phase 1: Infrastructure Preparation

1. **Initialize Terraform**
   ```bash
   terraform init
   ```

2. **Validate Configuration**
   ```bash
   terraform validate
   terraform fmt -recursive
   ```

3. **Plan Deployment**
   ```bash
   terraform plan -out=tfplan
   ```

### Phase 2: Core Infrastructure

1. **Deploy VPC and Networking**
   ```bash
   # Deploy with target to create networking first
   terraform apply -target=module.vpc
   ```

2. **Deploy Security Groups**
   ```bash
   terraform apply -target=aws_security_group.alb -target=aws_security_group.web -target=aws_security_group.db
   ```

### Phase 3: Application Infrastructure

1. **Deploy Database**
   ```bash
   terraform apply -target=aws_db_instance.mysql
   ```

2. **Deploy Launch Template and ALB**
   ```bash
   terraform apply -target=aws_launch_template.web_server -target=aws_lb.web
   ```

3. **Deploy Auto Scaling Group**
   ```bash
   terraform apply -target=aws_autoscaling_group.web_servers
   ```

### Phase 4: Monitoring and Scaling

1. **Deploy CloudWatch Resources**
   ```bash
   terraform apply -target=aws_cloudwatch_metric_alarm.cpu_high -target=aws_cloudwatch_metric_alarm.cpu_low
   ```

2. **Complete Deployment**
   ```bash
   terraform apply
   ```

## Post-Deployment Verification

### 1. Infrastructure Health Check
```bash
# Verify all resources are created
terraform show | grep -E "resource|id"

# Check Auto Scaling Group status
aws autoscaling describe-auto-scaling-groups \
  --auto-scaling-group-names $(terraform output -raw autoscaling_group_name)

# Verify target group health
aws elbv2 describe-target-health \
  --target-group-arn $(terraform output -raw target_group_arn)
```

### 2. Application Testing
```bash
# Test application accessibility
ALB_DNS=$(terraform output -raw alb_dns_name)
curl -I http://$ALB_DNS

# Test health endpoint
curl http://$ALB_DNS/health

# Load test (optional)
for i in {1..10}; do
  curl -s http://$ALB_DNS > /dev/null && echo "Request $i: OK" || echo "Request $i: FAILED"
done
```

### 3. Monitoring Validation
```bash
# Check CloudWatch alarms
aws cloudwatch describe-alarms --alarm-names "*$(terraform output -raw project)*"

# Verify SNS topics
aws sns list-topics --query 'Topics[?contains(TopicArn, `$(terraform output -raw project)`)]'
```

### 4. Security Validation
```bash
# Verify security group rules
aws ec2 describe-security-groups \
  --group-ids $(terraform output -raw web_security_group_id)

# Check EBS encryption
aws ec2 describe-volumes \
  --filters "Name=tag:Project,Values=$(terraform output -raw project)" \
  --query 'Volumes[*].Encrypted'
```

## Integration Testing

Run the comprehensive test suite to validate the deployment:

```bash
# Run all integration tests
./tests/integration/run_all_tests.sh

# Run specific test categories
./tests/integration/test_alb_health_checks.sh
./tests/integration/test_asg_instance_replacement.sh
./tests/integration/test_scaling_policies.sh
./tests/integration/test_cross_az_failover.sh
```

## Troubleshooting

### Common Deployment Issues

#### 1. Terraform Initialization Errors
```bash
# Clear Terraform cache and reinitialize
rm -rf .terraform .terraform.lock.hcl
terraform init
```

#### 2. AWS Credential Issues
```bash
# Verify AWS configuration
aws sts get-caller-identity
aws configure list

# Test AWS permissions
aws ec2 describe-regions
```

#### 3. Resource Limit Errors
```bash
# Check service quotas
aws service-quotas get-service-quota \
  --service-code ec2 \
  --quota-code L-1216C47A  # Running On-Demand instances

# Request quota increase if needed
aws service-quotas request-service-quota-increase \
  --service-code ec2 \
  --quota-code L-1216C47A \
  --desired-value 20
```

#### 4. Database Connection Issues
```bash
# Verify RDS instance status
aws rds describe-db-instances \
  --db-instance-identifier $(terraform output -raw db_instance_id)

# Check security group rules
aws ec2 describe-security-groups \
  --group-ids $(terraform output -raw db_security_group_id)
```

### Deployment Rollback

If deployment fails or needs to be rolled back:

```bash
# Destroy specific resources
terraform destroy -target=aws_autoscaling_group.web_servers

# Complete rollback
terraform destroy

# Restore from backup (if available)
terraform import aws_instance.example i-1234567890abcdef0
```

## Maintenance and Updates

### Infrastructure Updates
```bash
# Update Terraform configuration
git pull origin main

# Plan and apply updates
terraform plan
terraform apply
```

### Application Updates
```bash
# Update launch template
terraform apply -target=aws_launch_template.web_server

# Trigger instance refresh
aws autoscaling start-instance-refresh \
  --auto-scaling-group-name $(terraform output -raw autoscaling_group_name)
```

### Security Updates
```bash
# Update AMI in launch template
# Modify launch_template.tf with new AMI ID
terraform apply -target=aws_launch_template.web_server

# Rolling update instances
aws autoscaling start-instance-refresh \
  --auto-scaling-group-name $(terraform output -raw autoscaling_group_name) \
  --preferences MinHealthyPercentage=50,InstanceWarmup=300
```

## Cost Optimization

### Development Environment
- Use t2.micro instances (free tier eligible)
- Single AZ deployment for non-critical workloads
- Scheduled scaling to turn off instances during off-hours

### Production Environment
- Reserved Instances for predictable workloads
- Spot Instances for fault-tolerant applications
- CloudWatch cost monitoring and alerts

### Monitoring Costs
```bash
# Enable cost allocation tags
aws ce put-dimension-key --key Project --cost-category-name Environment

# Set up billing alerts
aws budgets create-budget --account-id $(aws sts get-caller-identity --query Account --output text) \
  --budget file://budget.json
```

## Security Best Practices

### Network Security
- Restrict SSH access to known IP ranges
- Use private subnets for database
- Enable VPC Flow Logs for monitoring

### Data Protection
- Enable EBS encryption for all volumes
- Use RDS encryption at rest
- Implement backup retention policies

### Access Control
- Use IAM roles instead of access keys
- Implement least privilege access
- Enable CloudTrail for audit logging

## Next Steps

After successful deployment:

1. **Set up monitoring dashboards** in CloudWatch
2. **Configure alerting** via SNS topics
3. **Implement CI/CD pipeline** for automated deployments
4. **Set up backup strategies** for data protection
5. **Plan disaster recovery procedures**
6. **Implement SSL/TLS certificates** for HTTPS
7. **Configure CDN** (CloudFront) for performance
8. **Set up log aggregation** (CloudWatch Logs)

## Support and Documentation

- **Architecture Documentation**: See `ARCHITECTURE.md`
- **Integration Tests**: See `tests/integration/README.md`
- **Terraform Documentation**: [terraform.io](https://terraform.io)
- **AWS Documentation**: [docs.aws.amazon.com](https://docs.aws.amazon.com)