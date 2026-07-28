#!/bin/bash

# ════════════════════════════════════════════════════════════
#   HAKIDATA — Démarrage (Mac)
# ════════════════════════════════════════════════════════════

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BOLD='\033[1m'
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo ""
echo "  ╔══════════════════════════════════════════════════════════╗"
echo "  ║          HAKIDATA  —  Démarrage de l'application         ║"
echo "  ╚══════════════════════════════════════════════════════════╝"
echo ""

# ── 1. Vérifier Docker ───────────────────────────────────────
echo "  [1/5] Vérification de Docker..."
if ! command -v docker &> /dev/null; then
    echo -e "  ${RED}[ERREUR]${NC} Docker n'est pas installé."
    echo "  Téléchargez Docker Desktop sur : https://www.docker.com/products/docker-desktop/"
    exit 1
fi
if ! docker info &> /dev/null; then
    echo -e "  ${RED}[ERREUR]${NC} Docker n'est pas démarré."
    echo "  Lancez Docker Desktop et réessayez."
    exit 1
fi
echo -e "  ${GREEN}[OK]${NC} Docker est prêt."

# ── 2. Vérifier / générer le .env ───────────────────────────
echo "  [2/5] Vérification de la configuration..."
if [ ! -f ".env" ]; then
    echo -e "  ${YELLOW}[INFO]${NC} Première installation — génération de la configuration sécurisée..."

    DB_ENCRYPTION_KEY=$(docker run --rm python:3.11-slim \
        python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())" 2>/dev/null) \
        || DB_ENCRYPTION_KEY=$(openssl rand -base64 32)

    JWT_SECRET=$(openssl rand -hex 32)
    MYSQL_ROOT_PASSWORD=$(openssl rand -hex 16)
    MYSQL_PASSWORD=$(openssl rand -hex 16)

    cat > .env <<EOF
# ── HakiData — Configuration générée le $(date '+%Y-%m-%d %H:%M:%S') ──
# ⚠ NE PAS PARTAGER CE FICHIER — secrets propres à cette installation

DOCKERHUB_USER=ibrahima123
DOCKERHUB_TOKEN=

AUTH_DB_HOST=mysql-auth
AUTH_DB_PORT=3306
AUTH_DB_USER=hakidata
AUTH_DB_NAME=hakidata_auth
AUTH_DB_ROOT_PASSWORD=${MYSQL_ROOT_PASSWORD}
AUTH_DB_PASSWORD=${MYSQL_PASSWORD}

JWT_SECRET=${JWT_SECRET}
JWT_EXPIRE_SECONDS=28800

DB_ENCRYPTION_KEY=${DB_ENCRYPTION_KEY}

ADMIN_EMAIL=admin@hakidata.local
ADMIN_PASSWORD=Admin1234!

MAX_USERS=100
EOF

    echo -e "  ${GREEN}[OK]${NC} Fichier .env créé."
    echo -e "  ${YELLOW}[INFO]${NC} Renseignez DOCKERHUB_TOKEN dans .env puis relancez ce script."
    exit 0
fi
echo -e "  ${GREEN}[OK]${NC} Configuration trouvée."

DOCKERHUB_USER=$(grep '^DOCKERHUB_USER=' .env | cut -d '=' -f2)
DOCKERHUB_TOKEN=$(grep '^DOCKERHUB_TOKEN=' .env | cut -d '=' -f2)

if [ -z "$DOCKERHUB_TOKEN" ]; then
    echo -e "  ${RED}[ERREUR]${NC} DOCKERHUB_TOKEN manquant dans .env"
    exit 1
fi

# ── 3. Connexion Docker Hub ──────────────────────────────────
echo "  [3/5] Connexion à Docker Hub..."
echo "$DOCKERHUB_TOKEN" | docker login -u "$DOCKERHUB_USER" --password-stdin || exit 1
echo -e "  ${GREEN}[OK]${NC} Connecté."

# ── 4. Démarrer les services ─────────────────────────────────
echo "  [4/5] Téléchargement et démarrage..."
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d || exit 1

# ── 5. Attendre le backend ───────────────────────────────────
echo "  [5/5] Attente que les services soient prêts..."
RETRY=0
until docker compose -f docker-compose.prod.yml exec -T backend \
    python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/api/health')" &>/dev/null; do
    RETRY=$((RETRY+1))
    [ $RETRY -gt 30 ] && break
    echo "  Démarrage en cours... ($RETRY/30)"
    sleep 3
done

ADMIN_EMAIL=$(grep '^ADMIN_EMAIL=' .env | cut -d '=' -f2)
ADMIN_PASSWORD=$(grep '^ADMIN_PASSWORD=' .env | cut -d '=' -f2)

echo ""
echo "  ╔══════════════════════════════════════════════════════════╗"
echo "  ║   ✅  HAKIDATA EST PRÊT !                                ║"
echo "  ║                                                          ║"
echo "  ║   🌐  Interface :  http://localhost:3000                ║"
echo "  ║   🔧  API :        http://localhost:8009/docs           ║"
echo "  ║                                                          ║"
echo "  ║   📧  Email :      ${ADMIN_EMAIL}              ║"
echo "  ║   🔑  Mot de passe : ${ADMIN_PASSWORD}                          ║"
echo "  ╚══════════════════════════════════════════════════════════╝"
echo ""
echo -e "  ${YELLOW}⚠ Conservez le fichier .env en lieu sûr.${NC}"
echo ""
open http://localhost:3000
