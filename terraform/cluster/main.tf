terraform {
    required_providers {
        kind = {
            source = "tehcyx/kind" # Community provider that runs kind
            version = ">= 0.8"
        }
    }
}

provider "kind" {}

# THe same cluster as kind-config.yml: 1 control plane and 2 workers.
resource "kind_cluster" "lab" {
    name            = "lab"
    node_image      = "kindest/node:v1.37.0"                # Same Kubernetes version as before
    wait_for_ready  = true                                  # Wait until all nodes are ready
    kubeconfig_path = abspath("${path.module}/kubeconfig")  # Connection file, kept in this folder

    kind_config {
    kind        = "Cluster"
    api_version = "kind.x-k8s.io/v1alpha4"

    node {
      role = "control-plane" # Makes the decisions
    }
    node {
      role = "worker" # Runs the Pods
    }
    node {
      role = "worker"
    }
  }
}

# 4. Create outputs.tf