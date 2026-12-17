variable "aws_region" {
  description = "AWS region for all resources."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  type        = string
  description = "Short lowercase project prefix used in AWS resource names."
  default     = "aircraft-management"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,25}$", var.project_name))
    error_message = "project_name must be 3-26 lowercase letters, digits or hyphens and start with a letter."
  }
}

variable "environment" {
  type    = string
  default = "production"
}

variable "vpc_cidr" {
  type    = string
  default = "10.40.0.0/16"
}

variable "kubernetes_version" {
  type        = string
  description = "EKS Kubernetes version; select a version currently supported by EKS in ap-south-1."
  default     = "1.34"
}

variable "node_instance_types" {
  type    = list(string)
  default = ["m7i-flex.large"]
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 3
}

variable "github_owner" {
  description = "GitHub user or organization that owns the repository. Replace CHANGE_ME before applying."
  type        = string
  default     = "CHANGE_ME"
}

variable "github_repository" {
  description = "Repository name without owner. Replace CHANGE_ME before applying."
  type        = string
  default     = "CHANGE_ME"
}

variable "github_branch" {
  description = "Only this branch can assume the deployment role."
  type        = string
  default     = "main"
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public Kubernetes API endpoint. Restrict this to trusted egress IPs where possible."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}
