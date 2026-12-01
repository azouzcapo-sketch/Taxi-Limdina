# Limdina Express

Livraison à moto (colis et achats) et taxi voiture (chauffeurs avec licence) en 3 applications Android séparées (interface en arabe tunisien) :

| Dossier | Application | Rôle |
|---|---|---|
| `client_app` | **Limdina Express** | envoyer un colis ou faire acheter quelque chose, voir le prix, suivre le livreur, l'appeler |
| `driver_app` | **Limdina Express Livreur** | inscription (validée par l'admin), en ligne / hors ligne, accepter une course, étapes de la course, gains du jour |
| `admin_app` | **Limdina Express Admin** | valider / bloquer les chauffeurs, toutes les courses, statistiques, tarifs, commission, code admin |

`core` contient le code commun (Firebase, modèles, carte OpenStreetMap, thème).

Course : `requested` → `accepted` → `arrived` → `started` → `completed` (ou `cancelled`).
Prix = prix de base + prix/km × distance (à vol d'oiseau +30 %), minimum garanti, arrondi au demi-dinar.

## APK

Chaque envoi sur GitHub fabrique les 3 APK (onglet **Actions** → dernier run → **Artifacts**).

## Firebase

Projet Firebase propre à Limdina Express. Remplir `TaxiFirebase` dans `core/lib/src/config.dart`
avec les valeurs de `google-services.json`, activer **Authentication → Anonyme** et créer **Firestore**.
Règles minimales : lecture / écriture pour les utilisateurs connectés.

## Sécurité Firestore

`firestore.rules` : chaque rôle ne lit et ne modifie que ce qui le concerne
(client : ses courses ; chauffeur validé : demandes libres et ses courses ; admin : tout).
Le code admin est dans `le_secret/admin`, illisible par les applications client et chauffeur.
Avant de publier les règles : ouvrir l'app Admin v1.1.0 → الأسوام → سجّل (crée `le_secret/admin`).

## Notifications

Notifications locales (application ouverte ou en arrière-plan). Pour alerter application
fermée : Firebase Cloud Messaging + Cloud Functions (offre Blaze).

## À faire avant de publier

- Changer le code Admin (`0000`) depuis l'app Admin → الأسوام.
- Vérifier les tarifs, la ville par défaut (`TaxiConfig.defaultLat/Lng`).
- Prochaines étapes : connexion par SMS, notifications de nouvelle course, règles Firestore par rôle,
  serveur de tuiles cartographiques dédié si l'usage grandit (politique d'usage OpenStreetMap).
