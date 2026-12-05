# Projeto K8s Deploy – React + Flask + PostgreSQL no Kubernetes

## 👥 Integrantes da equipe

| Nome | Matrícula |
|------|-----------|
| João Victor Coelho Trigueiro | 20241380013 |

## 🎥 Vídeo de apresentação

▶️ **[Assista ao vídeo do grupo apresentando o projeto](COLE_AQUI_O_LINK_DO_VIDEO)**

## 🎯 Objetivo do projeto

Fazer o deploy completo de uma aplicação fullstack (frontend **React**, backend **Flask** e banco **PostgreSQL**) em um cluster **Kubernetes (Kind)**, garantindo:

- **Alta disponibilidade:** frontend e backend com 2 réplicas cada;
- **Configuração externa:** variáveis via **ConfigMap** e credenciais via **Secret**;
- **Persistência:** dados do PostgreSQL em um **PersistentVolumeClaim**;
- **Acesso externo:** **NGINX Ingress Controller** com as rotas `/` (frontend) e `/api` (backend).

A aplicação é um mural de mensagens: o frontend lista e cadastra mensagens chamando a API REST (`GET` e `POST /api/mensagens`), que as grava no PostgreSQL.

## 🏗️ Arquitetura

```
                     Navegador (http://localhost)
                                 │
                    ┌────────────▼────────────┐
                    │  NGINX Ingress Controller│  (namespace ingress-nginx)
                    └─────┬──────────────┬─────┘
                  /       │              │  /api
          ┌───────────────▼───┐   ┌──────▼──────────────┐
          │ Service frontend  │   │ Service backend      │  ClusterIP
          │ (ClusterIP :80)   │   │ (ClusterIP :5000)    │
          └───────┬───────────┘   └──────┬───────────────┘
           ┌──────┴──────┐         ┌─────┴──────┐
           │ Pod │ Pod   │         │ Pod │ Pod  │   ◄── ConfigMap backend-config
           │ React/nginx │         │ Flask      │   ◄── Secret backend-db-secret
           └─────────────┘         └─────┬──────┘
        ───────── namespace: app ────────┼──────────────────────────────
                                         │ postgres.database.svc.cluster.local:5432
                                 ┌───────▼──────────┐
                                 │ Service postgres │  ClusterIP
                                 └───────┬──────────┘
                                 ┌───────▼──────────┐   ◄── Secret postgres-secret
                                 │ StatefulSet      │
                                 │ postgres-0       │
                                 └───────┬──────────┘
                                 ┌───────▼──────────┐
                                 │ PVC postgres-pvc │  (1Gi, StorageClass standard)
                                 └──────────────────┘
        ───────── namespace: database ──────────────────────────────────
```

| Recurso | Implementação |
|---|---|
| Frontend React | `Deployment` com 2 réplicas + `Service` ClusterIP (namespace `app`) |
| Backend Flask | `Deployment` com 2 réplicas + `Service` ClusterIP (namespace `app`) |
| Banco PostgreSQL | `StatefulSet` + `Service` ClusterIP + `PVC` (namespace `database`) |
| Configuração | `ConfigMap` `backend-config`: `DB_HOST`, `DB_PORT`, `DB_NAME`, `API_HOST`, `API_PORT` |
| Credenciais | `Secret` `backend-db-secret` (`DB_USER`, `DB_PASSWORD`) e `postgres-secret` (`POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`) |
| Acesso externo | `Ingress` com `ingressClassName: nginx`: `/` → frontend, `/api` → backend |
| Bônus | `readinessProbe` e `livenessProbe` em todos os containers, `resources` (requests/limits), rolling update sem indisponibilidade |

> Como o banco fica em outro namespace, o backend o acessa pelo nome completo do Service: `postgres.database.svc.cluster.local`. Secrets só valem dentro do próprio namespace, por isso há um Secret para o banco (`database`) e outro para o backend (`app`).

## 📁 Estrutura do repositório

```
projeto-k8s-deploy/
├── README.md
├── namespace.yaml            # Namespaces app e database
├── kind-config.yaml          # Cluster Kind com portas 80/443 mapeadas
├── deploy.sh                 # Script que faz todo o deploy
├── frontend/
│   └── deployment.yaml       # Deployment + Service do React
├── backend/
│   ├── deployment.yaml       # Deployment + Service do Flask
│   └── configmap.yaml        # ConfigMap com variáveis de ambiente
├── database/
│   ├── statefulset.yaml      # StatefulSet + Service do PostgreSQL
│   ├── pvc.yaml              # PVC para volume persistente
│   └── secret.yaml           # Secrets com credenciais
└── ingress/
    └── ingress.yaml          # Regras de Ingress para acesso externo
```

O código-fonte da aplicação (React, Flask e Dockerfiles) é o do repositório do professor: [pedrofilhojp/kube-students-projects](https://github.com/pedrofilhojp/kube-students-projects) (pasta `Projeto01`).

## ✅ Pré-requisitos

- [Docker](https://docs.docker.com/get-docker/)
- [Kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation)
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- Conta no [Docker Hub](https://hub.docker.com/) (repositórios públicos)

## 🐳 1. Gerar e publicar as imagens no Docker Hub

As imagens públicas do projeto são:

- `joaovictorct/backend:latest`
- `joaovictorct/frontend:latest`

Antes do build, o `frontend/.env` deve ficar com `VITE_API_URL=` (vazio): assim o navegador chama `/api/...` no mesmo domínio e o Ingress encaminha para o backend. Como o Vite grava esse valor no build, qualquer mudança no `.env` exige gerar a imagem de novo.

```bash
git clone https://github.com/pedrofilhojp/kube-students-projects.git
cd kube-students-projects/Projeto01

# URL da API vazia (mesmo domínio, via Ingress)
echo "VITE_API_URL=" > frontend/.env

docker login
docker build -t joaovictorct/backend:latest  backend
docker build -t joaovictorct/frontend:latest frontend
docker push joaovictorct/backend:latest
docker push joaovictorct/frontend:latest
```

## 🚀 2. Aplicar no Kubernetes

### Opção A – script automático

```bash
chmod +x deploy.sh
./deploy.sh
```

### Opção B – passo a passo com `kubectl apply`

```bash
# 1) Criar o cluster Kind com as portas 80/443 expostas
kind create cluster --config kind-config.yaml

# 2) Instalar o NGINX Ingress Controller (cria a IngressClass "nginx")
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/main/deploy/static/provider/kind/deploy.yaml
kubectl wait --namespace ingress-nginx --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller --timeout=180s

# 3) Namespaces
kubectl apply -f namespace.yaml

# 4) Banco de dados (Secret, PVC, StatefulSet e Service)
kubectl apply -f database/
kubectl rollout status statefulset/postgres -n database

# 5) Backend (ConfigMap, Deployment e Service)
kubectl apply -f backend/

# 6) Frontend (Deployment e Service)
kubectl apply -f frontend/

# 7) Ingress
kubectl apply -f ingress/
```

## 🌐 3. Endereço de acesso

| URL | Destino |
|---|---|
| **http://localhost/** | Frontend React |
| **http://localhost/api/mensagens** | API Flask (GET lista / POST cria mensagem) |
| **http://localhost/api/health** | Health check do backend + banco |

Teste rápido pela linha de comando:

```bash
curl http://localhost/api/health
curl -X POST http://localhost/api/mensagens \
     -H "Content-Type: application/json" -d '{"texto":"Olá, Kubernetes!"}'
curl http://localhost/api/mensagens
```

## 🔍 4. Verificações

```bash
# Pods, services e réplicas
kubectl get all -n app
kubectl get all -n database

# ConfigMap e Secrets
kubectl describe configmap backend-config -n app
kubectl get secret backend-db-secret -n app -o yaml

# Volume persistente
kubectl get pvc -n database
kubectl get pv

# Ingress
kubectl get ingress -n app
```

### Alta disponibilidade

```bash
kubectl delete pod -n app -l app=backend --wait=false
kubectl get pods -n app -w     # o Deployment recria os pods; a aplicação continua respondendo
```

### Persistência dos dados

```bash
# Apagar o pod do banco: o StatefulSet o recria e as mensagens continuam lá
kubectl delete pod postgres-0 -n database
curl http://localhost/api/mensagens

# Reiniciar o cluster inteiro (o nó do Kind é um container Docker)
docker restart projeto-k8s-control-plane
curl http://localhost/api/mensagens   # mensagens preservadas
```

> Os dados ficam no volume criado pela PVC dentro do nó do Kind. Eles sobrevivem a reinícios de pods e do cluster; só são perdidos se o cluster for apagado com `kind delete cluster`.

### Testar componentes isoladamente

```bash
kubectl port-forward -n app svc/backend 5000:5000    # http://localhost:5000/api/health
kubectl port-forward -n app svc/frontend 8080:80     # http://localhost:8080
```

## 🧪 Teste local com Docker Compose (opcional)

Na pasta `Projeto01` do repositório do professor, com `VITE_API_URL=http://localhost:5000` no `frontend/.env`:

```bash
docker compose up --build
# frontend: http://localhost:3000  |  backend: http://localhost:5000
```

## 🧹 Remover tudo

```bash
kind delete cluster --name projeto-k8s
```
