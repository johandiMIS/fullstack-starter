variable "bucket_name_prefix" {
  description = "Prefix for the S3 bucket name"
  type        = string
  default     = "fullstack-starter-bucket"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-southeast-1"
}

variable "default_tags" {
  description = "Default tags to apply to all resources"
  type        = map(string)
  default = {
    "Project" = "fullstack-starter"
  }
}

variable "github_repo" {
  description = "GitHub repository name"
  type        = string
  default     = "johandiMIS/fullstack-starter@1484224356"
}
