data "aws_availability_zones" "available" {
  state = "available"
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.4.0"

  name = "three-tier-vpc"
  cidr = "10.40.0.0/16"

  # Use specific availability zones
  azs             = ["us-west-1a", "us-west-1b"]
  public_subnets  = ["10.40.1.0/24", "10.40.2.0/24"]
  private_subnets = ["10.40.11.0/24", "10.40.12.0/24"]

  # Subnet names
  public_subnet_names  = ["PubSub01", "PubSub02"]
  private_subnet_names = ["PvtSub01", "PvtSub02"]

  # Enable DNS hostnames and DNS support
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Disable NAT Gateway as per requirements
  enable_nat_gateway = false
  single_nat_gateway = false

  # Create a dedicated network ACL for each type of subnet
  public_dedicated_network_acl  = true
  private_dedicated_network_acl = true

  # Security group for the database
  create_database_subnet_group = false # We'll create custom security groups separately

  # Tags
  public_subnet_tags = {
    Tier = "Public"
  }

  private_subnet_tags = {
    Tier = "Private"
  }
}