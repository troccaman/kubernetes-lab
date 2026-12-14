# Your first Kubernetes application

**Mikael’s independent lab · 45–60 minutes after setup.** Run one web server on your laptop. Then ask Kubernetes to run two copies and give them one name. At the review, use what you saw on your screen to explain which object did each job.

## 1. Get oriented

A **cluster** is the environment that runs your applications. A **node** is a machine in that cluster. For this exercise, kind creates a local cluster with one node using Docker. **kubectl** is the command you use to ask Kubernetes to create something or show you what is running.

A Kubernetes **object** is a named record you can create and inspect. Here are the four you will use. Read this table once and come back to it as you work.

| Object | What it does in this lab |
|---|---|
| Namespace | Groups your lab objects under the name `workshop`. |
| Pod | Runs a container with NGINX, a web server. A Pod can contain more than one container. Ours has one. |
| Deployment | Describes which Pods you want and how many copies should run. Kubernetes works to keep that number running. |
| Service | Gives clients one stable name for reaching the matching Pods inside the cluster. |

If a term is unfamiliar, start with the opening paragraphs of [Kubernetes objects](https://kubernetes.io/docs/concepts/overview/working-with-objects/) and [Pods](https://kubernetes.io/docs/concepts/workloads/pods/).

## 2. Run one Pod and look inside it

Start Docker and open a Bash or Zsh terminal in a new folder. You need kind and kubectl installed. Keep this terminal open through cleanup. The first two lines give the lab its own cluster name and connection details. [kind setup](https://kind.sigs.k8s.io/docs/user/quick-start/)

```sh
lab_cluster="first-k8s-$(date +%s)"
export KUBECONFIG="$(mktemp -d)/kubeconfig"
kind create cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG" --wait 3m
kubectl get nodes
kubectl create namespace workshop
kubectl -n workshop run first-pod --image=nginx:stable-alpine --restart=Never
kubectl -n workshop wait --for=condition=Ready pod/first-pod --timeout=2m
kubectl -n workshop get pods -o wide
```

Find the Pod name, its node and the `READY` column. Here `1/1` means one container is ready out of one in this Pod. Now run a command inside the Pod to ask NGINX for its page:

```sh
kubectl -n workshop exec first-pod -- wget -qO- http://localhost/
```

Look for “Welcome to nginx!” in the HTML. **Before the next command**, predict how many Pods will remain in `workshop` when you delete this one. Check:

```sh
kubectl -n workshop delete pod first-pod
kubectl -n workshop get pods
```

You created this Pod directly. Keep the result in mind for the next step. If setup blocks you for 15 minutes, bring the command and error to the review.

## 3. Ask for two copies

A **manifest** is a file describing an object. Copy the following into a file named `web.yaml`. Start by finding three things: `kind` says what you are creating, `metadata.name` names it, and `spec.replicas` says how many Pods you want. The `template` describes each Pod, including its container image and a label, `app: web`. A label is a key and value that other objects can match.

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web
  namespace: workshop
spec:
  replicas: 1
  selector:
    matchLabels:
      app: web
  template:
    metadata:
      labels:
        app: web
    spec:
      containers:
        - name: nginx
          image: nginx:stable-alpine
```

Run these commands. `apply` asks Kubernetes to make the object match the file.

```sh
kubectl apply -f web.yaml
kubectl -n workshop rollout status deployment/web --timeout=2m
kubectl -n workshop get deployments,pods
```

Now change **only** `replicas: 1` to `replicas: 2` in the file. Predict how many Deployments and how many Pods you will see. Run the same three commands again. Save the last command’s output and point to the two different Pod names. [Deployments](https://kubernetes.io/docs/concepts/workloads/controllers/deployment/)

## 4. Give the web server a stable name

Copy this into `service.yaml`. The Service is named `front-desk`. Its selector tells it which Pod label to look for. Both ports are 80 in this example.

```yaml
apiVersion: v1
kind: Service
metadata:
  name: front-desk
  namespace: workshop
spec:
  selector:
    app: web
  ports:
    - port: 80
      targetPort: 80
```

```sh
kubectl apply -f service.yaml
kubectl -n workshop get services
kubectl -n workshop get pods --show-labels
kubectl -n workshop exec deployment/web -- wget -qO- http://front-desk/
```

The last command runs a request from inside one of your web Pods. This time the client uses the Service name. Find the same NGINX welcome page. Compare the Service selector with the labels printed beside both Pods. Could you add a third copy without changing the address the client uses? Explain your prediction. [Services](https://kubernetes.io/docs/concepts/services-networking/service/)

## Bring to the review

1. The short output showing one Deployment and two Pods after you changed the file.
2. Three sentences in your own words: “NGINX runs inside …”, “To change the number of copies, I changed …”, and “A client in the same namespace can reach the web page using …”.
3. One thing you can point to in the output that makes more sense now, or one question you still have.

When you have saved your observations, remove the local lab cluster:

```sh
kind delete cluster --name "$lab_cluster" --kubeconfig "$KUBECONFIG"
```
