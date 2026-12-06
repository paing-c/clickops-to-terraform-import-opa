resource "aws_s3_bucket" "legacy_app" {
  bucket = var.clickops_bucket_name

  tags = {
    ManagedBy   = "Terraform"
    Environment = "dev"
    Migration   = "clickops-import"
  }
}

resource "aws_s3_bucket_public_access_block" "legacy_app" {
  bucket = aws_s3_bucket.legacy_app.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "legacy_app" {
  bucket = aws_s3_bucket.legacy_app.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_security_group" "legacy_web" {
  id = var.clickops_sg_id
}

resource "aws_security_group" "legacy_web" {
  name        = "clickops-legacy-web-sg"
  description = "Legacy web security group imported from ClickOps"
  vpc_id      = data.aws_security_group.legacy_web.vpc_id

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    ManagedBy   = "Terraform"
    Environment = "dev"
  }
}
