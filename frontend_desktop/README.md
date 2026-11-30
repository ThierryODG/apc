# APC Desktop

## Configurer le serveur API

Toutes les routes backend sont centralisées dans `lib/core/constants/api_endpoints.dart`.
L'origine du serveur se configure avec `APC_API_SERVER_URL`; l'application lui ajoute
automatiquement `/api`. Indiquer uniquement le protocole, l'hôte et éventuellement le
port, sans `/api` ni barre oblique finale.

Par défaut, le desktop utilise le backend local `http://127.0.0.1:8000`. Pour lancer
l'application contre un autre serveur :

```powershell
flutter run -d windows --dart-define=APC_API_SERVER_URL=https://www.example.com
```

Pour créer la version Windows destinée à ce serveur :

```powershell
flutter build windows --release --dart-define=APC_API_SERVER_URL=https://www.example.com
```

Pour un serveur de développement, remplacer la valeur par son origine, par exemple
`http://192.168.1.20:8000`. Chaque environnement doit être fourni au lancement ou à la
compilation, sans modifier les routes des écrans.
