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

# Same as: kubectl create namespace workshop
resource "kubernetes_namespace_v1" "workshop" {
    metadata {
        name = "workshop"
    }
}

# Same as web.yml
resource "kubernetes_deployment_v1" "web" {
    metadata {
        name      = "web"
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name # Created after the namespace
    }
    spec {
        replicas = 3
        selector {
            match_labels = {
                app = "web" # Must match the Pod label below
            }
        }

        template {
            metadata {
                labels = {
                    app = "web"
                }
            }

        spec {
            container {
                name  = "web"
                image = "nginx:stable-alpine"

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
        selector = {
            app = "web" # Sends traffic to Pods with this label
        }

        port {
            port        = 80
            target_port = 80
        }
  }
}