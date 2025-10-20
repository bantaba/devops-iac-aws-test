# High Availability Web Frontend Infrastructure

A three-tier web application infrastructure on AWS demonstrating high availability, auto-scaling, and load balancing capabilities using Terraform.

## Architecture Overview

This project implements a highly available web frontend using:

- **Presentation Tier**: Application Load Balancer (ALB) distributing traffic across multiple Availability Zones
- **Application Tier**: Auto Scaling Group of EC2 instances running Nginx web servers
- **Data Tier**: RDS MySQL database in private subnets

### Key Features

- ✅ High availability across multiple AZs (us-west-1a, us-west-1b)
- ✅ Auto scaling based on CPU utilization (2-6 instances)
- ✅ Application Load Balancer with health checks
- ✅ Comprehensive CloudWatch monitoring and alerting
- ✅ Secure network architecture with public/private subnet separation
- ✅ EBS encryption and IMDSv2 enforcement
- ✅ Integration test suite for validation

## Infrastructure Components

### Compute Resources
- **Auto Scaling Group**: 2-6 EC2 instances (t2.micro by default)
- **Launch Template**: Standardized instance configuration with Ubuntu 22.04 LTS
- **Application Load Balancer**: Internet-facing ALB for traffic distribution
- **Target Group**: Health check integration with 30-second intervals

### Networking
- **VPC**: Multi-AZ deployment across us-west-1a and us-west-1b
- **Public Subnets**: ALB and EC2 instances (cost-optimized for development)
- **Private Subnets**: RDS MySQL database
- **Security Groups**: Tier-specific access controls

### Monitoring & Scaling
- **CloudWatch Alarms**: CPU-based scaling triggers (70% up, 25% down)
- **SNS Topics**: Scaling and critical alert notifications
- **CloudWatch Dashboard**: Real-time metrics visualization
- **Auto Scaling Policies**: Simple scaling with 300-second cooldown

## Prerequisites

- AWS CLI configured with appropriate permissions
- Terraform >= 1.13.4
- Environment variables for sensitive data

## Configuration Variables

| Variable | Description | Default | Required |
|----------|-------------|---------|----------|
| `db_name` | Database name (must start with 'devopsdb') | `devopsdb` | No |
| `db_username` | Database username | - | Yes |
| `db_password` | Database password (sensitive) | - | Yes |
| `instance_type` | EC2 instance type | `t2.micro` | No |
| `ssh_allowed_cidr` | CIDR for SSH access | `0.0.0.0/0` | No |
| `environment` | Environment name | `development` | No |
| `project` | Project name | `devops-web` | No |
| `ec2_root_volume_size` | Root volume size in GB | `8` | No |

## Quick Start

1. **Clone and Initialize**
   ```bash
   git clone <repository-url>
   cd <project-directory>
   terraform init
   ```

2. **Configure Variables**
   ```bash
   # Set required database credentials
   export TF_VAR_db_username="admin"
   export TF_VAR_db_password="your-secure-password"
   
   # Optional: Customize other variables in terraform.tfvars
   echo 'instance_type = "t3.micro"' >> terraform.tfvars
   ```

3. **Deploy Infrastructure**
   ```bash
   terraform plan
   terraform apply
   ```

4. **Access Application**
   ```bash
   # Get ALB DNS name
   terraform output alb_dns_name
   
   # Access application
   curl http://$(terraform output -raw alb_dns_name)
   ```

## Testing

The project includes comprehensive integration tests to validate the high availability setup:

```bash
# Run all integration tests
./tests/integration/run_all_tests.sh

# Run specific test categories
./tests/integration/test_alb_health_checks.sh
./tests/integration/test_asg_instance_replacement.sh
./tests/integration/test_scaling_policies.sh
./tests/integration/test_cross_az_failover.sh
```

### Test Categories

- **ALB Health Checks**: Validates load balancer health check functionality
- **ASG Instance Replacement**: Tests automatic instance replacement scenarios
- **Scaling Policies**: Load testing to trigger CPU-based scaling
- **Cross-AZ Failover**: Simulates AZ failures and traffic redistribution

## Monitoring

### CloudWatch Dashboard
Access the auto-generated dashboard for real-time metrics:
- Auto Scaling Group instance counts
- CPU utilization trends
- Load balancer request metrics
- Target health and response times

### Key Metrics Monitored
- CPU Utilization (scaling triggers)
- Request Count and Response Time
- Healthy/Unhealthy Host Count
- HTTP Error Rates (4xx/5xx)
- Network Traffic Patterns

### Alerting
- **Scaling Notifications**: CPU threshold breaches, capacity changes
- **Critical Alerts**: High error rates, unhealthy targets, response time issues

## Security Features

- **EBS Encryption**: All volumes encrypted at rest
- **IMDSv2 Enforcement**: Instance metadata security
- **Security Groups**: Principle of least privilege
- **Private Database**: RDS in private subnets only
- **ALB-Only Access**: Web servers only accessible via load balancer

## Cost Optimization

- **Development Environment**: Uses t2.micro instances (free tier eligible)
- **No NAT Gateway**: Public subnets for cost savings
- **Auto Scaling**: Scales down during low usage
- **GP3 Storage**: Cost-effective EBS volume type

## Outputs

After deployment, the following outputs are available:

```bash
terraform output alb_dns_name           # Application URL
terraform output autoscaling_group_name # ASG name for monitoring
terraform output target_group_arn       # Target group ARN
terraform output launch_template_id     # Launch template ID
terraform output vpc_id                 # VPC ID
```

## Cleanup

To destroy the infrastructure:

```bash
terraform destroy
```

## Architecture Decisions

### High Availability Design
- **Multi-AZ Deployment**: Instances distributed across us-west-1a and us-west-1b
- **Minimum 2 Instances**: Ensures availability during single instance failure
- **ELB Health Checks**: Automatic unhealthy instance replacement
- **Rolling Updates**: Zero-downtime deployments with instance refresh

### Scaling Strategy
- **CPU-Based Scaling**: 70% threshold for scale-up, 25% for scale-down
- **Conservative Scaling**: Add/remove 1 instance at a time
- **Cooldown Periods**: 300 seconds to prevent thrashing
- **Capacity Limits**: 2-6 instances for cost control

### Security Approach
- **Defense in Depth**: Multiple security layers
- **Encrypted Storage**: All EBS volumes encrypted
- **Network Isolation**: Database in private subnets
- **Access Control**: Security groups with minimal required access

## Troubleshooting

### Common Issues

1. **Instances Not Healthy**
   - Check security group rules
   - Verify user-data script execution
   - Review CloudWatch logs

2. **Scaling Not Working**
   - Verify CloudWatch alarms are configured
   - Check IAM permissions for Auto Scaling
   - Review scaling policy configuration

3. **Application Not Accessible**
   - Confirm ALB security group allows HTTP traffic
   - Verify target group health checks
   - Check DNS resolution

### Useful Commands

```bash
# Check infrastructure status
terraform show
terraform output

# View Auto Scaling Group status
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names $(terraform output -raw autoscaling_group_name)

# Check target health
aws elbv2 describe-target-health --target-group-arn $(terraform output -raw target_group_arn)

# View CloudWatch alarms
aws cloudwatch describe-alarms --alarm-names "*devops-web*"
```

## Contributing

1. Follow the established Terraform formatting: `terraform fmt -recursive`
2. Validate configurations: `terraform validate`
3. Run integration tests before submitting changes
4. Update documentation for any architectural changes

## License

This project is for educational and demonstration purposes.