output "account_id" {
  value = data.aws_caller_identity.me.account_id
}

output "state_bucket_name" {
  value = aws_s3_bucket.tfstate.bucket
}

output "state_bucket_arn" {
  value = aws_s3_bucket.tfstate.arn
}

output "tf_plan_role_arn" {
  value = aws_iam_role.tf_plan.arn
}
output "tf_apply_role_arn" {
  value = aws_iam_role.tf_apply.arn
}
