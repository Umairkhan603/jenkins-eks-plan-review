terraform {
  required_version = "= 1.9.8"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.100.0"
    }
  }
}
provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = { ManagedBy = "Terraform", Project = var.name }
  }
}
variable "name" {
  type    = string
  default = "stockroom-review-09"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,34}$", var.name))
    error_message = "Use a lowercase name of 3 to 35 characters."
  }
}
variable "vpc_id" { type = string }
variable "subnets" { type = map(object({ az = string, cidr = string, route_table_id = string })) }
variable "operator_role_arn" {
  type = string
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/.+$", var.operator_role_arn))
    error_message = "Use a dedicated IAM role, never the account root."
  }
}
variable "kubernetes_version" {
  type        = string
  description = "Explicit EKS minor version reviewed for the target region."
  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.kubernetes_version))
    error_message = "Pass a Kubernetes minor version such as 1.35."
  }
}
variable "addons" {
  type = map(string)
  validation {
    condition     = toset(keys(var.addons)) == toset(["vpc-cni", "kube-proxy", "coredns"]) && alltrue([for v in values(var.addons) : can(regex("^v[0-9.]+-eksbuild[.][0-9]+$", v))])
    error_message = "Pin compatible vpc-cni, kube-proxy and coredns builds."
  }
}
module "network" {
  source  = "./modules/network"
  vpc_id  = var.vpc_id
  subnets = var.subnets
}
resource "aws_cloudwatch_log_group" "control" {
  name              = "/aws/eks/${var.name}/cluster"
  retention_in_days = 30
}
resource "aws_eks_cluster" "platform" {
  name                      = var.name
  role_arn                  = aws_iam_role.control.arn
  version                   = var.kubernetes_version
  enabled_cluster_log_types = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }
  vpc_config {
    subnet_ids              = module.network.ids
    endpoint_private_access = true
    endpoint_public_access  = false
  }
  depends_on = [aws_cloudwatch_log_group.control, aws_iam_role_policy_attachment.control]
}
resource "aws_eks_access_entry" "operator" {
  cluster_name  = aws_eks_cluster.platform.name
  principal_arn = var.operator_role_arn
}
resource "aws_eks_access_policy_association" "operator" {
  cluster_name  = aws_eks_cluster.platform.name
  principal_arn = aws_eks_access_entry.operator.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminPolicy"
  access_scope {
    type       = "namespace"
    namespaces = ["stockroom"]
  }
}
resource "aws_eks_addon" "network" {
  for_each                    = toset(["vpc-cni", "kube-proxy"])
  cluster_name                = aws_eks_cluster.platform.name
  addon_name                  = each.key
  addon_version               = var.addons[each.key]
  resolve_conflicts_on_create = "OVERWRITE"
}
resource "aws_eks_node_group" "workers" {
  cluster_name    = aws_eks_cluster.platform.name
  node_group_name = "${var.name}-workers"
  node_role_arn   = aws_iam_role.worker.arn
  subnet_ids      = module.network.ids
  ami_type        = "AL2023_x86_64_STANDARD"
  instance_types  = ["m6i.large"]
  capacity_type   = "ON_DEMAND"
  scaling_config {
    min_size     = 2
    desired_size = 2
    max_size     = 4
  }
  update_config { max_unavailable = 1 }
  depends_on = [aws_iam_role_policy_attachment.worker, aws_eks_addon.network]
}
resource "aws_eks_addon" "dns" {
  cluster_name                = aws_eks_cluster.platform.name
  addon_name                  = "coredns"
  addon_version               = var.addons["coredns"]
  resolve_conflicts_on_create = "OVERWRITE"
  depends_on                  = [aws_eks_node_group.workers]
}
output "cluster_name" { value = aws_eks_cluster.platform.name }
output "worker_subnets" { value = module.network.ids }
output "node_group" { value = aws_eks_node_group.workers.node_group_name }
variable "platform_role_arn" {
  type        = string
  description = "Separate audited platform administrator for namespace bootstrap and recovery."
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/.+$", var.platform_role_arn)) && var.platform_role_arn != var.operator_role_arn
    error_message = "Use a separate controlled platform IAM role."
  }
}
resource "aws_eks_access_entry" "platform" {
  cluster_name  = aws_eks_cluster.platform.name
  principal_arn = var.platform_role_arn
}
resource "aws_eks_access_policy_association" "platform" {
  cluster_name  = aws_eks_cluster.platform.name
  principal_arn = aws_eks_access_entry.platform.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  access_scope { type = "cluster" }
}
