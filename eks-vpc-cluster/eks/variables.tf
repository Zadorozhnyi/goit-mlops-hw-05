variable "region" {
  description = "AWS region. Must match the region of the VPC state and of vpc/variables.tf."
  type        = string
  default     = "us-east-1"
}

variable "project" {
  description = "Project name, used as a prefix for resource names and tags"
  type        = string
  default     = "mlops"
}

variable "environment" {
  description = "Environment name, used in tags"
  type        = string
  default     = "dev"
}

variable "cluster_name" {
  description = "Name of the EKS cluster. Must match cluster_name in vpc/variables.tf so the subnet tags line up."
  type        = string
  default     = "mlops-eks"
}

variable "kubernetes_version" {
  description = <<-EOT
    Kubernetes version for the control plane. Keep this on a version in
    STANDARD support: extended support costs $0.60/hour instead of $0.10.
    Check with: aws eks describe-cluster-versions
  EOT
  type        = string
  default     = "1.35"
}

variable "endpoint_public_access" {
  description = "Expose the API server publicly so kubectl works from a workstation without a VPN"
  type        = bool
  default     = true
}

variable "cpu_node_group" {
  description = <<-EOT
    Size and instance types of the general-purpose node group.

    t3.small rather than the more natural t3.medium: this AWS account is
    restricted to the Free Tier, and EC2 rejects anything outside that list
    with "InvalidParameterCombination - The specified instance type is not
    eligible for Free Tier". The allowed set in us-east-1 is t3.micro,
    t3.small, t4g.micro, t4g.small, c7i-flex.large and m7i-flex.large.
    Check before changing:
      aws ec2 describe-instance-types --filters Name=free-tier-eligible,Values=true
  EOT
  type = object({
    instance_types = list(string)
    min_size       = number
    max_size       = number
    desired_size   = number
  })
  default = {
    instance_types = ["t3.small"]
    min_size       = 1
    max_size       = 3
    desired_size   = 2
  }
}

variable "gpu_node_group" {
  description = <<-EOT
    Size and instance types of the workload-isolated node group.
    Real GPU instances (g4dn.xlarge and up) cost roughly ten times a t3.small
    and are not needed to demonstrate the split, so this group runs on CPU
    instances and is isolated by a label and a taint instead. See README.
  EOT
  type = object({
    instance_types = list(string)
    min_size       = number
    max_size       = number
    desired_size   = number
  })
  default = {
    instance_types = ["t3.small"]
    min_size       = 1
    max_size       = 2
    desired_size   = 1
  }
}
