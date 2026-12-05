output "account_id" {
  value = data.aws_caller_identity.me.account_id
}

output "state_bucket_name" {
  value = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_arn" {
  value = aws_s3_bucket.tfstate.arn
}

