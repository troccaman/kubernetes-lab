output "replicas" {
    value = kubernetes_deployment_v1.web.spec[0].replicas
}

output "image" {
    value = var.image
}