variable "aws_region" {
  description = "AWS region containing the legacy resources."
  type        = string
  default     = "ap-southeast-1"
}

variable "clickops_bucket_name" {
  description = "Name of the existing ClickOps S3 bucket."
  type        = string
}

variable "clickops_sg_id" {
  description = "ID of the existing ClickOps security group."
  type        = string
}

variable "allowed_ssh_cidr" {
  description = "IPv4 CIDR permitted to reach the security group over SSH."
  type        = string
  default     = "203.0.113.10/32"
}
