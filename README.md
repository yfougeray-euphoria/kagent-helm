# kagent : installation Helm (namespace `kagent`)

Le chart kagent 1.x **ne déploie aucune base** : il lui faut un PostgreSQL déjà prêt (ici Cloud SQL) et 3 Secrets, à créer à la main.

| Fichier | Rôle |
|---|---|
| `values.yaml` | passerelle LLM, base, UI |
| `setup.sql` | script officiel kagent (rôles, logins, schéma), copié de la branche main |
| `db-setup.sh` | lance `setup.sql` sur Cloud SQL |
| `install.sh` | `helm upgrade --install` des CRDs puis du chart (version figée, 1.0.1 par défaut) |

## 1. Cloud SQL

Les pods doivent joindre l'instance, le plus simple est son **IP privée** depuis le VPC du cluster GKE.

`db-setup.sh` crée la base `kagent` si elle n'existe pas, puis les rôles, les logins et le schéma.

Mots de passe sans caractère à échapper dans les URLs. Le préfixe `Kg-` satisfait la politique Cloud SQL (une minuscule, une majuscule, un caractère non alphabétique) :

```bash
export KAGENT_OWNER_PASSWORD="Kg-$(openssl rand -hex 24)"
export KAGENT_READWRITE_PASSWORD="Kg-$(openssl rand -hex 24)"
export ADMIN_CONNECTION_STRING='postgresql://postgres:<ADMIN_PWD>@<IP_PRIVEE>:5432/?sslmode=require'   # sans nom de base
./db-setup.sh      # psql >= 15, depuis une machine qui voit l'instance
```

Le script peut être relancé sans risque, mais il faut repasser **les mêmes** mots de passe à chaque fois (une variable vide supprime le mot de passe).

## 2. Secrets (namespace `kagent`)

```bash
kubectl create namespace kagent
DB=<IP_PRIVEE>:5432/kagent?sslmode=require

kubectl -n kagent create secret generic kagent-postgres-owner \
  --from-literal=ownerConnectionString="postgresql://kagent_owner_user:${KAGENT_OWNER_PASSWORD}@${DB}"
kubectl -n kagent create secret generic kagent-postgres-readwrite \
  --from-literal=readWriteConnectionString="postgresql://kagent_readwrite_user:${KAGENT_READWRITE_PASSWORD}@${DB}"
kubectl -n kagent create secret generic kagent-llm-gateway \
  --from-literal=API_KEY='<clé de la passerelle>'
```

Pas de rôle dans les chaînes de connexion : kagent bascule lui-même sur `kagent_owner` / `kagent_readwrite` après la connexion. Si un Secret change, redémarrer le controller.

## 3. Passerelle LLM

Dans `values.yaml`, remplir `providers.openAI.model` et `providers.openAI.config.baseUrl`. N'importe quelle passerelle OpenAI-compatible fait l'affaire (Bifrost, agentgateway...).

## 4. Installation

```bash
./install.sh                        # 1.0.1
KAGENT_VERSION=x.y.z ./install.sh   # autre version
```

## 5. UI

```bash
kubectl -n kagent port-forward svc/kagent-ui 8080:8080
```
puis http://localhost:8080

## Debug

### Le controller redémarre sans log (`context canceled`, startup probe failed)

Il est presque toujours bloqué sur la connexion à Cloud SQL. Les `connection refused` sur `<IP du pod>:8083/health` viennent de la sonde : le serveur HTTP ne démarre qu'après les migrations.

Tester la connexion **depuis le cluster**, avec le même Secret que le controller (pod jetable) :

```bash
kubectl -n kagent run pgtest --rm -it --restart=Never --image=postgres:17 \
  --env="URL=$(kubectl -n kagent get secret kagent-postgres-owner -o jsonpath='{.data.ownerConnectionString}' | base64 -d)" \
  -- sh -c 'PGCONNECT_TIMEOUT=10 psql "$URL" -c "select current_user"'
```

| Résultat | Cause |
|---|---|
| `kagent_owner_user` | Réseau OK, chercher ailleurs : `kubectl -n kagent logs deploy/kagent-controller --all-containers --previous` |
| `timeout expired` | Le cluster ne joint pas l'IP : utiliser l'IP **privée** de l'instance, accessible depuis le VPC du cluster |
| `connection refused` / `no route to host` | Mauvaise IP ou mauvais port |
| `password authentication failed` | Le Secret ne correspond pas aux mots de passe passés à `db-setup.sh` |
| Erreur SSL / certificat | L'instance exige des certificats clients |

IP utilisée par le controller (entre `@` et `:5432`) et IPs de l'instance :

```bash
kubectl -n kagent get secret kagent-postgres-owner -o jsonpath='{.data.ownerConnectionString}' | base64 -d; echo
gcloud sql instances describe <INSTANCE> --format='table(ipAddresses[].type, ipAddresses[].ipAddress)'
```

Après correction d'un Secret : `kubectl -n kagent rollout restart deploy/kagent-controller` (pas de relecture à chaud).
