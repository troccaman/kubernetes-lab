# --- RBAC: a read-only account ---

# An account for programs, not people

resource "kubernetes_service_account_v1" "viewer" {
    metadata {
        name      = "viewer"
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name
    }
}

# Gives the account the built-in "view" role, only in this namespace
resource "kubernetes_role_binding_v1" "viewer" {
    metadata {
        name      = "viewer-binding"
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name
    }

    role_ref {
        api_group = "rbac.authorization.k8s.io"
        kind      = "ClusterRole"
        name      = "view" # Read onkly
    }

    subject {
        kind      = "ServiceAccount"
        name      = kubernetes_service_account_v1.viewer.metadata[0].name
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name
    }
}

# --- NetworkPolicy: only Pods with role=client may reach the web Pods ---

resource "kubernetes_network_policy_v1" "web_allow_clients" {
    metadata {
        name      = "web-allow-clients"
        namespace = kubernetes_namespace_v1.workshop.metadata[0].name 
    }
    spec {
        pod_selector {
            match_labels = local.labels # Protects the web Pods
        }

        policy_types = ["Ingress"] # Controls incoming traffic only

        ingress {
            from {
                pod_selector {
                    match_labels = {
                        role = "client" # Only Pods with this label get in
                    }
                }
            }

            ports {
                port     = "80"
                protocol = "TCP"
            }
        }
    }
}