# Create DB subnet group
resource "aws_db_subnet_group" "database" {
  name        = "database-subnet-group"
  description = "Database subnet group for RDS"
  subnet_ids  = module.vpc.private_subnets

  tags = {
    Name = "devops-database-subnet-group"
  }
}

# Create RDS Instance
resource "aws_db_instance" "database" {
  identifier = "devops-mysql-db"

  # Engine configuration
  engine         = "mysql"
  engine_version = "8.0"

  # Instance configuration (free tier)
  instance_class     = "db.t3.micro"
  allocated_storage  = 20
  storage_type       = "gp2"

  # Database configuration
  db_name  = var.db_name
  username = var.db_username
  password = var.db_password

  # Network configuration
  db_subnet_group_name   = aws_db_subnet_group.database.name
  vpc_security_group_ids = [aws_security_group.database.id]

  # Additional configuration
  publicly_accessible  = false
  skip_final_snapshot = true  # For development/testing purposes

  # Free tier settings
  multi_az = false
  
  # Backup configuration
  backup_retention_period = 7
  backup_window          = "03:00-04:00"
  maintenance_window     = "Mon:04:00-Mon:05:00"

  # Enhanced monitoring
  monitoring_interval = 0  # Disabled for free tier

  tags = {
    Name        = "devops-mysql-db"
    Environment = "development"
  }
}