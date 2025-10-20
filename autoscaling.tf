# Auto Scaling Group for Web Servers
resource "aws_autoscaling_group" "web_servers" {
  name                = "${var.project}-asg"
  vpc_zone_identifier = module.vpc.public_subnets
  target_group_arns   = [aws_lb_target_group.web.arn]

  # Capacity configuration (2-6 instances as per requirements)
  min_size         = 2
  max_size         = 6
  desired_capacity = 2

  # Health check configuration
  health_check_type         = "ELB"
  health_check_grace_period = 300

  # Launch template configuration
  launch_template {
    id      = aws_launch_template.web_server.id
    version = "$Latest"
  }

  # Instance refresh configuration for rolling updates
  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 300
    }
    triggers = ["tag"]
  }

  # Enable instance protection from scale-in during updates
  protect_from_scale_in = false

  # Termination policies
  termination_policies = ["OldestInstance"]

  # Wait for capacity timeout
  wait_for_capacity_timeout = "10m"

  # Tags for the Auto Scaling Group
  tag {
    key                 = "Name"
    value               = "${var.project}-asg"
    propagate_at_launch = false
  }

  tag {
    key                 = "Environment"
    value               = var.environment
    propagate_at_launch = true
  }

  tag {
    key                 = "Project"
    value               = var.project
    propagate_at_launch = true
  }

  tag {
    key                 = "Terraform"
    value               = "true"
    propagate_at_launch = true
  }

  tag {
    key                 = "Role"
    value               = "frontend"
    propagate_at_launch = true
  }

  # Lifecycle management
  lifecycle {
    create_before_destroy = true
  }
}

# Auto Scaling Policies
resource "aws_autoscaling_policy" "scale_up" {
  name                   = "${var.project}-asg-scale-up"
  scaling_adjustment     = 1
  adjustment_type        = "ChangeInCapacity"
  cooldown              = 300
  autoscaling_group_name = aws_autoscaling_group.web_servers.name
  policy_type           = "SimpleScaling"
}

resource "aws_autoscaling_policy" "scale_down" {
  name                   = "${var.project}-asg-scale-down"
  scaling_adjustment     = -1
  adjustment_type        = "ChangeInCapacity"
  cooldown              = 300
  autoscaling_group_name = aws_autoscaling_group.web_servers.name
  policy_type           = "SimpleScaling"
}

# CloudWatch Alarms for Auto Scaling
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "${var.project}-asg-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = "300"
  statistic           = "Average"
  threshold           = "70"
  alarm_description   = "This metric monitors ec2 cpu utilization for scale up"
  alarm_actions       = [aws_autoscaling_policy.scale_up.arn, aws_sns_topic.scaling_notifications.arn]

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_servers.name
  }
}

resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "${var.project}-asg-cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = "300"
  statistic           = "Average"
  threshold           = "25"
  alarm_description   = "This metric monitors ec2 cpu utilization for scale down"
  alarm_actions       = [aws_autoscaling_policy.scale_down.arn, aws_sns_topic.scaling_notifications.arn]

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_servers.name
  }
}

# Additional CloudWatch Alarms for Auto Scaling Group Monitoring
resource "aws_cloudwatch_metric_alarm" "asg_healthy_hosts" {
  alarm_name          = "${var.project}-asg-healthy-hosts-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "GroupInServiceInstances"
  namespace           = "AWS/AutoScaling"
  period              = "60"
  statistic           = "Average"
  threshold           = "1"
  alarm_description   = "This metric monitors the number of healthy instances in the Auto Scaling Group"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  treat_missing_data  = "breaching"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_servers.name
  }
}

resource "aws_cloudwatch_metric_alarm" "asg_instance_launch_errors" {
  alarm_name          = "${var.project}-asg-launch-errors"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "GroupTotalInstances"
  namespace           = "AWS/AutoScaling"
  period              = "300"
  statistic           = "Maximum"
  threshold           = aws_autoscaling_group.web_servers.max_size
  alarm_description   = "This metric monitors for Auto Scaling Group launch errors"
  treat_missing_data  = "notBreaching"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_servers.name
  }
}