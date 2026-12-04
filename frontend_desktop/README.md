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
conversations privées et de groupe, accusés de lecture, messages vocaux de cinq minutes
maximum, références de commande/client sélectionnées parmi les fiches existantes et
badge de nouveaux messages. Les messages,
conversations et fichiers vocaux sont conservés dans les données locales de chaque
poste ; le relais synchronise les copies sur le réseau du bureau. Les messages en
attente sont transmis au retour du relais.

La connexion au réseau local démarre à la première ouverture de l'icône de
communication pendant la session : l'application recherche d'abord un relais déjà
présent sur le Wi-Fi et n'en crée un que si elle n'en trouve aucun. Un nouveau poste
demande une seule autorisation à
l'utilisateur du relais ; aucune adresse IP ni aucun code n'est à saisir pour l'usage
normal. Les réglages de communication, l'arrêt du relais et la connexion manuelle de
dépannage sont dans le volet Paramètres de la messagerie. La fonction complète peut
être activée ou désactivée dans **Paramètres > Outils**. La fermeture de la session
arrête les connexions réseau ; les copies locales restent disponibles sur chaque poste.

La découverte vérifie d'abord jusqu'à 1024 adresses IPv4 privées des sous-réseaux locaux,
uniquement sur le port TCP `45733` et en validant l'identifiant de relais APC ; le
broadcast UDP `45734` reste disponible en complément. Le pare-feu Windows doit autoriser
l'application sur le réseau privé. Le marqueur identifie le service APC, mais n'est pas
une signature cryptographique ; l'autorisation sur le poste relais reste nécessaire.
Les échanges Wi-Fi et les fichiers locaux ne sont pas chiffrés. Utiliser uniquement le
Wi-Fi privé du bureau.

La sélection des références de commandes et de clients lit les données du backend via
`/api/local-communications/references` ; cette route doit être déployée sur le serveur
configuré. Les messages et fichiers vocaux restent stockés localement.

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
