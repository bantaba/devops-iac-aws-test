# Infrastructure Variables Documentation

This document provides comprehensive information about all configurable variables in the high availability web frontend infrastructure.

## Variable Categories

### Database Configuration
### EC2 and Compute Configuration  
### Environment and Project Settings
### Security Configuration

---

## Database Variables

### `db_name`
**Description:** Name of the RDS MySQL database

**Type:** `string`  
**Default:** `"devopsdb"`  
**Required:** No  

**Validation:** Must start with 'devopsdb' (enforced by validation rule)

**Usage:**
```hcl
db_name = "devopsdb_production"
```

**Notes:**
- Used for RDS instance identifier and database name
- Validation ensures compliance with naming convention
- Affects database connection strings in application configuration

---

### `db_username`
**Description:** Master username for the RDS MySQL database

**Type:** `string`  
**Default:** None  
**Required:** Yes  

**Usage:**
```bash
# Environment variable (recommended)
export TF_VAR_db_username="admin"

# Or in terraform.tfvars
db_username = "admin"
```

**Security Notes:**
- Should follow AWS RDS username requirements
- Avoid using 'root', 'admin', or other common usernames in production
- Consider using AWS Secrets Manager for enhanced security

**Constraints:**
- 1-16 characters
- First character must be a letter
- Cannot be a reserved word

---

### `db_password`
**Description:** Master password for the RDS MySQL database

**Type:** `string`  
**Default:** None  
**Required:** Yes  
**Sensitive:** Yes (marked as sensitive in Terraform)

**Usage:**
```bash
# Environment variable (recommended for security)
export TF_VAR_db_password="YourSecurePassword123!"
```

**Security Requirements:**
- Minimum 8 characters
- Must contain uppercase, lowercase, numbers, and special characters
- Cannot contain username, 'admin', or 'password'
- Should be stored securely (environment variables, not in code)

**Best Practices:**
- Use a password manager to generate secure passwords
- Rotate passwords regularly
- Consider AWS Secrets Manager for automatic rotation

---

## EC2 and Compute Variables

### `instance_type`
**Description:** EC2 instance type for web servers in the Auto Scaling Group

**Type:** `string`  
**Default:** `"t2.micro"`  
**Required:** No  

**Usage:**
```hcl
instance_type = "t3.small"
```

**Common Options:**
- **t2.micro**: 1 vCPU, 1 GB RAM (free tier eligible)
- **t2.small**: 1 vCPU, 2 GB RAM
- **t3.micro**: 2 vCPU, 1 GB RAM (burstable performance)
- **t3.small**: 2 vCPU, 2 GB RAM (burstable performance)
- **t3.medium**: 2 vCPU, 4 GB RAM (burstable performance)

**Performance Considerations:**
- t2.micro suitable for development and light workloads
- t3.small recommended for production with moderate traffic
- t3.medium for higher traffic or CPU-intensive applications

**Cost Impact:**
- t2.micro: ~$8.50/month (free tier: 750 hours/month)
- t3.small: ~$15.12/month
- t3.medium: ~$30.24/month

---

### `ec2_root_volume_size`
**Description:** Size of the root EBS volume for EC2 instances in GB

**Type:** `number`  
**Default:** `8`  
**Required:** No  

**Usage:**
```hcl
ec2_root_volume_size = 20
```

**Sizing Guidelines:**
- **8 GB**: Minimum for basic web application (default)
- **10-20 GB**: Recommended for production with logging
- **30+ GB**: For applications with large dependencies or data

**Cost Considerations:**
- GP3 storage: $0.08/GB/month
- 8 GB = ~$0.64/month
- 20 GB = ~$1.60/month

**Technical Notes:**
- All volumes are encrypted by default
- Uses GP3 SSD for cost-effectiveness and performance
- Delete on termination enabled for Auto Scaling Group instances

---

## Environment and Project Settings

### `environment`
**Description:** Environment name for resource tagging and identification

**Type:** `string`  
**Default:** `"development"`  
**Required:** No  

**Usage:**
```hcl
environment = "production"
```

**Common Values:**
- `"development"` - Development environment
- `"staging"` - Staging/testing environment  
- `"production"` - Production environment
- `"testing"` - Automated testing environment

**Impact:**
- Used in resource naming and tagging
- Affects monitoring and alerting configurations
- Helps with cost allocation and resource management

---

### `project`
**Description:** Project name used for resource naming and tagging

**Type:** `string`  
**Default:** `"devops-web"`  
**Required:** No  

**Usage:**
```hcl
project = "my-web-application"
```

**Naming Guidelines:**
- Use lowercase letters, numbers, and hyphens
- Keep under 20 characters for AWS resource name limits
- Should be descriptive and unique within your organization

**Resource Naming Impact:**
- ALB: `{project}-alb`
- ASG: `{project}-asg`
- Launch Template: `{project}-web-{random}`
- Target Group: `{project}-tg`

---

## Security Configuration

### `ssh_allowed_cidr`
**Description:** CIDR block allowed for SSH access to EC2 instances

**Type:** `string`  
**Default:** `"0.0.0.0/0"`  
**Required:** No  

**Usage:**
```hcl
# Restrict to specific network
ssh_allowed_cidr = "203.0.113.0/24"

# Restrict to single IP
ssh_allowed_cidr = "203.0.113.12/32"

# Corporate network access
ssh_allowed_cidr = "10.0.0.0/8"
```

**Security Levels:**
- `"0.0.0.0/0"`: Open to internet (development only)
- `"10.0.0.0/8"`: Private networks (RFC 1918)
- `"203.0.113.0/24"`: Specific network range
- `"203.0.113.12/32"`: Single IP address

**Production Recommendations:**
- Never use `0.0.0.0/0` in production
- Use VPN or bastion host for secure access
- Consider AWS Systems Manager Session Manager as SSH alternative

---

## Variable Configuration Methods

### 1. Environment Variables (Recommended for Sensitive Data)
```bash
export TF_VAR_db_username="admin"
export TF_VAR_db_password="SecurePassword123!"
export TF_VAR_instance_type="t3.small"
export TF_VAR_environment="production"
```

### 2. Terraform Variables File
```hcl
# terraform.tfvars
db_username = "admin"
# db_password set via environment variable

instance_type        = "t3.small"
environment         = "production"
project            = "my-web-app"
ec2_root_volume_size = 20
ssh_allowed_cidr    = "10.0.0.0/8"
```

### 3. Command Line Arguments
```bash
terraform apply \
  -var="instance_type=t3.small" \
  -var="environment=production" \
  -var="ec2_root_volume_size=20"
```

### 4. Variable Files
```bash
# Create production.tfvars
terraform apply -var-file="production.tfvars"
```

## Variable Validation and Constraints

### Built-in Validations

#### Database Name Validation
```hcl
validation {
  condition     = can(regex("^devopsdb", var.db_name))
  error_message = "Database name must start with 'devopsdb'"
}
```

### Recommended Additional Validations

#### Instance Type Validation
```hcl
validation {
  condition = contains([
    "t2.micro", "t2.small", "t2.medium",
    "t3.micro", "t3.small", "t3.medium", "t3.large"
  ], var.instance_type)
  error_message = "Instance type must be a valid t2 or t3 instance type."
}
```

#### CIDR Block Validation
```hcl
validation {
  condition     = can(cidrhost(var.ssh_allowed_cidr, 0))
  error_message = "SSH allowed CIDR must be a valid CIDR block."
}
```

#### Volume Size Validation
```hcl
validation {
  condition     = var.ec2_root_volume_size >= 8 && var.ec2_root_volume_size <= 100
  error_message = "Root volume size must be between 8 and 100 GB."
}
```

## Environment-Specific Configurations

### Development Environment
```hcl
# development.tfvars
environment          = "development"
instance_type        = "t2.micro"
ec2_root_volume_size = 8
ssh_allowed_cidr     = "0.0.0.0/0"  # Acceptable for development
```

### Staging Environment
```hcl
# staging.tfvars
environment          = "staging"
instance_type        = "t3.small"
ec2_root_volume_size = 15
ssh_allowed_cidr     = "10.0.0.0/8"
```

### Production Environment
```hcl
# production.tfvars
environment          = "production"
instance_type        = "t3.medium"
ec2_root_volume_size = 30
ssh_allowed_cidr     = "10.0.0.0/8"
```

## Variable Dependencies and Relationships

### Cost Relationships
- **Instance Type** directly affects compute costs
- **Volume Size** affects storage costs
- **Environment** may affect resource sizing decisions

### Security Relationships
- **SSH CIDR** should align with **Environment** security requirements
- **Database credentials** complexity should match **Environment** policies

### Performance Relationships
- **Instance Type** should match expected **Environment** load
- **Volume Size** should accommodate **Environment** data requirements

## Best Practices

### Security Best Practices
1. **Never commit sensitive variables** to version control
2. **Use environment variables** for passwords and secrets
3. **Restrict SSH access** in production environments
4. **Use strong database passwords** with complexity requirements

### Operational Best Practices
1. **Use consistent naming** across environments
2. **Document variable changes** in commit messages
3. **Validate configurations** before applying
4. **Use variable files** for environment-specific settings

### Cost Optimization
1. **Right-size instances** based on actual usage
2. **Use t2.micro** for development to leverage free tier
3. **Monitor costs** with AWS Cost Explorer
4. **Consider Reserved Instances** for production workloads

## Troubleshooting Variable Issues

### Common Validation Errors
```bash
# Database name validation error
Error: Database name must start with 'devopsdb'
Solution: Ensure db_name starts with 'devopsdb'

# Missing required variable
Error: No value for required variable "db_username"
Solution: Set TF_VAR_db_username environment variable
```

### Variable Precedence (Highest to Lowest)
1. Command line `-var` flags
2. `*.auto.tfvars` files (alphabetical order)
3. `terraform.tfvars` file
4. Environment variables (`TF_VAR_*`)
5. Variable defaults in configuration

### Debugging Variable Values
```bash
# Show all variable values
terraform console
> var.instance_type
> var.environment

# Validate variable configuration
terraform validate

# Plan with variable details
terraform plan -var="instance_type=t3.small"
```

## Migration and Upgrade Considerations

### Changing Instance Types
- **Downtime**: Requires instance replacement
- **Process**: Update variable, apply, trigger instance refresh
- **Validation**: Monitor application performance after change

### Modifying Volume Sizes
- **Limitation**: Can only increase, not decrease
- **Process**: Update variable, apply (triggers instance replacement)
- **Data**: No data loss as volumes are recreated from AMI

### Environment Transitions
- **Naming**: May require resource recreation if names change
- **Planning**: Use `terraform plan` to preview changes
- **Rollback**: Keep previous variable values for quick rollback

## Related Documentation

- **Main README**: `README.md` - Project overview and quick start
- **Architecture**: `ARCHITECTURE.md` - Detailed technical architecture
- **Deployment**: `DEPLOYMENT.md` - Step-by-step deployment guide
- **Testing**: `tests/integration/README.md` - Integration test documentation