provider "aws" {
  region = "us-west-1"  # US West (N. California)
  
  default_tags {
    tags = {
      Environment = "dev"
      Terraform   = "true"
      Project     = "three-tier-app"
    }
  }
}