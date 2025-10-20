# Technology Stack

## Infrastructure as Code
- **Terraform**: Version 1.13.4 (exact version required)
- **AWS Provider**: >= 5.0
- **Terraform Modules**: terraform-aws-modules/vpc/aws v6.4.0

## AWS Services
- **Compute**: EC2 Auto Scaling Groups, Application Load Balancer
- **Database**: RDS MySQL 8.0
- **Networking**: VPC, Subnets, Security Groups
- **Monitoring**: CloudWatch (metrics and logs)
- **Storage**: EBS volumes

## Application Stack
- **OS**: Ubuntu 22.04 LTS
- **Web Server**: Nginx
- **Runtime**: Node.js with npm
- **Monitoring Agent**: AWS CloudWatch Agent

## Common Commands

### Terraform Operations
```bash
# Initialize and validate
terraform init
terraform validate
terraform plan

# Apply infrastructure
terraform apply

# Destroy infrastructure
terraform destroy

# Format code
terraform fmt -recursive

# Show current state
terraform show
terraform output
```

### Testing
```bash
# Run all integration tests
./tests/integration/run_all_tests.sh

# Run specific test categories
./tests/integration/test_alb_health_checks.sh
./tests/integration/test_asg_instance_replacement.sh
./tests/integration/test_scaling_policies.sh
./tests/integration/test_cross_az_failover.sh
```

## Configuration Management
- **Variables**: Defined in `variables.tf` with validation rules
- **Sensitive Data**: Use environment variables for `db_password`
- **Tagging**: Consistent tagging strategy with Environment, Terraform, and Project tags