# Kubernetes basics with kind

This lab runs the NGINX web server on a local Kubernetes cluster. It starts with a single Pod and adds a Deployment, a Service, a cluster with three nodes, backups and access rules.

The cluster runs locally with [kind](https://kind.sigs.k8s.io/), which runs Kubernetes inside Docker.

## Key terms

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
├── .gitignore                         Keeps database files and kubeconfig files out of Git
└── docs/screenshots/                  Terminal output from steps 1 to 6
```

### `web.yml`

Creates a Deployment named `web` in the `workshop` namespace. It has these important parts:

- `replicas` is the number of Pods to run. It is currently `2`.
- `template` is the blueprint for each Pod: the container image (`nginx:stable-alpine`) and the label `app: web`.
- `selector` tells the Deployment which Pods it owns. It matches the label in the template.
- `resources.limits` is the most CPU (`250m`, a quarter of a core) and memory (`128Mi`) each container may use.
- `securityContext` sets `allowPrivilegeEscalation: false`, so a process cannot gain more privileges than the one that started it.

### `service.yml`

Creates a Service named `front-desk` in the `workshop` namespace. Its `selector` matches Pods with the label `app: web`. `port` is the port clients connect to, and `targetPort` is the port NGINX listens on inside the Pod. Both are 80.

### `network-policy.yml`

Creates a NetworkPolicy named `web-allow-clients` in the `workshop` namespace. `podSelector` picks the Pods to protect (`app: web`). The `ingress` rule allows traffic from Pods with the label `role: client`, on port 80 only. Connections from all other Pods are blocked.

### `kind-config.yml`

Tells kind to create three nodes: one `control-plane` and two `worker` nodes. Without this file, kind creates a single node. The diagram in the file shows an earlier cluster named `kind`, so its node and Pod names differ from those in step 7.

## Steps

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

## Why more than one replica

- If one Pod stops working, the others keep answering while Kubernetes replaces it. If the Pods run on different nodes, this also helps when a node stops.
- The Service spreads requests over all matching Pods, so more copies can handle more traffic.
- When the image is updated, Kubernetes can replace the Pods a few at a time, so some copies keep running during the update.

## Summary

- NGINX runs inside a container, and the container runs inside a Pod.
- The number of copies is changed by editing `replicas` in `web.yml` and applying the file again.
- A client in the `workshop` namespace reaches the web page through the Service name, `http://front-desk/`, however many copies are running. Since step 12, the client Pod also needs the label `role: client`.
- A deleted Deployment can be restored from a YAML backup, and it creates its Pods again.
- A RoleBinding controls what an identity may do, Pod Security labels control which Pods are accepted, and a NetworkPolicy controls which Pods may connect.

## Clean up

Run in the terminal where the cluster was created, because the command uses its variables:

```sh
kind delete cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG"
```

Older clusters are deleted by name:

```sh
kind get clusters
kind delete cluster --name <cluster-name>
```
