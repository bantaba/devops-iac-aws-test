# Launch Template for Auto Scaling Group
resource "aws_launch_template" "web_server" {
  name_prefix   = "${var.project}-web-"
  description   = "Launch template for web server Auto Scaling Group"
  image_id      = data.aws_ami.ubuntu.id
  instance_type = var.instance_type

  # Security group configuration
  vpc_security_group_ids = [aws_security_group.web.id]

  # User data script for application setup
  user_data = base64encode(templatefile("${path.module}/scripts/user-data.sh", {
    project = var.project
  }))

  # EBS block device configuration with encryption
  block_device_mappings {
    device_name = "/dev/sda1"
    ebs {
      volume_size           = var.ec2_root_volume_size
      volume_type           = "gp3"
      encrypted            = true
      delete_on_termination = true
    }
  }

  # Instance metadata options (IMDSv2 enforcement)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    instance_metadata_tags      = "enabled"
  }

  # Enable detailed monitoring
  monitoring {
    enabled = true
  }

  # Network interface configuration
  network_interfaces {
    associate_public_ip_address = true
    security_groups            = [aws_security_group.web.id]
    delete_on_termination      = true
  }

  # Tag specifications for instances created from this template
  tag_specifications {
    resource_type = "instance"
    tags = {
      Name        = "${var.project}-asg-instance"
      Role        = "frontend"
      Environment = var.environment
      Terraform   = "true"
      Project     = var.project
      LaunchedBy  = "AutoScalingGroup"
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags = {
      Name        = "${var.project}-asg-volume"
      Environment = var.environment
      Project     = var.project
      Terraform   = "true"
    }
  }

  tag_specifications {
    resource_type = "network-interface"
    tags = {
      Name        = "${var.project}-asg-eni"
      Environment = var.environment
      Project     = var.project
      Terraform   = "true"
    }
  }

  # Launch template tags
  tags = {
    Name        = "${var.project}-launch-template"
    Environment = var.environment
    Project     = var.project
    Terraform   = "true"
    Purpose     = "AutoScalingGroup"
  }

  # Lifecycle management
  lifecycle {
    create_before_destroy = true
  }
}