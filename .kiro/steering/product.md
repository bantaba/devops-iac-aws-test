# Product Overview

This is a **three-tier web application** infrastructure project that demonstrates high availability architecture on AWS. The application consists of:

- **Presentation Tier**: Application Load Balancer distributing traffic across multiple Availability Zones
- **Application Tier**: Auto Scaling Group of EC2 instances running Nginx web servers with a simple HTML application
- **Data Tier**: RDS MySQL database in private subnets

## Key Features

- High availability across multiple AZs (us-west-1a, us-west-1b)
- Auto scaling based on CPU utilization
- Health monitoring with CloudWatch integration
- Secure network architecture with public/private subnet separation
- Load balancing with health checks

## Target Environment

- **Region**: US West (N. California) - us-west-1
- **Environment**: Development/Testing (configured for cost optimization)
- **Instance Types**: t2.micro (EC2), db.t3.micro (RDS) for free tier eligibility