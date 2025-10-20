# Infrastructure Architecture Documentation

## Overview

This document provides detailed technical information about the high availability web frontend infrastructure, including architectural decisions, component relationships, and operational considerations.

## Architecture Diagram

```
Internet Gateway
       |
   [ALB Security Group]
       |
Application Load Balancer (Multi-AZ)
   |           |
us-west-1a  us-west-1b
   |           |
[Web Security Group]
   |           |
Auto Scaling Group (2-6 instances)
EC2 Instances   EC2 Instances
   |           |
   +-----+-----+
         |
[Database Security Group]
         |
    RDS MySQL (Multi-AZ capable)
```

## Component Details

### 1. Application Load Balancer (ALB)

**Configuration:**
- Type: Application Load Balancer (Layer 7)
- Scheme: Internet-facing
- Subnets: Public subnets in us-west-1a and us-west-1b
- Security Group: Allows HTTP (80) from internet (0.0.0.0/0)

**Health Check Settings:**
- Path: `/`
- Protocol: HTTP
- Port: 80
- Interval: 30 seconds
- Timeout: 5 seconds
- Healthy Threshold: 2 consecutive successes
- Unhealthy Threshold: 2 consecutive failures

**Features:**
- Cross-zone load balancing enabled
- Connection draining: 300 seconds
- Sticky sessions: Disabled (stateless application)

### 2. Auto Scaling Group (ASG)

**Capacity Configuration:**
- Minimum Size: 2 instances
- Maximum Size: 6 instances
- Desired Capacity: 2 instances

**Placement:**
- Availability Zones: us-west-1a, us-west-1b
- Subnets: Public subnets (cost optimization)
- Distribution: Even distribution across AZs

**Health Check Configuration:**
- Health Check Type: ELB (combines EC2 and ELB health checks)
- Health Check Grace Period: 300 seconds
- Termination Policies: OldestInstance

**Instance Refresh:**
- Strategy: Rolling
- Min Healthy Percentage: 50%
- Instance Warmup: 300 seconds

### 3. Launch Template

**Instance Configuration:**
- AMI: Latest Ubuntu 22.04 LTS (dynamic lookup)
- Instance Type: Configurable (default: t2.micro)
- Security Groups: Web server security group
- Public IP: Enabled (for cost optimization)

**Storage Configuration:**
- Root Volume: GP3 SSD
- Size: Configurable (default: 8 GB)
- Encryption: Enabled
- Delete on Termination: True

**Security Features:**
- Instance Metadata Service: IMDSv2 enforced
- HTTP Tokens: Required
- HTTP Put Response Hop Limit: 1
- Instance Metadata Tags: Enabled

**Monitoring:**
- Detailed CloudWatch Monitoring: Enabled
- CloudWatch Agent: Installed via user-data

### 4. Scaling Policies

**Scale-Up Policy:**
- Trigger: Average CPU > 70% for 2 consecutive 5-minute periods
- Action: Add 1 instance
- Cooldown: 300 seconds
- Policy Type: Simple Scaling

**Scale-Down Policy:**
- Trigger: Average CPU < 25% for 2 consecutive 5-minute periods
- Action: Remove 1 instance
- Cooldown: 300 seconds
- Policy Type: Simple Scaling

**CloudWatch Alarms:**
- Namespace: AWS/EC2
- Metric: CPUUtilization
- Statistic: Average
- Period: 300 seconds
- Evaluation Periods: 2

### 5. Security Groups

**ALB Security Group:**
```
Inbound:
- HTTP (80) from 0.0.0.0/0
- HTTPS (443) from 0.0.0.0/0 (future use)

Outbound:
- All traffic to 0.0.0.0/0
```

**Web Server Security Group:**
```
Inbound:
- HTTP (80) from ALB Security Group
- SSH (22) from configurable CIDR (default: 0.0.0.0/0)

Outbound:
- All traffic to 0.0.0.0/0
```

**Database Security Group:**
```
Inbound:
- MySQL (3306) from Web Server Security Group

Outbound:
- All traffic to 0.0.0.0/0
```

### 6. VPC and Networking

**VPC Configuration:**
- CIDR: Managed by VPC module
- DNS Hostnames: Enabled
- DNS Resolution: Enabled

**Subnet Strategy:**
- Public Subnets: ALB and EC2 instances
- Private Subnets: RDS database
- Availability Zones: us-west-1a, us-west-1b

**Route Tables:**
- Public: Routes to Internet Gateway
- Private: No internet access (cost optimization - no NAT Gateway)

### 7. RDS Database

**Configuration:**
- Engine: MySQL 8.0
- Instance Class: db.t3.micro (configurable)
- Storage: GP2 SSD with encryption
- Multi-AZ: Configurable (disabled by default for cost)

**Security:**
- Subnet Group: Private subnets only
- Security Group: Access only from web servers
- Encryption at Rest: Enabled
- Backup Retention: 7 days

## Monitoring and Observability

### CloudWatch Metrics

**Auto Scaling Group Metrics:**
- GroupDesiredCapacity
- GroupInServiceInstances
- GroupTotalInstances

**EC2 Metrics:**
- CPUUtilization
- NetworkPacketsIn/Out
- StatusCheckFailed

**Load Balancer Metrics:**
- RequestCount
- RequestCountPerTarget
- TargetResponseTime
- HealthyHostCount
- UnHealthyHostCount
- HTTPCode_Target_2XX_Count
- HTTPCode_Target_4XX_Count
- HTTPCode_Target_5XX_Count

### CloudWatch Alarms

**Scaling Alarms:**
- CPU High (>70%): Triggers scale-up
- CPU Low (<25%): Triggers scale-down

**Health Monitoring:**
- Unhealthy Host Count: Critical alert
- High Response Time: Performance alert
- HTTP 5XX Errors: Application error alert

**Capacity Monitoring:**
- ASG Capacity Utilization: Approaching maximum
- Request Count: Traffic spike detection

### SNS Topics

**Scaling Notifications:**
- CPU threshold breaches
- Scaling actions
- Capacity warnings

**Critical Alerts:**
- Application errors (5XX)
- Unhealthy targets
- High response times

## Operational Procedures

### Deployment Process

1. **Infrastructure Changes:**
   ```bash
   terraform plan
   terraform apply
   ```

2. **Application Updates:**
   - Update Launch Template
   - Trigger Instance Refresh
   - Monitor rolling deployment

3. **Zero-Downtime Deployments:**
   - Instance refresh with 50% minimum healthy
   - Health check validation
   - Automatic rollback on failure

### Scaling Operations

**Manual Scaling:**
```bash
aws autoscaling update-auto-scaling-group \
  --auto-scaling-group-name <asg-name> \
  --desired-capacity <new-capacity>
```

**Scaling Policy Testing:**
```bash
# Generate CPU load for scale-up testing
stress-ng --cpu 0 --cpu-load 80 --timeout 600s
```

### Maintenance Procedures

**Instance Replacement:**
1. Terminate unhealthy instance
2. ASG automatically launches replacement
3. Wait for health check validation
4. Verify application availability

**Security Updates:**
1. Update Launch Template AMI
2. Trigger Instance Refresh
3. Monitor rolling update progress
4. Validate security compliance

## Disaster Recovery

### Availability Zone Failure

**Automatic Response:**
- ALB stops routing to failed AZ
- ASG launches replacement instances in healthy AZ
- Database fails over to standby (if Multi-AZ enabled)

**Recovery Time:**
- Detection: 60-120 seconds (health check intervals)
- Instance Launch: 3-5 minutes
- Application Ready: 5-8 minutes total

### Instance Failure

**Automatic Response:**
- Health checks detect failure within 60 seconds
- ASG terminates unhealthy instance
- New instance launched automatically
- Target group updated with healthy instance

### Database Failure

**With Multi-AZ:**
- Automatic failover to standby
- RTO: 1-2 minutes
- RPO: Near zero

**Without Multi-AZ:**
- Manual restoration from backup
- RTO: 15-30 minutes
- RPO: Up to backup frequency

## Performance Characteristics

### Capacity Planning

**Instance Sizing:**
- t2.micro: ~1 vCPU, 1 GB RAM
- Expected capacity: 100-200 concurrent users per instance
- Scaling trigger: 70% CPU utilization

**Load Testing Results:**
- Response Time: <500ms (95th percentile)
- Throughput: 1000+ requests/minute per instance
- Scaling Response: 5-8 minutes for new capacity

### Network Performance

**Bandwidth:**
- t2.micro: Up to 1 Gbps burst
- ALB: No bandwidth limits
- Cross-AZ latency: <1ms

## Cost Optimization

### Current Optimizations

1. **No NAT Gateway:** Public subnets for web servers
2. **t2.micro Instances:** Free tier eligible
3. **GP3 Storage:** Cost-effective EBS volumes
4. **Auto Scaling:** Scales down during low usage

### Cost Breakdown (Estimated Monthly)

- EC2 Instances (2x t2.micro): $16.56
- ALB: $16.20
- RDS (db.t3.micro): $12.41
- EBS Storage (16 GB): $1.60
- **Total: ~$47/month**

### Further Optimizations

1. **Reserved Instances:** 30-60% savings for predictable workloads
2. **Spot Instances:** Up to 90% savings for fault-tolerant workloads
3. **Scheduled Scaling:** Scale down during off-hours
4. **Storage Optimization:** Lifecycle policies for logs and backups

## Security Considerations

### Network Security

- **Defense in Depth:** Multiple security group layers
- **Principle of Least Privilege:** Minimal required access
- **Network Segmentation:** Public/private subnet separation

### Data Protection

- **Encryption at Rest:** EBS and RDS encryption
- **Encryption in Transit:** HTTPS (future implementation)
- **Backup Encryption:** Automated encrypted backups

### Access Control

- **IAM Roles:** Instance profiles for AWS service access
- **Security Groups:** Stateful firewall rules
- **SSH Access:** Configurable source IP restrictions

### Compliance

- **IMDSv2:** Instance metadata security
- **Audit Logging:** CloudTrail integration
- **Monitoring:** Comprehensive CloudWatch coverage

## Future Enhancements

### Short Term (1-3 months)

1. **HTTPS Implementation:**
   - SSL/TLS certificate management
   - HTTP to HTTPS redirect
   - Security headers

2. **Enhanced Monitoring:**
   - Application-level metrics
   - Custom CloudWatch dashboards
   - Alerting optimization

### Medium Term (3-6 months)

1. **CI/CD Pipeline:**
   - Automated testing
   - Blue/green deployments
   - Infrastructure as Code validation

2. **Performance Optimization:**
   - CDN integration (CloudFront)
   - Database read replicas
   - Caching layer (ElastiCache)

### Long Term (6+ months)

1. **Multi-Region Deployment:**
   - Cross-region replication
   - Global load balancing
   - Disaster recovery automation

2. **Microservices Architecture:**
   - Container orchestration (ECS/EKS)
   - Service mesh implementation
   - API Gateway integration