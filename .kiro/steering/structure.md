# Project Structure

## Root Level Files
- `provider.tf` - AWS provider configuration with default tags
- `versions.tf` - Terraform and provider version constraints
- `variables.tf` - Input variables with validation rules
- `terraform.tfvars` - Variable values (exclude sensitive data)
- `outputs.tf` - Output values for infrastructure resources

## Infrastructure Components
- `vpc.tf` - VPC module configuration with public/private subnets
- `security_groups.tf` - Security group definitions for each tier
- `ec2.tf` - EC2 instance configurations and AMI data sources
- `launch_template.tf` - Launch template for Auto Scaling Group
- `autoscaling.tf` - Auto Scaling Group and scaling policies
- `load_balancer.tf` - Application Load Balancer and target groups
- `rds.tf` - RDS MySQL database configuration

## Supporting Files
- `scripts/user-data.sh` - EC2 instance initialization script
- `.terraform.lock.hcl` - Provider version lock file (committed)

## Testing Structure
```
tests/
├── integration/
│   ├── README.md
│   ├── run_all_tests.sh
│   ├── config/test_config.sh
│   ├── utils/test_helpers.sh
│   ├── test_alb_health_checks.sh
│   ├── test_asg_instance_replacement.sh
│   ├── test_scaling_policies.sh
│   └── test_cross_az_failover.sh
```

## Naming Conventions
- **Resources**: Use descriptive names with project prefix (e.g., `devops-mysql-db`)
- **Variables**: Use snake_case (e.g., `db_username`, `instance_type`)
- **Tags**: Consistent tagging with Environment, Terraform, Project keys
- **Database**: Names must start with 'devopsdb' (enforced by validation)

## Architecture Patterns
- **Three-tier separation**: Clear boundaries between presentation, application, and data layers
- **Multi-AZ deployment**: Resources distributed across us-west-1a and us-west-1b
- **Security groups**: Principle of least privilege with tier-specific access rules
- **No NAT Gateway**: Cost optimization for development environment
- **Health checks**: Integrated between ALB and Auto Scaling Group