data "aws_caller_identity" "current" {}

resource "aws_eks_cluster" "eks-cluster" {
  name = var.eks_cluster_name

  access_config {
    authentication_mode = "API"
  }

  role_arn = aws_iam_role.eks-cluster-role.arn
  version  = var.eks_version

  vpc_config {
    subnet_ids = [
      var.subnet_ids["application-EKS-AZ1"],
      var.subnet_ids["application-EKS-AZ2"]
    ]
  }

  tags = {
    Project = "EKS_Project"
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster_AmazonEKSClusterPolicy
  ]
}

resource "aws_iam_role" "eks-cluster-role" {
  name = "eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = ["sts:AssumeRole", "sts:TagSession"]
      Effect = "Allow"
      Principal = {
        Service = "eks.amazonaws.com"
      }
    }]
  })

  tags = {
    Project = "EKS_Project"
  }
}

resource "aws_iam_role_policy_attachment" "cluster_AmazonEKSClusterPolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role       = aws_iam_role.eks-cluster-role.name
}

resource "aws_eks_node_group" "eks-cluster-ng" {
  cluster_name    = aws_eks_cluster.eks-cluster.name
  node_group_name = "eks-cluster-node-group"
  node_role_arn   = aws_iam_role.eks-cluster-ng-role.arn
  subnet_ids = [
    var.subnet_ids["application-EKS-AZ1"],
    var.subnet_ids["application-EKS-AZ2"]
  ]
  instance_types = var.node_instance_types
  capacity_type  = var.node_capacity_type

  launch_template {
    id      = aws_launch_template.eks-nodes-lt.id
    version = aws_launch_template.eks-nodes-lt.latest_version
  }

  scaling_config {
    desired_size = var.node_desired_size
    max_size     = var.node_max_size
    min_size     = var.node_min_size
  }

  update_config {
    max_unavailable = 1
  }

  tags = {
    Project = "EKS_Project"
  }

  depends_on = [
    aws_iam_role_policy_attachment.eks_ng_role_policies,
  ]
}

resource "aws_launch_template" "eks-nodes-lt" {
  name_prefix = "eks-nodes-"

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tags = {
    Project = "EKS_Project"
  }
}

resource "aws_iam_role" "eks-cluster-ng-role" {
  name = "eks-cluster-node-group-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
    }]
  })

  tags = {
    Project = "EKS_Project"
  }
}

resource "aws_iam_role_policy_attachment" "eks_ng_role_policies" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
    "arn:aws:iam::aws:policy/AmazonS3FullAccess",
    "arn:aws:iam::aws:policy/ComprehendFullAccess",
    "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
  ])

  policy_arn = each.value
  role       = aws_iam_role.eks-cluster-ng-role.name
}

resource "aws_eks_access_entry" "eks-access-entry" {
  for_each = toset([
    "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root",
  ])

  cluster_name  = aws_eks_cluster.eks-cluster.name
  principal_arn = each.value
  type          = "STANDARD"

  tags = {
    Name    = "eks-access-entry"
    Project = "EKS_Project"
  }
}

resource "aws_eks_access_policy_association" "admin-eks-access" {
  for_each = toset([
    "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root",
  ])

  cluster_name  = aws_eks_cluster.eks-cluster.name
  principal_arn = each.value
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}

resource "aws_ecr_repository" "ss-application-ecr" {
  for_each = toset([
    "ss-application-frontend",
    "ss-application-backend"
  ])
  name                 = each.value
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = {
    Project = "EKS_Project"
  }
}

resource "aws_iam_policy" "aws-lb-controller-IAMPolicy" {
  name   = "AWSLoadBalancerControllerIAMPolicy"
  policy = file("${path.module}/iam_policy.json")

  tags = {
    Project = "EKS_Project"
  }
}