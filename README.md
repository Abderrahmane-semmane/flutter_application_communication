# Atelier Paiement

Simulateur local d’un achat en ligne. Deux cartes de démonstration permettent de tester une commande acceptée et une commande refusée. Le serveur affiche la version de TLS, la suite cryptographique réellement négociée et l’adresse IP du navigateur. Le montant est fictif et l’application ne collecte aucun numéro de carte.

## Démarrer sur Windows

Ouvre le dossier du projet dans VS Code et appuie sur **Ctrl + Maj + B** pour lancer la tâche **Démarrer Atelier Paiement**. Les adresses s’affichent dans le terminal intégré. Garde-le ouvert pendant la démonstration et utilise **Ctrl + C** pour arrêter le serveur.

Tu peux aussi lancer la même commande à la main dans le terminal intégré.

```powershell
.\demarrer.cmd
```

Le lanceur réutilise l’environnement Python du projet. Si les dépendances sont absentes, installe-les une fois dans un environnement dédié.

```powershell
py -3 -m venv .venv-paiement
.\.venv-paiement\Scripts\python.exe -m pip install -r backend/requirements.txt
.\demarrer.cmd
```

Utilise `.\demarrer.cmd --infos` pour afficher les adresses prévues. Le port HTTPS est `8443`. Si ce port est occupé, lance `.\demarrer.cmd --port 8444` et utilise les nouvelles adresses indiquées.

### Sur le PC

Au premier démarrage, le serveur génère une autorité de certification locale. Pour que Chrome ou Edge vérifie cette identité, installe son certificat public dans les racines de confiance de ton compte Windows. Depuis un **deuxième** terminal ouvert à la racine du projet, exécute cette commande.

```powershell
certutil -user -addstore Root .\.dart_tool\payment-tls\racine-paiement.cer
```

Ouvre ensuite **https://localhost:8443/** dans Chrome ou Edge. Utilise uniquement le certificat généré par ton propre projet. Pour retirer cette confiance après la démo, ouvre `certmgr.msc`, puis **Autorités de certification racines de confiance → Certificats**, et retire **Atelier Paiement - Racine de demonstration**.

### Sur l’iPhone

1. Active le point d’accès Windows et connecte l’iPhone à ce réseau avant de démarrer le simulateur. Le terminal doit indiquer que l’adresse `192.168.137.1` est disponible. Si ton PC utilise une autre adresse sur le point d’accès, configure-la avant le lancement avec `$env:CONNECTER_HOTSPOT_IP = 'adresse IPv4 du PC'`.
2. Depuis le PC, transfère `.dart_tool/payment-tls/atelier-paiement.mobileconfig` vers l’iPhone via un canal auquel tu fais déjà confiance, par exemple ton espace iCloud Drive. Ce profil contient le certificat **public** uniquement.
3. Ouvre le profil sur l’iPhone et installe-le dans **Réglages → Général → VPN et gestion de l’appareil**. Active ensuite la confiance pour **Atelier Paiement - Racine de demonstration** dans **Réglages → Général → Informations → Réglages des certificats**. [Instructions Apple](https://support.apple.com/fr-fr/102390)
4. Ouvre dans Safari l’URL iPhone du terminal. Avec l’adresse habituelle du point d’accès, c’est **https://192.168.137.1:8443/**. Si Windows affiche une demande du pare-feu, autorise Python uniquement sur le réseau privé utilisé pour la démonstration.

Retire le profil de l’iPhone après la démonstration si tu n’en as plus besoin. Si l’adresse du point d’accès change ou si le certificat expire après 60 jours, le serveur crée une nouvelle identité locale. Remplace alors l’ancien certificat sur les appareils.

## Montrer le chiffrement au professeur

1. Sur l’écran, lis **Connexion HTTPS**, la version TLS et le nom de la suite négociée. Par exemple, `TLS_AES_256_GCM_SHA384` indique que la connexion chiffre ses données avec AES-256-GCM. La suite dépend du navigateur.
2. Choisis la carte `4242`, simule le paiement et montre le reçu fictif. Affiche **Voir les données avant chiffrement** pour montrer le champ `carte_demo` transmis au serveur. Cet affichage représente le JSON dans le navigateur avant son passage dans TLS.
3. Essaie ensuite la carte `0002` et montre le refus simulé. Le même canal protège les deux scénarios.
4. Explique le rôle des clés. Le certificat de ce serveur utilise RSA pour signer la négociation. Pour une nouvelle connexion avec ECDHE, les deux côtés calculent un secret partagé, puis TLS en dérive ses clés de trafic. Le serveur déchiffre la requête de paiement à l’arrivée.

## Code du projet

| Fichier | Rôle |
| --- | --- |
| `backend/payment.py` | Serveur HTTPS FastAPI, validation du jeton de carte de test, résultat simulé et informations TLS issues de la connexion. |
| `backend/payment_tls.py` | Création des certificats locaux, du profil iPhone et du contexte TLS 1.3. |
| `backend/payment_web/` | Interface légère adaptée à Chrome et Safari, servie par le même serveur HTTPS. |

La clé privée de l’autorité locale est utilisée uniquement au moment de créer le certificat du serveur et n’est pas écrite sur disque. Les fichiers générés restent dans `.dart_tool/payment-tls/`. Partage uniquement le profil iPhone ou le certificat public.

L’ancienne messagerie Flutter se lance avec `.\demarrer-messagerie.cmd`. Son mode d’emploi est dans [README-messagerie.md](README-messagerie.md).
