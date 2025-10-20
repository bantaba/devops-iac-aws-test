# VPC Outputs
output "vpc_id" {
  description = "The ID of the VPC"
  value       = module.vpc.vpc_id
}

# Subnet Outputs
output "public_subnet_ids" {
  description = "List of public subnet IDs"
  value       = module.vpc.public_subnets
}

output "private_subnet_ids" {
  description = "List of private subnet IDs"
  value       = module.vpc.private_subnets
}

# Additional VPC Outputs
output "vpc_cidr_block" {
  description = "The CIDR block of the VPC"
  value       = module.vpc.vpc_cidr_block
}

output "public_subnet_cidr_blocks" {
  description = "List of public subnet CIDR blocks"
  value       = module.vpc.public_subnets_cidr_blocks
}

output "private_subnet_cidr_blocks" {
  description = "List of private subnet CIDR blocks"
  value       = module.vpc.private_subnets_cidr_blocks
}

# Security Group Outputs
output "alb_security_group_id" {
  description = "ID of the Application Load Balancer security group"
  value       = aws_security_group.alb.id
}

output "web_security_group_id" {
  description = "ID of the web server security group"
  value       = aws_security_group.web.id
}

output "database_security_group_id" {
  description = "ID of the database security group"
  value       = aws_security_group.database.id
}

# RDS Outputs
output "rds_endpoint" {
  description = "The connection endpoint for the RDS instance"
  value       = aws_db_instance.database.endpoint
}

output "rds_db_name" {
  description = "The database name"
  value       = aws_db_instance.database.db_name
}

output "rds_username" {
  description = "The master username for the database"
  value       = aws_db_instance.database.username
}

output "rds_port" {
  description = "The port the database is listening on"
  value       = aws_db_instance.database.port
}



# Application Load Balancer Outputs
output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer for accessing the application"
  value       = aws_lb.web.dns_name
}

output "alb_zone_id" {
  description = "Zone ID of the Application Load Balancer"
  value       = aws_lb.web.zone_id
}

output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = aws_lb.web.arn
}

output "target_group_arn" {
  description = "ARN of the Target Group for monitoring"
  value       = aws_lb_target_group.web.arn
}

output "alb_listener_arn" {
  description = "ARN of the ALB Listener"
  value       = aws_lb_listener.web.arn
}

# Auto Scaling Group Outputs
output "autoscaling_group_arn" {
  description = "ARN of the Auto Scaling Group"
  value       = aws_autoscaling_group.web_servers.arn
}

output "autoscaling_group_name" {
  description = "Name of the Auto Scaling Group"
  value       = aws_autoscaling_group.web_servers.name
}

# Launch Template Outputs
output "launch_template_id" {
  description = "ID of the Launch Template for reference"
  value       = aws_launch_template.web_server.id
}

output "launch_template_latest_version" {
  description = "Latest version of the Launch Template"
  value       = aws_launch_template.web_server.latest_version
}

# Monitoring and Alerting Outputs
output "sns_scaling_notifications_topic_arn" {
  description = "ARN of the SNS topic for scaling event notifications"
  value       = aws_sns_topic.scaling_notifications.arn
}

output "sns_critical_alerts_topic_arn" {
  description = "ARN of the SNS topic for critical alerts"
  value       = aws_sns_topic.critical_alerts.arn
}

output "cloudwatch_dashboard_url" {
  description = "URL to the CloudWatch dashboard for Auto Scaling Group metrics"
  value       = "https://us-west-1.console.aws.amazon.com/cloudwatch/home?region=us-west-1#dashboards:name=${aws_cloudwatch_dashboard.asg_dashboard.dashboard_name}"
}

output "monitoring_alarms" {
  description = "List of monitoring alarm names for reference"
  value = [
    aws_cloudwatch_metric_alarm.cpu_high.alarm_name,
    aws_cloudwatch_metric_alarm.cpu_low.alarm_name,
    aws_cloudwatch_metric_alarm.asg_healthy_hosts.alarm_name,
    aws_cloudwatch_metric_alarm.target_response_time.alarm_name,
    aws_cloudwatch_metric_alarm.unhealthy_host_count.alarm_name,
    aws_cloudwatch_metric_alarm.request_count_high.alarm_name,
    aws_cloudwatch_metric_alarm.request_count_per_target_high.alarm_name,
    aws_cloudwatch_metric_alarm.target_response_time_critical.alarm_name,
    aws_cloudwatch_metric_alarm.asg_capacity_utilization.alarm_name,
    aws_cloudwatch_metric_alarm.http_4xx_error_rate.alarm_name,
    aws_cloudwatch_metric_alarm.http_5xx_error_rate.alarm_name,
    aws_cloudwatch_metric_alarm.network_packets_in_high.alarm_name
  ]
}