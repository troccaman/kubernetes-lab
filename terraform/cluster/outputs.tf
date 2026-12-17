# Values printed after terraform apply.
output "cluster_name" {
  value = kind_cluster.lab.name
}

output "endpoint" {
  description = "Address of the Kubernetes API server"
  value       = kind_cluster.lab.endpoint
}

output "kubeconfig_path" {
  description = "Use with: export KUBECONFIG=$(terraform output -raw kubeconfig_path)"
  value       = kind_cluster.lab.kubeconfig_path
}