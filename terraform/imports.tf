import {
  to = aws_s3_bucket.legacy_app
  id = var.clickops_bucket_name
}

import {
  to = aws_security_group.legacy_web
  id = var.clickops_sg_id
}
