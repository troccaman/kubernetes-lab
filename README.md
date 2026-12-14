# Kubernetes basics with kind

The NGINX web server was run on a local Kubernetes cluster. It started as a single Pod, then ran as a Deployment with two copies, which were then placed behind a Service that gives them one shared name. Finally the Deployment was scaled to three copies.

The cluster ran locally with [kind](https://kind.sigs.k8s.io/), which runs Kubernetes inside Docker.

## Key terms

| Term | What it is |
|---|---|
| Cluster | The environment that runs applications. It is made of one or more nodes. |
| Node | A machine in the cluster. kind runs the node as a Docker container. |
| Namespace | A group inside the cluster that keeps related objects together. The namespace used here is `workshop`. |
| Pod | The smallest unit Kubernetes runs. It holds one or more containers. Here, each Pod holds one NGINX container. |
| Deployment | Describes which Pod to run and how many copies (replicas) should run. Kubernetes keeps that number running. |
| Service | One stable name and address in front of a group of Pods. Clients talk to the Service instead of to each Pod. |

## Project files

```
.
├── README.md                          This document
├── Kubernetes-Basics-with-kind-EN.md  Original lab instructions
├── web.yml                            Deployment: runs NGINX Pods with the label app: web
├── service.yml                        Service: the name front-desk, pointing at Pods with app: web
└── docs/screenshots/                  Terminal output from each step
```

### `web.yml`

Creates a Deployment named `web` in the `workshop` namespace. It has three important parts:

- `replicas` is the number of Pods to run. It is currently `3`.
- `template` is the blueprint for each Pod: the container image (`nginx:stable-alpine`) and the label `app: web`.
- `selector` tells the Deployment which Pods it owns. It matches the label in the template.

### `service.yml`

Creates a Service named `front-desk` in the `workshop` namespace. Its `selector` matches Pods with the label `app: web`. `port` is the port clients connect to, and `targetPort` is the port NGINX listens on inside the Pod. Both are 80.

## Steps

### 1. Cluster created

```sh
lab_cluster="first-k8s-$(date +%s)"
export KUBECONFIG="$(mktemp -d)/kubeconfig"
kind create cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG" --wait 3m
kubectl get nodes
docker ps
```

The cluster got a unique name based on the current time in seconds (`first-k8s-1797238479`). The connection details were kept in a temporary kubeconfig file, so the normal kubectl settings were not touched.

`kubectl get nodes` showed one node, `first-k8s-1797238479-control-plane`, with the status `Ready` and Kubernetes version `v1.37.0`. `docker ps` showed that this node is a Docker container started from the `kindest/node:v1.37.0` image, with the same name as the node. The port mapping `127.0.0.1:35421->6443/tcp` is how kubectl on the host reaches the Kubernetes API inside the container.

![One node, which is also a Docker container](docs/screenshots/02-node.png)

### 2. One Pod run directly

```sh
kubectl create namespace workshop
kubectl -n workshop run first-pod --image=nginx:stable-alpine --restart=Never
kubectl -n workshop wait --for=condition=Ready pod/first-pod --timeout=2m
kubectl -n workshop get pods -o wide
kubectl -n workshop exec first-pod -- wget -qO- http://localhost/
```

`get pods -o wide` showed the Pod, its IP address inside the cluster (`10.244.0.5`) and the node it ran on. `READY 1/1` means one container out of one was ready. The `exec` command ran `wget` inside the Pod, and the reply contained `<title>Welcome to nginx!</title>`.

![The first Pod, the node container and the NGINX page](docs/screenshots/01-first-pod.png)

The Pod was then deleted:

```sh
kubectl -n workshop delete pod first-pod
kubectl -n workshop get pods
```

No Pods were left. The Pod was created directly, so nothing in the cluster was watching it, and nothing started a new one.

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

`kubectl apply` answered `configured`, because the file had changed. There was still one Deployment, now with `2/2` ready, and two Pods. The old Pod `...h4csv` (5m22s) kept running, and Kubernetes added the new Pod `...g6jz6` (13s). Both share the hash `674694f4f5` because they come from the same template.

![The Deployment with two Pods](docs/screenshots/04-deployment-2-replicas.png)

### 5. Service added

```sh
kubectl apply -f service.yml
kubectl -n workshop get services
kubectl -n workshop get pods --show-labels
kubectl -n workshop exec deployment/web -- wget -qO- http://front-desk/
```

The Service `front-desk` got the type `ClusterIP` and the address `10.96.69.191`. `EXTERNAL-IP` was `<none>`, so the Service can only be reached from inside the cluster. The `LABELS` column showed `app=web` on both Pods, the same label as the Service selector. That match is how the Service finds its Pods.

The last command ran `wget` from inside one of the web Pods, using the Service name instead of an IP address. The reply was the same NGINX welcome page.

![The Service, the Pod labels and the page through the Service](docs/screenshots/05-service.png)

### 6. Scaled to three copies

`replicas: 2` was changed to `replicas: 3` in `web.yml`:

```sh
kubectl apply -f web.yml
kubectl -n workshop get services
kubectl -n workshop get pods --show-labels
```

`kubectl apply` answered `configured`. The Deployment created a third Pod, `...gjf6v` (2m48s), from the same template, so it also got the hash `674694f4f5` and the label `app=web`. The Service was unchanged: same name `front-desk`, same address `10.96.69.191`. The Service does not keep a list of Pod names. It selects Pods by label, so the new Pod started receiving traffic without any change to the Service, and clients kept using `http://front-desk/`.

![The Service unchanged and three Pods with the label app=web](docs/screenshots/06-deployment-3-replicas.png)

> **Note:** Applying `service.yml` again does not add a Pod. Kubernetes answers `service/front-desk unchanged`, because the file is the same as before. A Service never creates Pods. The Deployment creates them, and the Service only sends traffic to them.

## Why more than one replica

A replica is one copy of the same Pod. More than one copy has these benefits:

- If one Pod crashes, or the node it runs on stops, the other Pods keep answering while Kubernetes starts a new one.
- The Service spreads requests over all matching Pods, so more copies can handle more traffic.
- When the image is updated, Kubernetes can replace the Pods a few at a time, so some copies keep running during the update.
- The Deployment always works toward the number in `replicas`. If a Pod disappears, a new one is created. The Pod from step 2 had no Deployment, which is why nothing replaced it.

## Summary

- NGINX runs inside a container, and the container runs inside a Pod.
- The number of copies is changed by editing `replicas` in `web.yml` and applying the file again.
- A client in the `workshop` namespace reaches the web page through the Service name, `http://front-desk/`, however many copies are running.

## Clean up

The cluster is deleted with the command below, run in the same terminal as step 1 because it uses the `lab_cluster` and `KUBECONFIG` variables:

```sh
kind delete cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG"
```
