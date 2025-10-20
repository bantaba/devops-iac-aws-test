# Design Document

## Overview

This design transforms the existing single EC2 instance web frontend into a highly available and auto-scaling architecture. The solution leverages AWS Auto Scaling Groups and Application Load Balancer to provide fault tolerance, automatic scaling, and improved performance distribution across multiple Availability Zones.

The design maintains the existing three-tier architecture while enhancing the web tier with high availability and scalability features. The database tier (RDS) remains unchanged as it already provides Multi-AZ capabilities when needed.

## Architecture

### High-Level Architecture

```
Internet Gateway
       |
Application Load Balancer (Public Subnets)
       |
Auto Scaling Group (Private/Public Subnets)
   |   |   |
  EC2 EC2 EC2 (2-6 instances)
       |
   RDS MySQL (Private Subnets)
```

### Component Relationships

1. **Application Load Balancer**: Entry point for all web traffic, distributes requests across healthy instances
2. **Auto Scaling Group**: Manages EC2 instance lifecycle, ensures desired capacity and health
3. **Launch Template**: Defines consistent instance configuration for the Auto Scaling Group
4. **Target Group**: Connects the load balancer to Auto Scaling Group instances
5. **CloudWatch**: Monitors metrics and triggers scaling policies

## Components and Interfaces

### 1. Launch Template

**Purpose**: Define standardized EC2 instance configuration for Auto Scaling Group

**Configuration**:
- AMI: Latest Ubuntu 22.04 LTS (same as current setup)
- Instance Type: Configurable via variable (default: t2.micro)
- Security Groups: Web server security group (updated for ALB-only access)
- User Data: Enhanced script with application deployment and health check endpoint
- EBS Configuration: Encrypted GP3 volumes with same size as current setup
- Instance Metadata: IMDSv2 enforced for security

**Key Features**:
- Version management for rolling updates
- Consistent configuration across all instances
- Integration with Auto Scaling Group

### 2. Auto Scaling Group

**Purpose**: Maintain desired number of healthy instances across multiple AZs

**Configuration**:
- Min Size: 2 instances (high availability baseline)
- Max Size: 6 instances (cost-effective scaling limit)
- Desired Capacity: 2 instances (normal operation)
- Availability Zones: us-west-1a, us-west-1b (existing VPC AZs)
- Subnets: Public subnets (maintaining current architecture)
- Health Check Type: ELB + EC2 (comprehensive health monitoring)
- Health Check Grace Period: 300 seconds (allow instance startup time)

**Scaling Behavior**:
- Scale-out: Add 1 instance when triggered
- Scale-in: Remove 1 instance when triggered
- Cooldown periods to prevent thrashing

### 3. Application Load Balancer

**Purpose**: Distribute incoming traffic and perform health checks

**Configuration**:
- Scheme: Internet-facing
- IP Address Type: IPv4
- Subnets: Both public subnets for high availability
- Security Groups: Existing ALB security group
- Listeners: HTTP on port 80 (HTTPS ready for future implementation)

**Target Group Configuration**:
- Protocol: HTTP
- Port: 80
- Health Check Path: /
- Health Check Protocol: HTTP
- Health Check Interval: 30 seconds
- Health Check Timeout: 5 seconds
- Healthy Threshold: 2 consecutive successes
- Unhealthy Threshold: 2 consecutive failures

### 4. Scaling Policies and CloudWatch Alarms

**Scale-Up Policy**:
- Trigger: Average CPU > 70% for 2 consecutive 5-minute periods
- Action: Add 1 instance
- Cooldown: 300 seconds

**Scale-Down Policy**:
- Trigger: Average CPU < 25% for 2 consecutive 5-minute periods  
- Action: Remove 1 instance
- Cooldown: 300 seconds

**CloudWatch Metrics**:
- CPU Utilization (Auto Scaling Group average)
- Request Count per Target
- Target Response Time
- Healthy Host Count

## Data Models

### Launch Template Data Structure
```hcl
resource "aws_launch_template" "web_server" {
  name_prefix   = "${var.project}-web-"
  image_id      = data.aws_ami.ubuntu.id
  instance_type = var.instance_type
  
  vpc_security_group_ids = [aws_security_group.web.id]
  
  user_data = base64encode(templatefile("${path.module}/scripts/user-data.sh", {
    project = var.project
  }))
  
  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = var.ec2_root_volume_size
      volume_type           = "gp3"
      encrypted            = true
      delete_on_termination = true
    }
  }
  
  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }
  
  monitoring {
    enabled = true
  }
  
  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.project}-asg-instance"
      Role = "frontend"
    }
  }
}
```

### Auto Scaling Group Configuration
```hcl
resource "aws_autoscaling_group" "web_servers" {
  name                = "${var.project}-asg"
  vpc_zone_identifier = module.vpc.public_subnets
  target_group_arns   = [aws_lb_target_group.web.arn]
  
  min_size         = 2
  max_size         = 6
  desired_capacity = 2
  
  health_check_type         = "ELB"
  health_check_grace_period = 300
  
  launch_template {
    id      = aws_launch_template.web_server.id
    version = "$Latest"
  }
  
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
    }
  }
}
```

## Error Handling

### Instance Failure Recovery
- **Detection**: ELB health checks identify failed instances within 60 seconds
- **Action**: Auto Scaling Group automatically terminates and replaces unhealthy instances
- **Timeline**: New instance launched within 5 minutes, healthy within 8 minutes total

### Scaling Failures
- **Scale-Up Failure**: CloudWatch alarm retries, manual intervention if capacity limits reached
- **Scale-Down Protection**: Prevent termination of instances during high load periods
- **AZ Failure**: Auto Scaling Group redistributes instances across remaining healthy AZs

### Load Balancer Failures
- **Target Unavailability**: Traffic automatically routed to healthy targets
- **Health Check Failures**: Instances marked unhealthy and replaced
- **Connection Draining**: 300-second deregistration delay for graceful shutdown

### Monitoring and Alerting
- **CloudWatch Dashboards**: Real-time visibility into system health
- **Alarm Notifications**: Integration ready for SNS topics (future enhancement)
- **Logging**: Enhanced application logs for troubleshooting

## Testing Strategy

### Unit Testing
- Terraform configuration validation using `terraform validate`
- Security group rule verification
- Launch template configuration testing

### Integration Testing
- End-to-end deployment in staging environment
- Load balancer health check validation
- Auto scaling policy trigger testing
- Cross-AZ failover testing

### Performance Testing
- Load testing to validate scaling thresholds
- Response time measurement under various loads
- Capacity planning validation (2-6 instance range)

### Disaster Recovery Testing
- Single AZ failure simulation
- Instance termination and replacement testing
- Database connectivity during scaling events
- Rolling deployment testing

### Security Testing
- Security group rule validation
- Instance access verification (no direct internet access)
- EBS encryption verification
- IMDSv2 enforcement testing

## Migration Strategy

### Phase 1: Infrastructure Preparation
1. Create Launch Template with current EC2 configuration
2. Set up Application Load Balancer and Target Group
3. Create Auto Scaling Group with minimum configuration

### Phase 2: Traffic Migration
1. Add current EC2 instance to Target Group for testing
2. Validate load balancer functionality
3. Gradually shift traffic from Elastic IP to Load Balancer

### Phase 3: Auto Scaling Activation
1. Enable Auto Scaling Group with 2 instances
2. Remove original EC2 instance from Target Group
3. Terminate original EC2 instance and release Elastic IP

### Phase 4: Scaling Configuration
1. Implement scaling policies and CloudWatch alarms
2. Test scaling behavior under controlled load
3. Fine-tune thresholds based on application behavior

### Rollback Plan
- Keep original EC2 instance stopped (not terminated) during initial testing
- Maintain Elastic IP allocation for quick rollback
- Document rollback procedures for each migration phase