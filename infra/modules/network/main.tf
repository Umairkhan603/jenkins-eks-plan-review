variable "vpc_id" { type = string }
variable "subnets" {
  type = map(object({ az = string, cidr = string, route_table_id = string }))
  validation {
    condition     = length(var.subnets) >= 2 && length(distinct([for s in var.subnets : s.az])) == length(var.subnets) && alltrue([for s in var.subnets : can(cidrnetmask(s.cidr)) && can(regex("^us-east-1[a-z]$", s.az)) && can(regex("^rtb-[a-f0-9]+$", s.route_table_id))])
    error_message = "Supply at least two distinct us-east-1 zones with IPv4 ranges and existing private route tables."
  }
}
resource "aws_subnet" "workers" {
  for_each                = var.subnets
  vpc_id                  = var.vpc_id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false
  tags                    = { Name = "eks-${each.key}", "kubernetes.io/role/internal-elb" = "1" }
}
resource "aws_route_table_association" "workers" {
  for_each       = var.subnets
  subnet_id      = aws_subnet.workers[each.key].id
  route_table_id = each.value.route_table_id
}
output "ids" {
  value      = [for s in aws_subnet.workers : s.id]
  depends_on = [aws_route_table_association.workers]
}
