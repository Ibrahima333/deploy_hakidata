@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion
cd /d "%~dp0.."
title HakiData - Déploiement

echo.
echo  ╔══════════════════════════════════════════════════════════╗
echo  ║          HAKIDATA  —  Démarrage de l'application         ║
echo  ╚══════════════════════════════════════════════════════════╝
echo.

:: ── 1. Vérifier Docker ───────────────────────────────────────
echo  [1/5] Vérification de Docker...
docker --version >nul 2>&1
if %errorlevel% neq 0 (
    echo  [ERREUR] Docker Desktop n'est pas installe.
    echo  Telechargez-le sur : https://www.docker.com/products/docker-desktop/
    echo  Installez-le, demarrez-le, puis relancez ce script.
    pause & exit /b 1
)
docker info >nul 2>&1
if %errorlevel% neq 0 (
    echo  [ERREUR] Docker Desktop n'est pas demarre.
    echo  Lancez Docker Desktop depuis le menu Demarrer et reessayez.
    pause & exit /b 1
)
echo  [OK] Docker est pret.

:: ── 2. Vérifier / générer le .env ───────────────────────────
echo  [2/5] Verification de la configuration...
if not exist ".env" (
    echo  [INFO] Premiere installation - generation de la configuration...

    :: Générer les secrets via Docker
    for /f %%i in ('docker run --rm python:3.11-slim python -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())" 2^>nul') do set DB_ENCRYPTION_KEY=%%i
    if "!DB_ENCRYPTION_KEY!"=="" (
        echo  [AVERTISSEMENT] Generation Fernet echouee, utilisation d'une cle de secours.
        set DB_ENCRYPTION_KEY=CHANGEZ_CETTE_CLE_APRES_INSTALLATION
    )

    for /f %%i in ('powershell -Command "[System.Guid]::NewGuid().ToString('N') + [System.Guid]::NewGuid().ToString('N')"') do set JWT_SECRET=%%i
    for /f %%i in ('powershell -Command "[System.Guid]::NewGuid().ToString('N')"') do set MYSQL_ROOT_PASSWORD=%%i
    for /f %%i in ('powershell -Command "[System.Guid]::NewGuid().ToString('N')"') do set MYSQL_PASSWORD=%%i

    (
        echo # HakiData - Configuration generee le %date% %time%
        echo # NE PAS PARTAGER CE FICHIER
        echo.
        echo # Docker Hub
        echo DOCKERHUB_USER=ibrahima123
        echo DOCKERHUB_TOKEN=
        echo.
        echo # Base MySQL
        echo AUTH_DB_HOST=mysql-auth
        echo AUTH_DB_PORT=3306
        echo AUTH_DB_USER=hakidata
        echo AUTH_DB_NAME=hakidata_auth
        echo AUTH_DB_ROOT_PASSWORD=!MYSQL_ROOT_PASSWORD!
        echo AUTH_DB_PASSWORD=!MYSQL_PASSWORD!
        echo.
        echo # JWT
        echo JWT_SECRET=!JWT_SECRET!
        echo JWT_EXPIRE_SECONDS=28800
        echo.
        echo # Chiffrement
        echo DB_ENCRYPTION_KEY=!DB_ENCRYPTION_KEY!
        echo.
        echo # Compte admin
        echo ADMIN_EMAIL=admin@hakidata.local
        echo ADMIN_PASSWORD=Admin1234!
        echo.
        echo # Limites
        echo MAX_USERS=100
    ) > .env

    echo  [OK] Fichier .env cree.
    echo  [INFO] Ouvrez le fichier .env avec le Bloc-notes et renseignez DOCKERHUB_TOKEN.
    echo  [INFO] Puis relancez ce script.
    echo.
    pause & exit /b 0
)
echo  [OK] Configuration trouvee.

:: Lire DOCKERHUB_USER et DOCKERHUB_TOKEN depuis .env
for /f "usebackq tokens=1,* delims==" %%A in (".env") do (
    if "%%A"=="DOCKERHUB_USER"  set DOCKERHUB_USER=%%B
    if "%%A"=="DOCKERHUB_TOKEN" set DOCKERHUB_TOKEN=%%B
    if "%%A"=="ADMIN_EMAIL"     set ADMIN_EMAIL=%%B
    if "%%A"=="ADMIN_PASSWORD"  set ADMIN_PASSWORD=%%B
)

if "!DOCKERHUB_TOKEN!"=="" (
    echo  [ERREUR] DOCKERHUB_TOKEN manquant dans le fichier .env
    echo  Ouvrez .env avec le Bloc-notes et renseignez la valeur.
    pause & exit /b 1
)

:: ── 3. Connexion Docker Hub ──────────────────────────────────
echo  [3/5] Connexion a Docker Hub...
echo !DOCKERHUB_TOKEN! | docker login -u !DOCKERHUB_USER! --password-stdin
if %errorlevel% neq 0 (
    echo  [ERREUR] Echec de la connexion Docker Hub.
    echo  Verifiez DOCKERHUB_USER et DOCKERHUB_TOKEN dans le fichier .env
    pause & exit /b 1
)
echo  [OK] Connecte a Docker Hub.

:: ── 4. Démarrer les services ─────────────────────────────────
echo  [4/5] Telechargement de la derniere version et demarrage...
echo  (2 a 5 minutes selon votre connexion internet)
echo.
docker compose -f docker-compose.prod.yml pull
docker compose -f docker-compose.prod.yml up -d
if %errorlevel% neq 0 (
    echo.
    echo  [ERREUR] Echec du demarrage. Lancez voir_logs.bat pour plus de details.
    pause & exit /b 1
)

:: ── 5. Attendre que le backend soit prêt ─────────────────────
echo  [5/5] Attente que les services soient prets...
set /a RETRY=0
:WAIT_LOOP
set /a RETRY+=1
if %RETRY% gtr 30 goto SHOW_URLS
timeout /t 3 /nobreak >nul
docker compose -f docker-compose.prod.yml exec -T backend python3 -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/api/health')" >nul 2>&1
if %errorlevel% neq 0 (
    echo  Demarrage en cours... (%RETRY%/30^)
    goto WAIT_LOOP
)

:SHOW_URLS
echo.
echo  ╔══════════════════════════════════════════════════════════╗
echo  ║   HAKIDATA EST PRET !                                    ║
echo  ║                                                          ║
echo  ║   Interface :  http://localhost:3000                     ║
echo  ║   API :        http://localhost:8009/docs                ║
echo  ║                                                          ║
echo  ║   Email :      !ADMIN_EMAIL!
echo  ║   Mot de passe : !ADMIN_PASSWORD!
echo  ╚══════════════════════════════════════════════════════════╝
echo.
echo  Conservez le fichier .env en lieu sur.
echo.
timeout /t 2 /nobreak >nul
start http://localhost:3000
pause
