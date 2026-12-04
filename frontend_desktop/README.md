# APC Desktop

## Configurer le serveur API

Toutes les routes backend sont centralisées dans `lib/core/constants/api_endpoints.dart`.
L'origine du serveur se configure avec `APC_API_SERVER_URL`; l'application lui ajoute
automatiquement `/api`. Le protocole est ajusté automatiquement selon l'hôte :
`localhost`, `127.x.x.x` et `::1` utilisent HTTP, tandis que tout serveur distant
utilise HTTPS. Il suffit donc de changer l'hôte dans `defaultValue` dans
`lib/core/constants/api_endpoints.dart` pour basculer d'un environnement à l'autre.

Par défaut, le desktop utilise le backend local `http://127.0.0.1:8000`. Une valeur
`APC_API_SERVER_URL` fournie au lancement ou à la compilation remplace `defaultValue`,
et son protocole est ajusté avec la même règle. Exemple :

```powershell
flutter run -d windows --dart-define=APC_API_SERVER_URL=https://www.example.com
```

Pour créer la version Windows destinée à ce serveur :

```powershell
flutter build windows --release --dart-define=APC_API_SERVER_URL=https://www.example.com
```

Les routes des écrans ne changent pas entre les environnements.

## Accès aux paramètres

L'administrateur peut définir un mot de passe dans **Paramètres > Sécurité**.
Il est stocké sous forme hachée par le backend et demandé aux autres utilisateurs
à chaque nouvelle entrée dans les paramètres. Le mot de passe peut être remplacé
ou supprimé par l'administrateur.

## Communication locale

L'icône **Communication locale** ouvre une messagerie indépendante du backend :
conversations privées, groupes, messages texte, accusés de lecture et suppression
des messages envoyés. Les messages et les conversations sont conservés dans le
dossier local de données de l'application sur chaque poste ; le poste relais garde
également une copie pour synchroniser les participants. Si le relais est temporairement
indisponible, les messages restent en attente sur le poste émetteur et sont transmis
au retour du relais.

Un poste du bureau doit activer **le relais local**. Les autres postes saisissent
l'adresse IPv4 privée affichée sur ce poste et le code de connexion. Le relais utilise
le port TCP `45733` ; le pare-feu Windows doit autoriser l'application sur le réseau
privé. Le relais et les échanges sont limités au réseau local privé. Le contenu n'est
pas chiffré sur le Wi-Fi : utiliser uniquement un réseau de confiance et garder le
code de connexion confidentiel. Le fichier local n'est pas chiffré sur disque ; il
reste dans le dossier utilisateur Windows. Les appels, les messages vocaux et les
pièces jointes ne font pas partie de cette première version. Le relais doit être relancé après
fermeture de l'application ou redémarrage du poste.

## File de production

Les compteurs de l'atelier concernent les commandes attribuées à l'utilisateur
connecté aujourd'hui. La file affiche six éléments par page ; les commandes
terminées peuvent être archivées sans supprimer la vente.

Dans le profil administrateur, **Production / Atelier** est une vue de suivi
distincte : elle affiche les commandes par étape, l'exécutant affecté et les
commentaires d'historique, sans permettre à l'administrateur de prendre en charge
ou de modifier les travaux.

Le profil exécutant peut basculer entre les vues Liste et Kanban ; chaque vue
conserve la pagination de six travaux et met le service demandé en évidence.

## Ventes et rapports administrateur

L'administrateur peut consulter le ticket sélectionné dans le panneau de détail,
sans accéder à l'action d'impression réservée au secrétariat. La période des
ventes est choisie dans l'exercice fiscal actif ; l'export PDF contient les ventes
de toute la période, indépendamment du filtre d'état affiché.

Dans **Rapports**, les indicateurs, titres et en-têtes des tableaux restent fixes ;
seules les lignes de résultats défilent. Les rapports Activité et Trésorerie
présentent leurs tableaux côte à côte.

## Sauvegarde de la base de données

Les administrateurs peuvent télécharger une sauvegarde chiffrée de toutes les tables
et de leurs données vers `Documents\APC\Sauvegardes`. La restauration affiche un
aperçu et ajoute uniquement les enregistrements absents ; les lignes existantes du
serveur ne sont ni remplacées ni supprimées. Les conflits sont ignorés au profit des
données en ligne. Les fichiers sont chiffrés avec la clé `APP_KEY` du serveur qui les
a générés et ne peuvent être restaurés que sur ce même environnement.
