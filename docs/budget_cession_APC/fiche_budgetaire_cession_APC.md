# Fiche budgétaire estimative — Application APC

**Date d'estimation : 1er décembre 2026**
**Objet :** aide à la négociation d'une vente ou d'une licence à un premier client au Burkina Faso.
**Devise de référence :** FCFA **XOF**.
**Périmètre :** code et accompagnement applicatif. **Hébergement, nom de domaine, stockage distant et frais de services tiers exclus.**

> Cette fiche est une estimation de travail, pas un devis ferme, une expertise juridique ni une étude de marché exhaustive. Le dépôt ne contient pas de relevés fiables du temps réellement passé. Les jours et montants ci-dessous sont des ordres de grandeur à valider après démonstration, clarification du périmètre et essai avec l'acheteur. Les repères locaux publiés sont rares et de qualité variable ; le salaire de 150 000 FCFA/mois cité par le propriétaire est donc utilisé comme repère de pouvoir d'achat, pas présenté comme une statistique nationale.

## Recommandation rapide

Pour une première vente à un acheteur individuel ou à une petite entreprise au Burkina Faso, je conseillerais de proposer :

- **Prix affiché de départ : 1 200 000 XOF** pour le droit d'utilisation par une entreprise, avec code source remis pour maintenance, sans exclusivité, passation courte et périmètre livré **en l'état**.
- **Zone de conclusion réaliste : 800 000 à 1 100 000 XOF** pour ce même scénario, hors finition et hébergement.
- Pour la **cession exclusive complète des droits sur le code spécifique APC** ou le droit de le revendre, discuter d'un ordre de grandeur de **1 500 000 à 2 500 000 XOF**, à vérifier selon les droits réellement transférables et les licences des composants tiers.

Le prix précédent de 4 000 000 FCFA équivaudrait à environ **27 mois** du salaire mensuel de 150 000 XOF que tu cites. Un tel montant peut se défendre pour une prestation neuve d'agence ou un acheteur institutionnel, mais il paraît trop élevé comme prix d'entrée pour ce particulier et pour une application pas encore entièrement terminée.

Ces montants sont des repères de négociation, non des prix garantis par une étude comparative complète. Il faut distinguer le droit d'utiliser l'application, la remise du code source et la cession exclusive des droits.

## Ce qui existe dans le dépôt actif

Le dépôt courant est sur la branche `v2-main` et contient une application de gestion d'imprimerie composée de :

- **Backend Laravel / PHP** : authentification, rôles, paramètres de l'entreprise, exercices fiscaux, catalogue et tarifs, clients, demandes/devis, commandes de vente, paiements, sessions de caisse, reçus, rapports, dépenses et suivi de trésorerie.
- **Parcours de production de base** : file de commandes et évolution de leur état par un profil production.
- **Application Flutter Desktop** : écrans d'administration, secrétariat/caisse, comptabilité et production, avec connexion à l'API.
- **Première couverture de tests** : tests fonctionnels Laravel autour de l'authentification, des rôles, de la caisse, des rapports, de la comptabilité et de la production, ainsi que des tests Flutter ciblés.

Repères comptés dans les fichiers suivis de la version active : **59 fichiers PHP dans `backend/app`**, **8 fichiers de routes**, **18 migrations**, **6 seeders**, **48 fichiers Dart dans `frontend_desktop/lib`** et **12 fichiers de tests Flutter**. Ces nombres décrivent le dépôt, pas à eux seuls la qualité, l'achèvement ou le temps de développement.

### Éléments à ne pas vendre comme déjà terminés

La vision produit prévoit davantage que le périmètre livré. Ne pas inclure implicitement dans le prix de base : application mobile employé, portail client, pointage/RH et paie, gestion complète des consommables et des mouvements de stock, dépôt sécurisé de fichiers client, ni une comptabilité ou une conformité fiscale certifiée. Certaines interfaces ou bases techniques ne valent pas un module complet opérationnel.

La présente estimation repose sur une lecture statique du code et des documents ; elle ne vaut pas recette de bout en bout sur un poste client. La passation et des essais avec les données et procédures réelles de l'acheteur restent nécessaires.

## Historique de développement consulté

L'historique local Git de `v2-main` comporte **12 commits**, du **13 octobre au 30 novembre 2026**. Il montre notamment :

| Période | Évolution visible dans l'historique |
|---|---|
| 13 octobre | Premiers éléments du projet et initialisation du dépôt |
| 27 octobre | Ajout du frontend Flutter et du module de demandes |
| 9 novembre | Démarrage de `v2-main`, refonte modulaire Laravel, frontend Desktop, rôles, caisse/POS, catalogue et comptabilité |
| 30 novembre | Sauvegarde d'un ensemble étendu de parcours Desktop/backend, comprenant le flux de production |

Le dépôt a un remote GitHub configuré, mais la consultation des métadonnées GitHub n'a pas été possible dans cette session faute d'authentification `gh`. L'estimation s'appuie donc sur l'historique Git local, le contenu présent sur disque et les manifests. **Les dates et commits prouvent une chronologie de sauvegardes, pas des heures ou des semaines travaillées.** Les gros volumes de lignes dans certains commits comprennent des suppressions et des fichiers techniques ; ils ne sont pas traités comme des heures de travail.

Le document d'avancement existant décrit un état antérieur à la refonte et ne reflète pas complètement le code actuel. Il ne faut donc pas s'en servir seul pour décrire le produit à l'acheteur.

### Changements locaux non commités

Au moment de l'analyse, le répertoire contient **9 fichiers suivis modifiés** par rapport au dernier commit `b1640cb` du 30 novembre. Plusieurs concernent le transfert local de fichiers (service, écran, configuration d'API et tests). Ces changements existent dans le poste de travail, mais ne figurent pas dans ce commit Git. Avant de les promettre ou de les inclure dans la livraison, il faut décider s'ils font partie du périmètre, les tester et remettre à l'acheteur une version identifiée. Les changements de configuration et fichiers générés ne doivent pas être présentés comme des fonctionnalités.

## Repères de prix et salaires consultés pour le Burkina Faso

Les sources publiques ne donnent pas un tarif journalier fiable et représentatif pour un développeur indépendant burkinabè. Il faut donc éviter de présenter un tarif international comme s'il était le tarif du pays. Les repères consultés sont utiles pour situer les ordres de grandeur, mais ne sont pas directement comparables :

- Tu indiques qu'un informaticien peut être payé autour de **150 000 XOF par mois**. C'est le repère le plus pertinent ici pour ne pas ignorer la réalité de l'acheteur visé. Cela ne signifie toutefois pas que le prix d'un logiciel doit être calculé comme un simple salaire mensuel.
- Un article de *Burkina24* du 29 juin 2023, citant la Présidence et le ministre du Travail, rapporte le relèvement du SMIG de 30 684 à **45 000 FCFA par mois**. C'est un repère historique de salaire minimum, pas un salaire type d'informaticien ; l'article appelle à vérifier les éventuelles évolutions ultérieures.
- La page Burkina Faso de Paylab affiche, pour le poste « Software Engineer », une fourchette brute mensuelle couvrant 80 % des répondants d'environ **187 673 à 898 660 XOF**. L'échantillon et la méthode ne permettent pas d'en faire une mesure officielle ou de l'appliquer à ton acheteur ; cette donnée est gardée comme repère indicatif seulement.
- L'éditeur burkinabè Kreezus affiche un outil de gestion interne neuf à partir de **4,05 millions FCFA** et une boutique en ligne à partir de 2,7 millions. C'est un prix de prestation commerciale neuve, pas un prix de revente d'un logiciel partiellement fini.
- TPEBoost affiche des licences à vie de **65 000 à 250 000 FCFA** et une maintenance optionnelle dès 30 000 FCFA/an. C'est un prix affiché par un éditeur pour un produit standard, non une comparaison équivalente à une application spécifique avec remise du code source. À utiliser comme repère de solutions concurrentes peu coûteuses, pas comme preuve de la valeur de ton code.

En bref : une agence peut annoncer plusieurs millions pour développer un outil neuf, tandis qu'un particulier peut comparer avec un logiciel prêt à l'emploi beaucoup moins cher. Le prix de revente conseillé ci-dessus tient compte de cet écart et du risque que l'acheteur assume sur la finition.

## Estimation de la valeur de développement déjà réalisée

Une méthode de remplacement consiste à estimer l'effort qu'une équipe devrait engager pour reconstruire les fonctionnalités effectivement présentes, puis à appliquer un coût journalier de travail. Pour cette fiche, l'hypothèse indicative est de **15 000 à 25 000 XOF par jour-personne**.

| Lot déjà présent dans le code | Effort de remplacement indicatif |
|---|---:|
| Socle backend, données, authentification, rôles et administration | 8–12 jours |
| Catalogue, clients, stock suivi et rapports | 8–12 jours |
| Secrétariat : demandes, commandes, caisse, sessions, paiements et reçus | 14–20 jours |
| Comptabilité et trésorerie | 8–12 jours |
| Workflow de production de base | 3–5 jours |
| Application Flutter Desktop et raccordement aux API | 15–22 jours |
| Tests ciblés, stabilisation, packaging et passation initiale | 4–7 jours |
| **Total de remplacement estimatif** | **60–90 jours-personne** |

Pour traduire le repère salarié que tu donnes en valeur journalière, 150 000 XOF/mois divisés par environ 22 jours ouvrés représentent autour de **6 800 XOF par jour** avant charges et dépenses professionnelles. Un indépendant ne peut généralement pas facturer seulement son équivalent salarial : il doit aussi couvrir les jours non facturables, le matériel, les échanges, les corrections et les risques. La fiche retient donc, comme hypothèse locale prudente et non comme tarif officiel, **15 000 à 25 000 XOF par jour-personne**.

Au taux indicatif retenu, le **coût individuel théorique de reconstruction du périmètre actuel** serait d'environ **900 000 à 2 250 000 XOF**. Ce montant représente une estimation de travail selon cette hypothèse locale ; ce n'est ni la somme réellement dépensée, ni le tarif d'une agence, ni automatiquement le prix accepté par le client. Les tarifs d'agence publiés peuvent être plusieurs fois supérieurs.

## Scénarios de commercialisation

| Scénario | Fourchette indicative | Contenu à écrire clairement au contrat |
|---|---:|---|
| Licence interne pour une entreprise, sans remise du code source | **400 000–700 000 XOF** | Droit d'utilisation défini ; pas de transfert du code ni de droit de revente. |
| Droit d'utilisation interne avec remise du code source et passation courte | **800 000–1 200 000 XOF** | Option recommandée ; le développeur garde le droit de réutiliser le code générique, sauf accord différent. |
| Cession exclusive des droits sur le code spécifique APC | **1 500 000–2 500 000 XOF** | À négocier séparément ; définir les droits cédés, les composants tiers et les exclusions. Faire relire l'acte. |

**Proposition de départ pratique : 1 200 000 XOF** pour l'usage par une seule entreprise, code source remis pour maintenance, prise en main limitée et correction des défauts reproductibles de la version acceptée pendant une période convenue. Une cible de conclusion autour de **800 000 à 1 100 000 XOF** semble plus adaptée au particulier visé. En dessous de 800 000 XOF, limiter le périmètre : par exemple, pas de cession exclusive, pas de finition incluse et support payé à part.

## Budget de finition pour une première mise en service

Une estimation de cadrage de **10 à 20 jours-personne**, soit environ **150 000 à 500 000 XOF** avec le taux ci-dessus, peut couvrir une première phase de finition, sous réserve d'un atelier de cadrage. Il s'agit d'une enveloppe de départ, à confirmer après installation et essais. Elle pourrait inclure :

- confirmer le pays, la devise, les règles de taxes et les informations légales de l'entreprise ;
- installer et configurer l'application dans l'environnement de l'acheteur, hors hébergement ;
- tester les parcours courants et les permissions avec de vrais utilisateurs ;
- vérifier les données, sauvegardes/restauration et procédures de reprise ;
- tester le packaging Desktop et les éventuels transferts de fichiers retenus ;
- corriger les défauts constatés à la recette, remettre un guide court et former les utilisateurs principaux.

Avec la cession « en l'état », cette phase est **en supplément**. À titre d'ordre de grandeur, code remis et première mise en service pourraient donc représenter environ **950 000 à 1 700 000 XOF** selon le scénario choisi et les résultats du cadrage. Les nouveaux modules importants restent à chiffrer séparément.

## Abonnement de maintenance facultatif

L'application étant actuellement construite autour d'un backend et d'une application Desktop, il est plus prudent de vendre un **abonnement de maintenance et d'assistance**, pas de présenter cela comme un abonnement SaaS. L'hébergement reste exclu dans tous les cas.

| Offre indicative | Prix mensuel | Limite de service proposée |
|---|---:|---|
| Essentiel | **5 000 XOF/mois** | Jusqu'à 1 h d'assistance à distance par mois ; réponse sous 3 jours ouvrés. |
| Standard | **10 000 XOF/mois** | Jusqu'à 2 h par mois et petites corrections ; réponse sous 2 jours ouvrés. |
| Prioritaire | **20 000 XOF/mois** | Jusqu'à 4 h par mois ; réponse sous 1 jour ouvré. |

Les délais sont des délais de première réponse, pas des garanties de résolution. Préciser dans le contrat les horaires ouvrés, le canal de support, le report ou non des heures non utilisées et la durée minimale d'engagement. Les heures supplémentaires, déplacements, nouvelles fonctions, hébergement, sauvegarde opérée par un tiers, domaines et licences tierces sont facturés séparément. Pour les travaux hors forfait, retenir à titre indicatif **2 000 à 3 000 XOF/heure** ou **15 000 à 25 000 XOF/jour**, après accord écrit.

Si l'acheteur ne prend pas d'abonnement, proposer des interventions ponctuelles facturées au temps passé, avec estimation acceptée avant travaux.

## Points à clarifier avant de signer

1. **Juridiction et données de démonstration :** les documents du projet citent Douala/Cameroun, tandis que des seeders de l'application utilisent des numéros `+225` et la devise générique `FCFA`. Pour une vente au Burkina Faso, confirmer et adapter les données de démonstration, l'indicatif `+226`, la devise XOF et les règles fiscales burkinabè avant de promettre une conformité comptable ou fiscale.
2. **Droits vendus :** licence d'usage, code source remis, droit de modification, exclusivité ou cession complète sont des offres différentes. Les bibliothèques open source ne sont pas automatiquement cédées avec le code du projet.
3. **Réception :** joindre au contrat une liste de parcours à tester, les plateformes incluses, les critères d'acceptation et la période de correction des anomalies.
4. **Données :** exclure les données de démonstration et bases locales du transfert, sauf accord explicite et vérification de leur propriété/confidentialité.
5. **Paiement conseillé :** par exemple 40 % à la commande, 40 % après démonstration/installation et 20 % à la remise finale. Ne transférer les éléments convenus qu'aux étapes prévues au contrat.
6. **État technique :** faire valider l'installation, les tests, les sauvegardes et les changements locaux non commités avant d'annoncer une mise en production.

## Exclusions communes

- Hébergement, serveur, nom de domaine, stockage et coûts d'exploitation.
- Application mobile Android/iOS, portail client, pointage/RH, paie et fonctionnalités non présentes dans le périmètre livré.
- Reprise complète des données de l'acheteur, assistance sur site, équipement d'impression et formation étendue.
- Garantie de conformité comptable/fiscale ou conseil juridique.
- Développements spécifiques demandés après le périmètre de réception.

## Sources publiques consultées

Consultation le **1er décembre 2026**. Les pages commerciales reflètent les prix affichés par leurs éditeurs et peuvent changer ; elles ne constituent pas une étude indépendante.

- [Burkina24 — adoption du décret de revalorisation du SMIG, 29 juin 2023](https://burkina24.com/2023/06/29/conseil-des-ministres-le-decret-dapplication-du-smig-revalorise-adopte/) : rapporte le passage de 30 684 à 45 000 FCFA/mois et cite la Direction de la Communication de la Présidence du Faso.
- [Paylab — salaire Software Engineer au Burkina Faso](https://www.paylab.com/bf/salaryinfo/information-technology/software-engineer) : fourchette affichée par une enquête de salaires en ligne ; méthode et taille d'échantillon à interpréter avec prudence.
- [Kreezus — estimation de projets logiciels en FCFA](https://devis.kreezus.com/) : éditeur basé à Ouagadougou ; affiche notamment des projets types de développement neuf, dont un outil de gestion interne à partir de 4,05 millions FCFA.
- [TPEBoost — tarifs ERP affichés pour le Burkina Faso](https://tpeboost-afrique.com/pays/burkina-faso/) : licence standard à vie affichée à 65 000, 125 000 et 250 000 FCFA, avec maintenance optionnelle annoncée ; produit et périmètre différents d'une cession de code spécifique.
