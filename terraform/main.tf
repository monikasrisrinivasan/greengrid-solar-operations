terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# AWS Provider
provider "aws" {
  region = var.region
}

# Variables
variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "team" {
  type    = string
  default = "training"
}

variable "admin_cidr" {
  type = string
}

variable "ami_id" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.small"
}

variable "key_name" {
  type = string
}

# VPC
resource "aws_vpc" "main" {
  cidr_block = "10.50.0.0/16"

  tags = {
    Name        = "greengrid-vpc"
    Project     = "GreenGrid"
    Team        = var.team
    Environment = "Training"
  }
}

# Public Subnet
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = "10.50.1.0/24"
  map_public_ip_on_launch = true

  tags = {
    Name        = "greengrid-public"
    Project     = "GreenGrid"
    Team        = var.team
    Environment = "Training"
  }
}

# Internet Gateway
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "greengrid-igw"
    Project = "GreenGrid"
  }
}

# Public Route Table
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name    = "greengrid-public-rt"
    Project = "GreenGrid"
  }
}

# Route Table Association
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# Security Group
resource "aws_security_group" "app" {
  name        = "greengrid-app"
  description = "Security group for GreenGrid EC2"
  vpc_id      = aws_vpc.main.id

  # SSH access from administrator IP only
  ingress {
    description = "Admin SSH only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  # Outbound internet access
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "greengrid-app-sg"
    Project     = "GreenGrid"
    Team        = var.team
    Environment = "Training"
  }
}

# Ubuntu EC2 Instance
resource "aws_instance" "app" {
  ami           = var.ami_id
  instance_type = var.instance_type

  subnet_id                   = aws_subnet.public.id
  associate_public_ip_address = true

  vpc_security_group_ids = [
    aws_security_group.app.id
  ]

  # Existing AWS EC2 key pair
  key_name = var.key_name

  # Encrypted 20 GB EBS volume
  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
  }

  # Require IMDSv2
  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name        = "greengrid-app"
    Project     = "GreenGrid"
    Team        = var.team
    Environment = "Training"
  }

  depends_on = [
    aws_route_table_association.public
  ]
}

# Outputs
output "instance_id" {
  description = "GreenGrid EC2 instance ID"
  value       = aws_instance.app.id
}

output "public_ip" {
  description = "GreenGrid EC2 public IP"
  value       = aws_instance.app.public_ip
}

output "ssh_command" {
  description = "SSH command for Ubuntu EC2"
  value       = "ssh -i <private-key.pem> ubuntu@${aws_instance.app.public_ip}"
}