mock_provider "aws" {}
variables {
  vpc_id = "vpc-00000000000000001"
  subnets = {
    a = { az = "us-east-1a", cidr = "10.20.31.0/24", route_table_id = "rtb-00000000000000001" }
    b = { az = "us-east-1b", cidr = "10.20.32.0/24", route_table_id = "rtb-00000000000000002" }
  }
  operator_role_arn  = "arn:aws:iam::123456789012:role/stockroom"
  platform_role_arn  = "arn:aws:iam::123456789012:role/platform"
  kubernetes_version = "1.35"
  addons             = { vpc-cni = "v1.21.0-eksbuild.1", kube-proxy = "v1.35.0-eksbuild.1", coredns = "v1.13.0-eksbuild.1" }
}
run "private_api" {
  command = plan
  assert {
    condition     = aws_eks_cluster.platform.vpc_config[0].endpoint_private_access && !aws_eks_cluster.platform.vpc_config[0].endpoint_public_access && length(aws_eks_cluster.platform.enabled_cluster_log_types) == 5
    error_message = "Private API or control-plane logs changed."
  }
}
run "access_and_capacity" {
  command = plan
  assert {
    condition     = !aws_eks_cluster.platform.access_config[0].bootstrap_cluster_creator_admin_permissions && aws_eks_access_policy_association.operator.access_scope[0].type == "namespace" && contains(aws_eks_access_policy_association.operator.access_scope[0].namespaces, "stockroom")
    error_message = "Operator access is too broad."
  }
  assert {
    condition     = aws_eks_node_group.workers.scaling_config[0].min_size == 2 && aws_eks_node_group.workers.update_config[0].max_unavailable == 1 && length(module.network.ids) == 2
    error_message = "Worker capacity or subnet count changed."
  }
}
run "reject_shared_admin" {
  command = plan
  variables { platform_role_arn = "arn:aws:iam::123456789012:role/stockroom" }
  expect_failures = [var.platform_role_arn]
}
