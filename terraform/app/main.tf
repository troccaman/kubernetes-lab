terraform {
    required_providers {
        kubernetes = {
            source  = "hashicorp/kubernetes"
            version = "~> 3.0"
        }
    }
}

# Connects to the cluster that terraform/cluster created
provider "kubernetes" {
    config_path = "../cluster/kubeconfig"
}

# Values used in several places. Change once, used everywhere
locals {
    labels = {
        app = "web"
    }
}

# Same as: kubectl create namespace workshop
resource "kubernetes_namespace_v1" "workshop" {
    metadata {
        name = "workshop"

        # Pod Security: block unsafe Pods, warn about the strictest level
        labels = {
            "pod-security.kubernetes.io/enforce" = var.pod_security_level
            "pod-security.kubernetes.io/warn"    = "restricted"
        }
    }
}

# Same as web.yml
resource "kubernetes_deployment_v1" "web" {
    metadata {
        name      = "web"
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name # Created after the namespace
    }
    spec {
        replicas = var.replicas # Was: replicas = 3
        selector {
            match_labels = local.labels # In the Deployment selector
        }

        template {
            metadata {
                labels = local.labels # In the Pod template
            }

        spec {
            container {
                name  = "web"
                image = var.image # Was: image = "nginx:stable-alpine"

                resources {
                    limits = {
                        cpu = "250m"
                        memory = "128Mi"
                    }
                }

                security_context {
                    allow_privilege_escalation = false
                }
            }
        }
    }
}
}

# Same as service.yml
resource "kubernetes_service_v1" "front_desk" {
    metadata {
        name      = "front-desk"
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name
    }

    spec {
        selector = local.labels # In the Service

        port {
            port        = 80
            target_port = 80
        }
  }
}