output "bucket_arn" {
  value = aws_s3_bucket.legacy_app.arn
}

output "bucket_id" {
  value = aws_s3_bucket.legacy_app.id
}

output "security_group_id" {
  value = aws_security_group.legacy_web.id
}
