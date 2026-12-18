# Kubernetes basics with kind

This lab runs the NGINX web server on a local Kubernetes cluster. It starts with a single Pod and adds a Deployment, a Service, a cluster with three nodes, backups and access rules. Then the same setup is built again with Terraform, so the whole cluster is described in code.

The cluster runs locally with [kind](https://kind.sigs.k8s.io/), which runs Kubernetes inside Docker.

## Contents

- [Key terms](#key-terms)
- [Project files](#project-files)
- [Part 1: Steps with kubectl](#part-1-steps-with-kubectl) (steps 1 to 12)
- [Part 2: Steps with Terraform](#part-2-steps-with-terraform) (steps 13 to 17)
- [Why more than one replica](#why-more-than-one-replica)
- [Summary](#summary)
- [Clean up](#clean-up)

## Key terms

### Kubernetes

| Term | What it is |
|---|---|
| Cluster | The environment that runs applications. It is made of one or more nodes. |
| Node | A machine in the cluster. kind runs each node as a Docker container. |
| Control plane | The node that manages the cluster. It decides which node each Pod runs on. |
| Worker | A node that runs the application Pods. In a cluster with one node, the control plane runs them instead. |
| etcd | The database on the control plane where Kubernetes stores all objects in the cluster. |
| Namespace | A group inside the cluster that keeps related objects together. The namespace used here is `workshop`. |
| Pod | The smallest unit Kubernetes runs. It holds one or more containers. Here, each web Pod holds one NGINX container. |
| Deployment | Describes which Pod to run and how many copies (replicas) should run. Kubernetes keeps that number running. |
| Service | One stable name and address in front of a group of Pods. Clients talk to the Service instead of to each Pod. |
| ServiceAccount | An identity inside the cluster, used by programs rather than people. |
| RoleBinding | Gives an identity a set of permissions in one namespace. |
| Pod Security Standards | Three built-in security levels for Pods: `privileged`, `baseline` and `restricted`. |
| NetworkPolicy | Rules for which Pods may connect to which other Pods. |

### Terraform

| Term | What it is |
|---|---|
| Terraform | A tool that creates infrastructure from code files (`.tf`). The files describe the result, and Terraform works out the steps. |
| Provider | A plugin that lets Terraform talk to a system, such as kind or Kubernetes. |
| Resource | One thing Terraform creates and keeps track of, such as a file, a cluster or a Deployment. |
| State | The file `terraform.tfstate`, where Terraform records what it has created. It compares the state with the code to decide what to change. |
| Variable | An input value, so the same code can be used with different settings. |
| Output | A value Terraform prints after `terraform apply`. |

The basic Terraform commands, used in every folder in Part 2:

| Command | What it does |
|---|---|
| `terraform init` | Downloads the providers the folder needs. Run once per folder. |
| `terraform plan` | Shows what would be added, changed or destroyed, without doing it. |
| `terraform apply` | Shows the plan again and makes the changes after you type `yes`. |
| `terraform output` | Prints the outputs again. |
| `terraform destroy` | Deletes everything the folder created. |

## Project files

```
.
├── README.md                          This document
├── Kubernetes-Basics-with-kind-EN.md  Original lab instructions
├── web.yml                            Deployment: runs NGINX Pods with the label app: web
├── service.yml                        Service: the name front-desk, pointing at Pods with app: web
├── network-policy.yml                 NetworkPolicy: only Pods with role: client may reach the web Pods
├── kind-config.yml                    Cluster layout: one control plane and two workers
├── backup-workshop.yml                Backup of the Deployment and the Service, exported from the cluster
├── etcd-snapshot.db                   Backup of the whole cluster database (etcd), not in Git
├── .gitignore                         Keeps database files, kubeconfig files and Terraform state out of Git
├── docs/screenshots/                  Terminal output from steps 1 to 6
└── terraform/
    ├── 00-basics/
    │   └── main.tf                    First exercise: creates a text file on this computer
    ├── cluster/
    │   ├── main.tf                    The kind cluster: one control plane and the workers
    │   ├── variables.tf               worker_count: how many workers (1 to 3)
    │   ├── outputs.tf                 Cluster name, API address and kubeconfig path
    │   └── kubeconfig                 Connection file for the cluster, created by Terraform, not in Git
    └── app/
        ├── main.tf                    Namespace, Deployment and Service (same as web.yml and service.yml)
        ├── security.tf                ServiceAccount, RoleBinding and NetworkPolicy
        ├── variables.tf               replicas, image and pod_security_level
        ├── terraform.tfvars           The values used in this lab
        └── outputs.tf                 Prints replicas and image
```

Each Terraform folder also gets a `.terraform/` folder (downloaded providers) and a `.terraform.lock.hcl` file (the exact provider versions). The lock file is in Git, the `.terraform/` folder is not.

### Kubernetes files (Part 1)

#### `web.yml`

Creates a Deployment named `web` in the `workshop` namespace. It has these important parts:

- `replicas` is the number of Pods to run. It is currently `2`.
- `template` is the blueprint for each Pod: the container image (`nginx:stable-alpine`) and the label `app: web`.
- `selector` tells the Deployment which Pods it owns. It matches the label in the template.
- `resources.limits` is the most CPU (`250m`, a quarter of a core) and memory (`128Mi`) each container may use.
- `securityContext` sets `allowPrivilegeEscalation: false`, so a process cannot gain more privileges than the one that started it.

#### `service.yml`

Creates a Service named `front-desk` in the `workshop` namespace. Its `selector` matches Pods with the label `app: web`. `port` is the port clients connect to, and `targetPort` is the port NGINX listens on inside the Pod. Both are 80.

#### `network-policy.yml`

Creates a NetworkPolicy named `web-allow-clients` in the `workshop` namespace. `podSelector` picks the Pods to protect (`app: web`). The `ingress` rule allows traffic from Pods with the label `role: client`, on port 80 only. Connections from all other Pods are blocked.

#### `kind-config.yml`

Tells kind to create three nodes: one `control-plane` and two `worker` nodes. Without this file, kind creates a single node. The diagram in the file shows an earlier cluster named `kind`, so its node and Pod names differ from those in step 7.

### Terraform files (Part 2)

#### `terraform/cluster/main.tf`

Creates a kind cluster named `lab` with the community provider `tehcyx/kind`. It builds the same layout as `kind-config.yml`:

- `node_image` is `kindest/node:v1.37.0`, the same Kubernetes version as in Part 1.
- `wait_for_ready = true` makes Terraform wait until all nodes are ready.
- `kubeconfig_path` saves the connection file as `terraform/cluster/kubeconfig`.
- One `control-plane` node, and one `worker` node for each number in `var.worker_count`. A `dynamic "node"` block repeats the worker part that many times.

#### `terraform/app/main.tf`

Connects to the cluster through `../cluster/kubeconfig` and creates three resources:

| Resource | Same as |
|---|---|
| `kubernetes_namespace_v1.workshop` | `kubectl create namespace workshop`, plus the Pod Security labels from step 11 |
| `kubernetes_deployment_v1.web` | `web.yml`, with the same limits and `allow_privilege_escalation = false` |
| `kubernetes_service_v1.front_desk` | `service.yml` |

The label `app = "web"` is written once in `locals` and used in the Deployment selector, the Pod template and the Service. The Deployment and the Service refer to the namespace resource, so Terraform creates the namespace first.

#### `terraform/app/security.tf`

The access rules from steps 10 and 12, written for Terraform:

- `kubernetes_service_account_v1.viewer`: the `viewer` account.
- `kubernetes_role_binding_v1.viewer`: gives `viewer` the built-in `view` role in `workshop`.
- `kubernetes_network_policy_v1.web_allow_clients`: only Pods with `role = "client"` may reach the web Pods, on port 80.

#### Variables and `terraform.tfvars`

| Variable | Folder | Default | Allowed values | Used for |
|---|---|---|---|---|
| `worker_count` | `cluster` | `2` | 1 to 3 | Number of worker nodes |
| `replicas` | `app` | `2` | 1 to 5 | Number of web Pods |
| `image` | `app` | `nginx:stable-alpine` | Any image | Container image |
| `pod_security_level` | `app` | `baseline` | `privileged`, `baseline`, `restricted` | The `enforce` label on the namespace |

`terraform.tfvars` sets the values for this lab: `replicas = 3` and `image = "nginx:stable-alpine"`. Terraform reads this file automatically, so settings are changed there instead of in `main.tf`. A value outside the allowed range stops `terraform plan` with the `error_message` from the variable.

---

## Part 1: Steps with kubectl

### 1. Cluster created

```sh
lab_cluster="first-k8s-$(date +%s)"
export KUBECONFIG="$(mktemp -d)/kubeconfig"
kind create cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG" --wait 3m
kubectl get nodes
docker ps
```

The cluster name ends with the current time in seconds, which makes it unique (`first-k8s-1797238479`). A temporary kubeconfig file kept the normal kubectl settings untouched.

`kubectl get nodes` showed one node with the status `Ready`. `docker ps` showed a container with the same name, because the node is a Docker container. kubectl reaches the Kubernetes API inside it through the port mapping `127.0.0.1:35421->6443/tcp`.

![One node, which is also a Docker container](docs/screenshots/02-node.png)

### 2. One Pod run directly

```sh
kubectl create namespace workshop
kubectl -n workshop run first-pod --image=nginx:stable-alpine --restart=Never
kubectl -n workshop wait --for=condition=Ready pod/first-pod --timeout=2m
kubectl -n workshop get pods -o wide
kubectl -n workshop exec first-pod -- wget -qO- http://localhost/
```

`get pods -o wide` showed the Pod, its IP address inside the cluster and its node. `READY 1/1` means one container out of one was ready. `wget` ran inside the Pod and got the NGINX welcome page.

![The first Pod, the node container and the NGINX page](docs/screenshots/01-first-pod.png)

The Pod was then deleted:

```sh
kubectl -n workshop delete pod first-pod
kubectl -n workshop get pods
```

No Pods were left. The Pod was created directly, so nothing was there to replace it.

### 3. Web server run with a Deployment

`web.yml` was applied with `replicas: 1`:

```sh
kubectl apply -f web.yml
kubectl -n workshop rollout status deployment/web --timeout=2m
kubectl -n workshop get deployments,pods
```

The result was one Deployment (`web`, `1/1`) and one Pod. The Pod name `web-674694f4f5-h4csv` has three parts: the Deployment name, a hash of the Pod template, and a random ending.

![The Deployment with one Pod](docs/screenshots/03-deployment-1-replica.png)

### 4. Scaled to two copies

Only `replicas: 1` was changed to `replicas: 2` in `web.yml`, and the same three commands were run again.

The old Pod `...h4csv` kept running, and Kubernetes added the new Pod `...g6jz6`. Both share the hash `674694f4f5` because they come from the same template.

![The Deployment with two Pods](docs/screenshots/04-deployment-2-replicas.png)

### 5. Service added

```sh
kubectl apply -f service.yml
kubectl -n workshop get services
kubectl -n workshop get pods --show-labels
kubectl -n workshop exec deployment/web -- wget -qO- http://front-desk/
```

The Service got the type `ClusterIP` and no external IP, so it can only be reached from inside the cluster. It finds its Pods by their label, `app=web`.

The last command ran `wget` inside one of the web Pods, using the Service name instead of an IP address. The reply was the same welcome page.

![The Service, the Pod labels and the page through the Service](docs/screenshots/05-service.png)

### 6. Scaled to three copies

`replicas: 2` was changed to `replicas: 3` in `web.yml`:

```sh
kubectl apply -f web.yml
kubectl -n workshop get services
kubectl -n workshop get pods --show-labels
```

The Deployment created a third Pod, `...gjf6v`, with the same label. The Service kept its name and address and started sending traffic to the new Pod without any change.

![The Service unchanged and three Pods with the label app=web](docs/screenshots/06-deployment-3-replicas.png)

> **Note:** A Service never creates Pods. The Deployment creates them, and the Service only sends traffic to them.

### 7. New cluster with three nodes

A new cluster was created from `kind-config.yml`, and the same two files were applied to it. `replicas` in `web.yml` was now `2`.

```sh
lab_cluster="first-k8s-$(date +%s)"
kind create cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG" --config kind-config.yml --wait 3m
kubectl get nodes
kubectl create namespace workshop
kubectl apply -f web.yml -f service.yml
kubectl -n workshop get pods -o wide
```

In a new terminal, `KUBECONFIG` must first be set as in step 1.

The cluster was named `first-k8s-1797408074`. It had one control plane and two workers. The two Pods were placed on different workers:

```
NAME                   READY   STATUS    IP           NODE
web-674694f4f5-4r8tj   1/1     Running   10.244.1.2   first-k8s-1797408074-worker
web-674694f4f5-vzxrs   1/1     Running   10.244.2.2   first-k8s-1797408074-worker2
```

Neither of them ran on the control plane, which does not accept application Pods when the cluster has workers. `web.yml` and `service.yml` do not mention nodes, so the same files work on a cluster with one node or several.

### 8. Two backups taken

**The objects in the namespace.** The Deployment and the Service were exported to a YAML file:

```sh
kubectl -n workshop get deployments,services -o yaml > backup-workshop.yml
```

**The whole cluster.** A snapshot of etcd was saved inside the control plane node and then copied to the project folder:

```sh
kubectl -n kube-system exec "etcd-$lab_cluster-control-plane" -- etcdctl \
  --endpoints=https://127.0.0.1:2379 \
  --cacert=/etc/kubernetes/pki/etcd/ca.crt \
  --cert=/etc/kubernetes/pki/etcd/server.crt \
  --key=/etc/kubernetes/pki/etcd/server.key \
  snapshot save /var/lib/etcd/snapshot.db
docker cp "$lab_cluster-control-plane:/var/lib/etcd/snapshot.db" ./etcd-snapshot.db
```

| Backup | Contains | Restored with |
|---|---|---|
| `backup-workshop.yml` | The Deployment and the Service in `workshop` | `kubectl apply` |
| `etcd-snapshot.db` | Every object in the cluster, in all namespaces | An etcd restore, which was not tested in this lab |

> **Warning:** An etcd snapshot includes the cluster's Secrets, which are not encrypted by default. `etcd-snapshot.db` should not be committed to Git, so `.gitignore` excludes all `.db` files.

### 9. Deployment deleted and restored

The Deployment was deleted to test the YAML backup:

```sh
kubectl -n workshop delete deployment web
kubectl -n workshop get pods -o wide
```

The answer was `No resources found in workshop namespace.` Deleting a Deployment also deletes its Pods. The Service was still there, but had no Pods to send traffic to.

The backup was then applied:

```sh
kubectl apply -f backup-workshop.yml
kubectl -n workshop get pods -o wide
```

Six seconds later, two Pods were `Running`, one on each worker. They had new names, because the backup contains the Deployment and not the Pods. The Deployment created new Pods from its template.

### 10. Read-only access added

A ServiceAccount named `viewer` was created and given the built-in role `view`, in the `workshop` namespace only:

```sh
kubectl -n workshop create serviceaccount viewer
kubectl -n workshop create rolebinding viewer-binding --clusterrole=view --serviceaccount=workshop:viewer
```

`kubectl auth can-i` checked what the account is allowed to do, without doing it:

```sh
kubectl auth can-i list pods -n workshop --as=system:serviceaccount:workshop:viewer
kubectl auth can-i delete pods -n workshop --as=system:serviceaccount:workshop:viewer
```

The answers were `yes` and `no`: the account can look at Pods but not delete them.

### 11. Pod security levels set

Two labels were added to the namespace:

```sh
kubectl label ns workshop pod-security.kubernetes.io/enforce=baseline pod-security.kubernetes.io/warn=restricted
```

- `enforce=baseline` rejects Pods that break the `baseline` level.
- `warn=restricted` shows a warning for Pods that break the stricter `restricted` level, but still allows them.

`web.yml` was then applied again. The Deployment was accepted, with a warning that listed four settings missing for `restricted`: `allowPrivilegeEscalation: false`, dropped capabilities, `runAsNonRoot: true` and a seccomp profile.

After that, `allowPrivilegeEscalation: false` and the CPU and memory limits were added to `web.yml`. The other three are still missing, so the warning will still appear.

> **Note:** The new settings have not been applied yet, so the running Pods do not have them. `kubectl apply -f web.yml` replaces the Pods one at a time.

### 12. Network access restricted

```sh
kubectl apply -f network-policy.yml
```

The first attempt failed with `unknown field "spec.ingress[0].from[0].ports"`. `ports` was placed inside the `from` list, but it belongs beside `from`.

The policy was tested with two temporary Pods. Apart from the name, only the label differs:

```sh
kubectl -n workshop run test1 --image=busybox --rm -it --restart=Never -- wget -qO- -T 3 http://front-desk
kubectl -n workshop run test2 --image=busybox --labels=role=client --rm -it --restart=Never -- wget -qO- -T 3 http://front-desk
```

| Pod | Label `role=client` | Result |
|---|---|---|
| `test1` | No | `wget: download timed out` |
| `test2` | Yes | The NGINX welcome page |

Blocked traffic gives a timeout, because the connection attempt is dropped without an answer. `--rm` deletes each test Pod when it finishes.

The backups from step 8 were taken before steps 10 to 12, so they do not include these changes.

---

## Part 2: Steps with Terraform

In Part 1, every change was a command typed by hand. In Part 2, the same cluster and app are described in `.tf` files, and Terraform creates them. The files in Git then show exactly what runs in the cluster.

The work is split into two folders, which are applied in this order:

| Order | Folder | Creates | Provider |
|---|---|---|---|
| 1 | `terraform/cluster` | The kind cluster `lab` and its kubeconfig | `tehcyx/kind` |
| 2 | `terraform/app` | Everything inside the cluster | `hashicorp/kubernetes` |

The Terraform cluster `lab` is a new cluster, separate from the clusters in Part 1. It is not created with `kind create cluster` and has no `$lab_cluster` variable.

> **Warning:** `terraform.tfstate` stores everything Terraform created, including the cluster's certificates and keys. It should not be committed to Git, so `.gitignore` excludes `*.tfstate` and `*.tfstate.*`, like the `.db` files in step 8.

### 13. Terraform basics

The first exercise in `terraform/00-basics` creates a plain text file, without any cluster. It shows the three parts of a Terraform file:

- `terraform { required_providers { ... } }` says which provider to download: `hashicorp/local`.
- `resource "local_file" "troccaman"` creates `troccaman.txt` with the text in `content`.
- `output "file_path"` prints the file path after apply.

```sh
cd terraform/00-basics
terraform init
terraform plan
terraform apply
terraform destroy
```

`plan` listed one resource to add, and `apply` created the file. When `content` is changed and `apply` is run again, Terraform replaces the file to match the code. `destroy` deleted the file, and the state is now empty.

`troccaman.txt` is created by Terraform, so `.gitignore` keeps it out of Git.

### 14. Cluster created with Terraform

```sh
cd terraform/cluster
terraform init
terraform apply
export KUBECONFIG="$(terraform output -raw kubeconfig_path)"
kubectl config current-context
kubectl get nodes
```

The context was `kind-lab`, and the cluster had one control plane and two workers:

```
NAME                STATUS   ROLES           VERSION
lab-control-plane   Ready    control-plane   v1.37.0
lab-worker          Ready    <none>          v1.37.0
lab-worker2         Ready    <none>          v1.37.0
```

The node names start with the cluster name, `lab`. `terraform output` also prints `endpoint`, the address of the Kubernetes API, such as `https://127.0.0.1:34635`.

In a new terminal, `KUBECONFIG` must be set again with the `export` line above.

### 15. Web app and Service deployed with Terraform

```sh
cd terraform/app
terraform init
terraform apply
kubectl -n workshop get deployments,services,pods -o wide
```

The provider reads `../cluster/kubeconfig`, so the commands must run from `terraform/app`, and the cluster from step 14 must exist.

Terraform created the namespace, the Deployment `web` and the Service `front-desk`. They are the same objects as in steps 3 and 5, but no `kubectl apply` was used. Unlike the running Pods in step 11, these Pods had `allowPrivilegeEscalation: false` and the CPU and memory limits from the start.

### 16. Variables added

The fixed values in `main.tf` were replaced with variables:

| In the code | Before | After |
|---|---|---|
| `cluster/main.tf` | Two separate `worker` nodes | `dynamic "node"` repeated `var.worker_count` times |
| `app/main.tf` | `replicas = 3` | `replicas = var.replicas` |
| `app/main.tf` | `image = "nginx:stable-alpine"` | `image = var.image` |

The values for this lab are in `app/terraform.tfvars`, and `app/outputs.tf` prints them after apply:

```
image = "nginx:stable-alpine"
replicas = "3"
```

The Deployment runs three Pods, spread over both workers:

```
NAME                   READY   STATUS    IP           NODE
web-5449c56ddd-8x9rj   1/1     Running   10.244.2.3   lab-worker2
web-5449c56ddd-m9n25   1/1     Running   10.244.1.2   lab-worker
web-5449c56ddd-t7ch7   1/1     Running   10.244.2.2   lab-worker2
```

> **Note:** `web.yml` still has `replicas: 2`. The Terraform setup uses `terraform.tfvars` (3) instead, and the two do not affect each other.

### 17. Access rules added with Terraform

Steps 10 to 12 were written again as code. `security.tf` was added, and the Pod Security labels and the `pod_security_level` variable were added to the namespace.

```sh
terraform plan
terraform apply
```

The result was `3 added, 1 changed`. The ServiceAccount, the RoleBinding and the NetworkPolicy were added, and the namespace was changed to get the new labels.

**Tests.** The same checks as in Part 1 gave the same results:

```sh
kubectl auth can-i list pods -n workshop --as=system:serviceaccount:workshop:viewer
kubectl auth can-i delete pods -n workshop --as=system:serviceaccount:workshop:viewer
kubectl get ns workshop --show-labels
kubectl -n workshop run bad-pod --image=nginx:stable-alpine \
  --overrides='{"spec":{"containers":[{"name":"bad-pod","image":"nginx:stable-alpine","securityContext":{"privileged":true}}]}}'
kubectl -n workshop run test1 --image=busybox --rm -it --restart=Never -- wget -qO- -T 3 http://front-desk/
kubectl -n workshop run test2 --image=busybox --labels=role=client --rm -it --restart=Never -- wget -qO- -T 3 http://front-desk/
```

| Test | Result |
|---|---|
| `viewer` may list Pods | `yes` |
| `viewer` may delete Pods | `no` |
| Namespace labels | `enforce=baseline` and `warn=restricted` |
| `bad-pod`, a privileged Pod | `Forbidden: violates PodSecurity "baseline:latest"` |
| `test1`, without `role=client` | `wget: download timed out` |
| `test2`, with `role=client` | The NGINX welcome page |

`bad-pod` is a new test. It shows that `enforce=baseline` blocks a Pod that asks for `privileged: true`.

**A renamed resource is replaced.** The policy was first named `web-allow-client`, without the final `s`. Both the Terraform name and the Kubernetes name were then changed to `web-allow-clients`, the name used in `network-policy.yml`. `terraform plan` showed `1 to add, 0 to change, 1 to destroy`. Terraform does not rename a resource: it deletes the old one and creates a new one.

**Terraform repairs manual changes.** The policy was deleted by hand:

```sh
kubectl -n workshop delete networkpolicy web-allow-clients
terraform plan
terraform apply
```

`terraform plan` found that the policy was missing and showed `1 to add`, and `apply` created it again. The code decides what should exist, so changes made with `kubectl` are undone at the next `apply`.

---

## Why more than one replica

- If one Pod stops working, the others keep answering while Kubernetes replaces it. If the Pods run on different nodes, this also helps when a node stops.
- The Service spreads requests over all matching Pods, so more copies can handle more traffic.
- When the image is updated, Kubernetes can replace the Pods a few at a time, so some copies keep running during the update.

## Summary

**Kubernetes**

- NGINX runs inside a container, and the container runs inside a Pod.
- The number of copies is changed by editing `replicas` in `web.yml` and applying the file again.
- A client in the `workshop` namespace reaches the web page through the Service name, `http://front-desk/`, however many copies are running. Since step 12, the client Pod also needs the label `role: client`.
- A deleted Deployment can be restored from a YAML backup, and it creates its Pods again.
- A RoleBinding controls what an identity may do, Pod Security labels control which Pods are accepted, and a NetworkPolicy controls which Pods may connect.

**Terraform**

- The cluster and everything in it can be created from code, with `terraform apply` in `terraform/cluster` and then in `terraform/app`.
- With Terraform, the number of copies is changed with `replicas` in `terraform.tfvars`, followed by `terraform apply`.
- `terraform plan` shows every change before it is made.
- Terraform makes the cluster match the code. Objects deleted by hand are created again, and renamed resources are replaced.

## Clean up

**Part 1 clusters.** Run in the terminal where the cluster was created, because the command uses its variables:

```sh
kind delete cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG"
```

Older clusters are deleted by name:

```sh
kind get clusters
kind delete cluster --name <cluster-name>
```

**Part 2 cluster.** Destroy the app first, because it needs the cluster's kubeconfig, and then the cluster:

```sh
cd terraform/app
terraform destroy
cd ../cluster
terraform destroy
```
