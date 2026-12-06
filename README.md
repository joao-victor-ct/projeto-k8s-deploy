# Projeto K8s Deploy – React + Flask + PostgreSQL no Kubernetes

## 👥 Integrantes da equipe

| Nome | Matrícula |
|------|-----------|
| João Victor Coelho Trigueiro | 20241380013 |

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
| Acesso externo | `Ingress` com `ingressClassName: nginx`: `/` → frontend, `/api` → backend, em HTTP e HTTPS |
| Bônus | **TLS** no Ingress (`https://localhost`, Secret `app-tls`), `readinessProbe` e `livenessProbe` em todos os containers, `resources` (requests/limits), rolling update sem indisponibilidade |

> Como o banco fica em outro namespace, o backend o acessa pelo nome completo do Service: `postgres.database.svc.cluster.local`. Secrets só valem dentro do próprio namespace, por isso há um Secret para o banco (`database`) e outro para o backend (`app`).

## 📁 Estrutura do repositório

```
projeto-k8s-deploy/
├── README.md
├── namespace.yaml            # Namespaces app e database
├── kind-config.yaml          # Cluster Kind com portas 80/443 mapeadas
├── deploy.sh                 # Script que faz todo o deploy (Linux/macOS/WSL/Git Bash)
├── deploy.ps1                # Mesmo script para Windows PowerShell
├── .gitattributes            # Garante finais de linha LF no deploy.sh
├── .github/workflows/
│   └── docker-images.yml     # GitHub Actions: build e push das imagens no Docker Hub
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
    ├── ingress.yaml          # Regras de Ingress para acesso externo (HTTP e HTTPS)
    └── tls-secret.yaml       # Secret TLS com certificado autoassinado para https://localhost
```

O código-fonte da aplicação (React, Flask e Dockerfiles) é o do repositório do professor: [pedrofilhojp/kube-students-projects](https://github.com/pedrofilhojp/kube-students-projects) (pasta `Projeto01`).

## ✅ Pré-requisitos

| Ferramenta | Versão testada | Observação |
|---|---|---|
| [Docker](https://docs.docker.com/get-docker/) (Docker Desktop no Windows/macOS) | 29.x | Precisa estar **em execução** antes de qualquer comando |
| [Kind](https://kind.sigs.k8s.io/docs/user/quick-start/#installation) | v0.33 | Windows: `winget install Kubernetes.kind` |
| [kubectl](https://kubernetes.io/docs/tasks/tools/) | v1.36 | Já vem com o Docker Desktop |
| `git` e `curl` | — | Para clonar o código e testar a API |
| Conta no [Docker Hub](https://hub.docker.com/) | — | Só para **publicar** imagens (passo 1); para rodar o projeto não é necessária |

Também é preciso:

- **Portas 80 e 443 livres** no host (o Kind as mapeia para o Ingress). Pare IIS, Apache, outro cluster Kind etc. que as estejam usando.
- Cerca de **4 GB de RAM** disponíveis para o Docker.
- **Windows:** use o **Git Bash** (ou WSL) para rodar o `deploy.sh` e os comandos `bash` deste README, ou use o `deploy.ps1` e os blocos marcados como *PowerShell*.

## 🐳 1. Gerar e publicar as imagens no Docker Hub

As imagens públicas do projeto são:

- `joaovictorct/backend:latest`
- `joaovictorct/frontend:latest`

> **Este passo é opcional para rodar o projeto:** as imagens acima já estão publicadas e os manifests as baixam direto do Docker Hub. Ele só é necessário para gerar novas versões. O `docker push` exige estar logado como `joaovictorct`; com outra conta, troque `joaovictorct` pelo seu usuário aqui **e** no campo `image:` de `backend/deployment.yaml` e `frontend/deployment.yaml`. Alternativa: rodar o workflow *Publicar imagens no Docker Hub* (aba **Actions** do GitHub), que exige os secrets `DOCKERHUB_USERNAME` e `DOCKERHUB_TOKEN` no repositório.

Antes do build, o `frontend/.env` deve ficar com `VITE_API_URL=` (vazio): assim o navegador chama `/api/...` no mesmo domínio e o Ingress encaminha para o backend. Como o Vite grava esse valor no build, qualquer mudança no `.env` exige gerar a imagem de novo.

Linux, macOS, WSL ou Git Bash:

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

Windows PowerShell:

```powershell
git clone https://github.com/pedrofilhojp/kube-students-projects.git
cd kube-students-projects\Projeto01

# URL da API vazia (mesmo domínio, via Ingress)
Set-Content -Path frontend\.env -Value "VITE_API_URL=" -Encoding ascii

docker login
docker build -t joaovictorct/backend:latest  backend
docker build -t joaovictorct/frontend:latest frontend
docker push joaovictorct/backend:latest
docker push joaovictorct/frontend:latest
```

> No PowerShell **não use** `echo "VITE_API_URL=" > frontend/.env`: o PowerShell grava o arquivo em UTF-16, o Vite não o lê e o frontend passa a chamar `localhost:5000`, quebrando a API no cluster. Para conferir a imagem gerada: `docker run --rm joaovictorct/frontend:latest grep -rl "localhost:5000" /usr/share/nginx/html` não deve mostrar nada.

## 🚀 2. Aplicar no Kubernetes

Clone este repositório **fora** da pasta `kube-students-projects` (por exemplo, na pasta onde você estava antes do passo 1). Todos os comandos abaixo são executados **na raiz deste repositório**:

```bash
git clone https://github.com/joao-victor-ct/projeto-k8s-deploy.git
cd projeto-k8s-deploy
```

O deploy completo leva cerca de **3 minutos** na primeira vez (download das imagens).

### Opção A – script automático

Linux, macOS, WSL ou Git Bash:

```bash
chmod +x deploy.sh
./deploy.sh
```

Windows PowerShell (o `-ExecutionPolicy Bypass` evita o bloqueio padrão de scripts do Windows):

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy.ps1
```

### Opção B – passo a passo com `kubectl apply`

```bash
# 1) Criar o cluster Kind com as portas 80/443 expostas
kind create cluster --config kind-config.yaml

# 2) Instalar o NGINX Ingress Controller (cria a IngressClass "nginx")
#    Versão fixada: o projeto ingress-nginx foi arquivado em 2026, então não use a branch "main"
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.15.1/deploy/static/provider/kind/deploy.yaml
kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s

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

# 8) Aguardar os pods ficarem prontos antes de acessar
kubectl rollout status deployment/backend -n app --timeout=180s
kubectl rollout status deployment/frontend -n app --timeout=180s
```

## 🌐 3. Endereço de acesso

| URL | Destino |
|---|---|
| **http://localhost/** | Frontend React |
| **http://localhost/api/mensagens** | API Flask (GET lista / POST cria mensagem) |
| **http://localhost/api/health** | Health check do backend + banco |

> Nos testes pela linha de comando usamos `127.0.0.1` em vez de `localhost`. No Windows, `localhost` às vezes resolve para IPv6 (`::1`) e o Docker Desktop derruba a conexão (`Connection was reset`). No navegador `http://localhost` funciona normalmente.

Teste rápido pela linha de comando (Linux, macOS, WSL ou Git Bash):

```bash
curl http://127.0.0.1/api/health
curl -X POST http://127.0.0.1/api/mensagens \
     -H "Content-Type: application/json" -d '{"texto":"Ola, Kubernetes!"}'
curl http://127.0.0.1/api/mensagens
```

Windows PowerShell (lá `curl` é um apelido do `Invoke-WebRequest` e os comandos acima não funcionam):

```powershell
Invoke-RestMethod http://127.0.0.1/api/health
Invoke-RestMethod -Method Post -Uri http://127.0.0.1/api/mensagens -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes('{"texto":"Olá, Kubernetes!"}'))
Invoke-RestMethod http://127.0.0.1/api/mensagens
```

> No Git Bash do Windows o `curl` converte acentos para a codificação do Windows e a API responde `400 O campo 'texto' é obrigatório`; por isso o exemplo em bash usa texto sem acento.

### HTTPS (TLS)

O Ingress também atende em **https://localhost/** e **https://localhost/api/...**, com o certificado do Secret `app-tls` (`ingress/tls-secret.yaml`), aplicado junto com o `kubectl apply -f ingress/`. O certificado é **autoassinado**: o navegador mostra o aviso de conexão não segura; clique em *Avançado* → *Continuar para localhost*. O HTTP continua funcionando normalmente. Para ver o certificado no navegador, clique no ícone ao lado do endereço → *Certificado*: ele deve mostrar `CN=localhost` e `O=projeto-k8s-deploy`.

Linux, macOS, WSL ou Git Bash (`-k` aceita o certificado autoassinado; `-4` força IPv4):

```bash
curl -4 -k https://localhost/api/health
curl -4 -k https://localhost/api/mensagens
kubectl get secret app-tls -n app
kubectl describe ingress app-ingress -n app        # seção TLS: app-tls terminates localhost
```

Windows PowerShell (use `curl.exe`, que vem no Windows 10/11; o `--ssl-no-revoke` é necessário porque o Windows tenta checar a revogação do certificado autoassinado e derruba a conexão):

```powershell
curl.exe -4 -k --ssl-no-revoke https://localhost/api/health
curl.exe -4 -k --ssl-no-revoke https://localhost/api/mensagens
kubectl get secret app-tls -n app
kubectl describe ingress app-ingress -n app
```

> O certificado vale para o nome `localhost`. Acessando por `https://127.0.0.1` ou pelo IP da máquina, o Ingress usa o certificado padrão dele (*Kubernetes Ingress Controller Fake Certificate*); pelo HTTP qualquer endereço funciona.

## 🔍 4. Verificações

Os comandos `kubectl` abaixo funcionam iguais no bash e no PowerShell:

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

# Ingress (portas 80 e 443)
kubectl get ingress -n app
```

### Alta disponibilidade

Apaga **um** pod do backend: o outro continua atendendo e o Deployment recria o apagado. Depois, um rolling update sem indisponibilidade (`maxUnavailable: 0`).

Linux, macOS, WSL ou Git Bash:

```bash
POD=$(kubectl get pods -n app -l app=backend -o jsonpath='{.items[0].metadata.name}')
kubectl delete pod -n app $POD --wait=false
curl http://127.0.0.1/api/health                 # continua respondendo {"status":"ok"}
kubectl get pods -n app -l app=backend           # um pod novo sendo criado no lugar do apagado

kubectl rollout restart deployment/backend -n app
kubectl rollout status deployment/backend -n app
```

Windows PowerShell:

```powershell
$pod = kubectl get pods -n app -l app=backend -o jsonpath='{.items[0].metadata.name}'
kubectl delete pod -n app $pod --wait=false
Invoke-RestMethod http://127.0.0.1/api/health
kubectl get pods -n app -l app=backend

kubectl rollout restart deployment/backend -n app
kubectl rollout status deployment/backend -n app
```

> Não use `kubectl delete pod -n app -l app=backend`: ele apaga **as duas** réplicas ao mesmo tempo e a API fica fora (502/503) por ~10 s até os novos pods ficarem prontos.

### Persistência dos dados

Cria uma mensagem, apaga o pod do banco (o StatefulSet o recria) e depois reinicia o cluster inteiro (o nó do Kind é um container Docker). A mensagem deve continuar na lista nas duas vezes.

Linux, macOS, WSL ou Git Bash:

```bash
curl -X POST http://127.0.0.1/api/mensagens \
     -H "Content-Type: application/json" -d '{"texto":"Teste de persistencia"}'

kubectl delete pod postgres-0 -n database
kubectl wait pod/postgres-0 -n database --for=condition=ready --timeout=120s
curl http://127.0.0.1/api/mensagens

docker restart projeto-k8s-control-plane
sleep 60                                          # o cluster leva cerca de 1 minuto para voltar
kubectl wait pod/postgres-0 -n database --for=condition=ready --timeout=180s
kubectl rollout status deployment/backend -n app --timeout=180s
curl http://127.0.0.1/api/mensagens               # mensagem preservada
```

Windows PowerShell:

```powershell
Invoke-RestMethod -Method Post -Uri http://127.0.0.1/api/mensagens -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes('{"texto":"Teste de persistência"}'))

kubectl delete pod postgres-0 -n database
kubectl wait pod/postgres-0 -n database --for=condition=ready --timeout=120s
Invoke-RestMethod http://127.0.0.1/api/mensagens

docker restart projeto-k8s-control-plane
Start-Sleep -Seconds 60
kubectl wait pod/postgres-0 -n database --for=condition=ready --timeout=180s
kubectl rollout status deployment/backend -n app --timeout=180s
Invoke-RestMethod http://127.0.0.1/api/mensagens
```

> Enquanto o `postgres-0` está sendo recriado (alguns segundos), a API responde `500`; por isso o `kubectl wait` antes de consultar.

> Os dados ficam no volume criado pela PVC dentro do nó do Kind. Eles sobrevivem a reinícios de pods e do cluster; só são perdidos se o cluster for apagado com `kind delete cluster`.

### Testar componentes isoladamente

O `port-forward` fica rodando até você apertar `Ctrl+C`, então rode **um comando por vez** (ou cada um em um terminal) e acesse o endereço indicado enquanto ele estiver ativo. Funciona igual no bash e no PowerShell.

```bash
kubectl port-forward -n app svc/backend 5000:5000    # acesse http://localhost:5000/api/health
```

```bash
kubectl port-forward -n app svc/frontend 8081:80     # acesse http://localhost:8081
```

> Pelo port-forward o frontend abre, mas mostra *Erro 404 ao acessar a API*: isso é esperado, porque ele chama `/api` no próprio endereço (`localhost:8081`) e só o Ingress encaminha `/api` para o backend. Este teste serve para ver cada componente sozinho; a aplicação completa é acessada por `http://localhost`.

## 🧪 Teste local com Docker Compose (opcional)

Na pasta `Projeto01` do repositório do professor, com `VITE_API_URL=http://localhost:5000` no `frontend/.env`:

```bash
docker compose up --build
# frontend: http://localhost:3000  |  backend: http://localhost:5000
```

## 🛠️ Problemas comuns

| Sintoma | Causa / solução |
|---|---|
| `kind create cluster` falha com *port is already allocated* / *bind: address already in use* | Porta 80 ou 443 ocupada. Libere-a (ou apague outro cluster Kind) e rode de novo. |
| `failed to connect to the docker API` / `error during connect` | O Docker Desktop não está aberto. |
| `./deploy.sh`: `/usr/bin/env: 'bash\r': No such file or directory` | O arquivo ficou com finais de linha CRLF (Windows). Clone de novo (o `.gitattributes` força LF) ou rode `sed -i 's/\r$//' deploy.sh`. |
| `.\deploy.ps1 não pode ser carregado porque a execução de scripts foi desabilitada` | Rode `powershell -ExecutionPolicy Bypass -File .\deploy.ps1`. |
| `http://localhost` retorna 502/503 logo após o deploy | Pods ainda subindo; aguarde `kubectl rollout status deployment/backend -n app`. |
| `curl` no PowerShell: *Não é possível associar o parâmetro 'Headers'* | Use `Invoke-RestMethod` (seção 3). |
| `https://localhost`: *SSL certificate problem: self-signed certificate* / aviso no navegador | Esperado: o certificado é autoassinado. Use `curl -k` ou aceite o aviso no navegador. |
| `curl.exe -k https://localhost/...` no Windows: `curl: (35) Recv failure: Connection was reset` | O `curl.exe` do Windows tenta checar a revogação do certificado autoassinado. Acrescente `--ssl-no-revoke`. |
| Windows: `Connection was reset` / *A conexão subjacente estava fechada* em `http://localhost` (de vez em quando) | O `localhost` resolve primeiro para IPv6 (`::1`) e o Docker Desktop às vezes derruba essa conexão. Use `http://127.0.0.1/...` no lugar de `localhost` (no `curl.exe`, também dá para usar `-4`). |
| Windows: falhas aleatórias (`Connection was reset`, `Empty reply from server`, `failed to receive handshake`) mesmo com todos os pods `Running` | Outro programa disputa as portas 80/443 no `127.0.0.1`. Diagnóstico no PowerShell: `Get-NetTCPConnection -State Listen -LocalPort 80,443 \| Select-Object LocalAddress, LocalPort, OwningProcess` e `Get-Process -Id <OwningProcess>`. Deve aparecer só `com.docker.backend`. Se aparecer `wslrelay`, é o *localhost forwarding* do WSL: desative a integração do Docker Desktop com distros WSL (*Settings → Resources → WSL integration*) ou crie o arquivo `%USERPROFILE%\.wslconfig` com `[wsl2]` e `localhostForwarding=false`, rode `wsl --shutdown` e abra o Docker Desktop de novo. |
| `kubectl` mostra pods `desktop-control-plane` ou não encontra os namespaces `app`/`database` | O `kubectl` está no contexto de outro cluster (por exemplo, o Kubernetes embutido do Docker Desktop). Rode `kubectl config use-context kind-projeto-k8s`. |
| Depois de reiniciar o Docker Desktop/computador, `kubectl` responde `Unable to connect to the server: EOF` por vários minutos | O cluster Kind não voltou direito. Recrie: `kind delete cluster --name projeto-k8s` e rode o `deploy.sh`/`deploy.ps1` de novo (as mensagens de teste são perdidas). |

## 🧹 Remover tudo

```bash
kind delete cluster --name projeto-k8s
```
