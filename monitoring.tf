# Comprehensive Monitoring and Alerting Configuration
# This file implements task 9 from the web-frontend-high-availability spec:
# - CloudWatch dashboard for Auto Scaling Group metrics
# - Additional CloudWatch alarms for request count and response time  
# - SNS topics for scaling event notifications
# - Custom metrics for application-level monitoring
# Requirements: 4.1, 4.4

# SNS Topics for Scaling Event Notifications
resource "aws_sns_topic" "scaling_notifications" {
  name = "${var.project}-scaling-notifications"

  tags = {
    Name        = "${var.project}-scaling-notifications"
    Environment = var.environment
    Project     = var.project
  }
}

resource "aws_sns_topic" "critical_alerts" {
  name = "${var.project}-critical-alerts"

  tags = {
    Name        = "${var.project}-critical-alerts"
    Environment = var.environment
    Project     = var.project
  }
}

# CloudWatch Dashboard for Auto Scaling Group Metrics
resource "aws_cloudwatch_dashboard" "asg_dashboard" {
  dashboard_name = "${var.project}-asg-dashboard"

  dashboard_body = jsonencode({
    widgets = [
      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/AutoScaling", "GroupDesiredCapacity", "AutoScalingGroupName", aws_autoscaling_group.web_servers.name],
            [".", "GroupInServiceInstances", ".", "."],
            [".", "GroupTotalInstances", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = "us-west-1"
          title   = "Auto Scaling Group Instance Metrics"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 0
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/EC2", "CPUUtilization", "AutoScalingGroupName", aws_autoscaling_group.web_servers.name]
          ]
          view    = "timeSeries"
          stacked = false
          region  = "us-west-1"
          title   = "Average CPU Utilization"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", aws_lb.web.arn_suffix],
            [".", "RequestCountPerTarget", "LoadBalancer", ".", "TargetGroup", aws_lb_target_group.web.arn_suffix]
          ]
          view    = "timeSeries"
          stacked = false
          region  = "us-west-1"
          title   = "Load Balancer Request Metrics"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 6
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", aws_lb.web.arn_suffix, "TargetGroup", aws_lb_target_group.web.arn_suffix],
            [".", "HealthyHostCount", ".", ".", ".", "."],
            [".", "UnHealthyHostCount", ".", ".", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = "us-west-1"
          title   = "Target Health and Response Time"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/ApplicationELB", "HTTPCode_Target_2XX_Count", "LoadBalancer", aws_lb.web.arn_suffix, "TargetGroup", aws_lb_target_group.web.arn_suffix],
            [".", "HTTPCode_Target_4XX_Count", ".", ".", ".", "."],
            [".", "HTTPCode_Target_5XX_Count", ".", ".", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = "us-west-1"
          title   = "HTTP Response Codes"
          period  = 300
        }
      },
      {
        type   = "metric"
        x      = 12
        y      = 12
        width  = 12
        height = 6

        properties = {
          metrics = [
            ["AWS/EC2", "NetworkPacketsIn", "AutoScalingGroupName", aws_autoscaling_group.web_servers.name],
            [".", "NetworkPacketsOut", ".", "."]
          ]
          view    = "timeSeries"
          stacked = false
          region  = "us-west-1"
          title   = "Network Traffic"
          period  = 300
        }
      }
    ]
  })
}

# Additional CloudWatch Alarms for Request Count and Response Time
resource "aws_cloudwatch_metric_alarm" "request_count_per_target_high" {
  alarm_name          = "${var.project}-request-count-per-target-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "RequestCountPerTarget"
  namespace           = "AWS/ApplicationELB"
  period              = "300"
  statistic           = "Sum"
  threshold           = "100"
  alarm_description   = "This metric monitors high request count per target"
  alarm_actions       = [aws_sns_topic.scaling_notifications.arn]
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.web.arn_suffix
    TargetGroup  = aws_lb_target_group.web.arn_suffix
  }

  tags = {
    Name        = "${var.project}-request-count-per-target-high"
    Environment = var.environment
    Project     = var.project
  }
}

resource "aws_cloudwatch_metric_alarm" "target_response_time_critical" {
  alarm_name          = "${var.project}-target-response-time-critical"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "3"
  metric_name         = "TargetResponseTime"
  namespace           = "AWS/ApplicationELB"
  period              = "60"
  statistic           = "Average"
  threshold           = "2"
  alarm_description   = "Critical alert for high target response time"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.web.arn_suffix
    TargetGroup  = aws_lb_target_group.web.arn_suffix
  }

  tags = {
    Name        = "${var.project}-target-response-time-critical"
    Environment = var.environment
    Project     = var.project
  }
}

# Enhanced Auto Scaling Group Monitoring Alarms
resource "aws_cloudwatch_metric_alarm" "asg_capacity_utilization" {
  alarm_name          = "${var.project}-asg-capacity-utilization-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "GroupDesiredCapacity"
  namespace           = "AWS/AutoScaling"
  period              = "300"
  statistic           = "Average"
  threshold           = "4"
  alarm_description   = "Alert when ASG capacity is approaching maximum"
  alarm_actions       = [aws_sns_topic.scaling_notifications.arn]
  treat_missing_data  = "notBreaching"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_servers.name
  }

  tags = {
    Name        = "${var.project}-asg-capacity-utilization-high"
    Environment = var.environment
    Project     = var.project
  }
}

# Application-Level Custom Metrics (HTTP Error Rate)
resource "aws_cloudwatch_metric_alarm" "http_4xx_error_rate" {
  alarm_name          = "${var.project}-http-4xx-error-rate-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "HTTPCode_Target_4XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = "300"
  statistic           = "Sum"
  threshold           = "10"
  alarm_description   = "High rate of 4XX errors from targets"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.web.arn_suffix
    TargetGroup  = aws_lb_target_group.web.arn_suffix
  }

  tags = {
    Name        = "${var.project}-http-4xx-error-rate-high"
    Environment = var.environment
    Project     = var.project
  }
}

resource "aws_cloudwatch_metric_alarm" "http_5xx_error_rate" {
  alarm_name          = "${var.project}-http-5xx-error-rate-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "1"
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = "300"
  statistic           = "Sum"
  threshold           = "5"
  alarm_description   = "High rate of 5XX errors from targets - critical issue"
  alarm_actions       = [aws_sns_topic.critical_alerts.arn]
  treat_missing_data  = "notBreaching"

  dimensions = {
    LoadBalancer = aws_lb.web.arn_suffix
    TargetGroup  = aws_lb_target_group.web.arn_suffix
  }

  tags = {
    Name        = "${var.project}-http-5xx-error-rate-high"
    Environment = var.environment
    Project     = var.project
  }
}

# Network-Level Monitoring
resource "aws_cloudwatch_metric_alarm" "network_packets_in_high" {
  alarm_name          = "${var.project}-network-packets-in-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = "2"
  metric_name         = "NetworkPacketsIn"
  namespace           = "AWS/EC2"
  period              = "300"
  statistic           = "Average"
  threshold           = "10000"
  alarm_description   = "High network packets in - potential DDoS or traffic spike"
  alarm_actions       = [aws_sns_topic.scaling_notifications.arn]
  treat_missing_data  = "notBreaching"

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.web_servers.name
  }

  tags = {
    Name        = "${var.project}-network-packets-in-high"
    Environment = var.environment
    Project     = var.project
  }
}