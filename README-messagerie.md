# connecter-a-l'aise

Messagerie privée sur le réseau local pour échanger du texte et des photos entre deux comptes. L’application Flutter affiche les contacts connectés et leurs conversations. Le serveur FastAPI relaie les messages chiffrés.

## Démarrer le serveur

Depuis la racine du projet, dans PowerShell sous Windows :

```powershell
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r backend/requirements.txt
.\.venv\Scripts\python.exe -m uvicorn backend.server:app --host 0.0.0.0 --port 8000 --log-level warning
```

Garde cette fenêtre ouverte. Avec `ipconfig`, relève l’adresse IPv4 de la carte Wi-Fi du PC. Si Windows le demande, autorise Python sur les réseaux privés. Les appareils doivent être sur le même réseau local.

## Utiliser le point d’accès Windows

Sur le PC, lance le serveur de messagerie sur `127.0.0.1:8000` et garde-le ouvert. Depuis un autre PowerShell, compile l’interface Web et lance le relais sur l’adresse IPv4 du point d’accès Windows indiquée par `ipconfig`.

```powershell
flutter build web --no-web-resources-cdn
.\.venv\Scripts\python.exe -m backend.hotspot 192.168.137.1
```

L’option `--host 127.0.0.1` dans la commande Uvicorn de la section précédente réserve le serveur principal au PC. Le relais rend ensuite la page et l’API accessibles via le point d’accès uniquement. Il doit rester ouvert pendant l’utilisation.

Connecte le téléphone au point d’accès du PC, ouvre `http://192.168.137.1:8765/` dans son navigateur et garde `192.168.137.1` comme adresse du serveur. Pour discuter avec le PC, ouvre un autre compte sur le téléphone. Si l’adresse IPv4 du point d’accès est différente, remplace `192.168.137.1` dans la commande et dans le navigateur.

### Voir les adresses et les ports dans CMD

Pour afficher les adresses et les ports automatiquement dans le terminal VS Code puis lancer Flutter dans Chrome, exécute cette commande depuis le dossier du projet.

```bat
.\demarrer-messagerie.cmd
```

Le lancement affiche les adresses des appareils actifs ou récents sur les ports de l’application. Si aucun appareil n’apparaît, il affiche les adresses mémorisées par Windows sur le point d’accès. Tu peux lancer `.\demarrer-messagerie.cmd --infos` pour afficher uniquement ces informations. Si Windows attribue une autre adresse au point d’accès, adapte la variable `CONNECTER_HOTSPOT_IP` avant de lancer la commande.

Une fois le téléphone connecté à la messagerie, ouvre l’invite de commandes sur le PC et exécute cette ligne.

```bat
netstat -an -p TCP | findstr /L /C:"192.168.137.1:8765" /C:"192.168.137.1:8000"
```

Sur la ligne `ESTABLISHED`, la première adresse est celle du PC et la deuxième est celle du téléphone. Le port `8765` sert à ouvrir la page dans Safari. Le port `8000` sert à la connexion et à la messagerie. Le port affiché à côté de l’adresse du téléphone est attribué automatiquement.

## Connecter deux clients

Dans une deuxième fenêtre, installe les dépendances et lance l’application.

```powershell
flutter pub get
.\demarrer-messagerie.cmd
```

Pour lancer l’application sur un téléphone Android connecté au PC, utilise `flutter devices`, puis `flutter run -d <identifiant>`.

| Client | Adresse du serveur à saisir |
| --- | --- |
| Sur le PC qui héberge FastAPI | `127.0.0.1` |
| Sur un téléphone ou un autre PC du même Wi-Fi | `ws://<IPv4-du-PC>:8000/ws` |
| Sur l’émulateur Android standard | `ws://10.0.2.2:8000/ws` |

Quand tu saisis uniquement une adresse IP ou un nom d’hôte, l’application utilise le port 8000.

1. Ouvre l’application sur deux appareils, ou dans deux fenêtres de navigateur distinctes.
2. Utilise deux comptes différents pour discuter, par exemple `alice` et `bob`. Un même compte peut aussi rester connecté sur plusieurs appareils et reçoit les nouveaux messages sur chacun.
3. Sélectionne l’autre compte dans **Discussions**. Écris un message ou utilise **Joindre une photo**, puis **Envoyer**. Appuie sur une photo reçue pour l’agrandir.

Les photos JPEG, PNG, WebP et GIF sont limitées à 5 Mo. Les comptes restent dans `backend/accounts.sqlite3`. Tu peux rechercher les contacts et voir leurs messages non lus. L’historique de chaque appareil est conservé en mémoire pendant sa session. L’envoi nécessite que le destinataire soit en ligne.

## Protocole

Après la connexion HTTP, le client présente son JWT et sa clé publique RSA au serveur WebSocket. Chaque message génère une clé AES-256-GCM. Le client chiffre la clé avec RSA-OAEP-SHA256 pour le destinataire et envoie la clé protégée et le contenu chiffré dans le même paquet. Le serveur transmet ce paquet au destinataire sélectionné.

La version Web prépare la clé RSA en arrière-plan. Le navigateur utilise Web Crypto quand cette API est disponible. Sur le point d’accès HTTP, le générateur node-forge 1.4.4 est servi par le PC avec l’application. Il utilise le générateur aléatoire du navigateur.

Dans cette configuration locale, HTTP et WebSocket transportent l’authentification et les clés publiques sans TLS. Utilise un réseau de confiance. L’identité cryptographique des contacts repose sur les clés publiques distribuées par le serveur.

## Démontrer le chiffrement

Depuis l’écran de connexion, ouvre **Démonstration du chiffrement** puis clique sur **Tester le chiffrement**. La démo utilise des clés temporaires et les mêmes fonctions de chiffrement que les conversations. Elle se déroule en mémoire, sans compte ni serveur.

| Scénario | Résultat attendu |
| --- | --- |
| Paquet intact | Bob retrouve exactement le texte saisi. |
| Contenu altéré | Un seul bit du texte chiffré est modifié dans une copie locale. La vérification AES-GCM échoue. |
| Identifiant modifié | Passer l’identifiant de `1` à `2` fait échouer la vérification AES-GCM. L’expéditeur, le destinataire et l’identifiant sont associés au contenu chiffré. |
| Mauvaise clé privée | La clé privée d’Alice échoue à ouvrir la clé AES destinée à Bob. |
| Même texte chiffré deux fois | Le champ `data` diffère entre les deux chiffrements. |

Dans **Paquet de démonstration**, le champ `data` représente en Base64 les 12 octets du nonce, le contenu chiffré et les 16 octets du tag d’authentification. Le champ `encrypted_session_key` contient la clé AES protégée par RSA-OAEP. Base64 est un encodage d’affichage.

Pour montrer ensuite une vraie trame, ouvre **Réseau → WS** dans les outils de développement du navigateur avant de te connecter. Envoie un texte de test entre deux comptes, sélectionne la connexion `/ws`, puis regarde une trame de type `message` dans l’onglet **Messages**. Compare les champs `data` et `encrypted_session_key` au texte affiché dans la conversation du destinataire. Cadre la présentation sur cette trame pour garder le jeton de connexion hors de la capture.

Ces vérifications couvrent la confidentialité du contenu et la détection des altérations dans les cas testés. L’identité des contacts dépend de la distribution des clés publiques, et AES-GCM seul ne bloque pas la répétition d’une trame valide.
