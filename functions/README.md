# Paiement par carte (Konnect)

« Courses » (شري وجيب) se paie uniquement par carte : carte bancaire, e-Dinar ou Flouci, via [Konnect](https://konnect.network).
Tant que ce qui suit n'est pas fait, le service reste fermé aux clients (« bientôt »).

## Ce qu'il faut

1. **Un compte marchand Konnect** validé. Dans le tableau de bord Konnect, récupérer :
   - la **clé API** (`x-api-key`) ;
   - l'**identifiant du portefeuille** (*Wallet ID*).
2. **Firebase en offre Blaze** (paiement à l'usage) : obligatoire pour les Cloud Functions. Un petit volume reste gratuit.

## Déploiement (une fois)

Sur un ordinateur avec Node.js 20 :

```bash
npm install -g firebase-tools
firebase login
firebase use taxi-limdina
cd functions && npm install && cd ..

# Clés Konnect : tapées au clavier, jamais écrites dans le code
firebase functions:secrets:set KONNECT_API_KEY
firebase functions:secrets:set KONNECT_WALLET_ID

firebase deploy --only functions,firestore:rules
```

À la première commande `deploy`, Firebase demande `KONNECT_MODE` :
- `sandbox` pour tester avec les cartes de test Konnect ;
- `live` pour les vrais paiements (redéployer après le changement).

## Activer

Dans l'application **Admin** → Réglages → **💳 Paiement par carte (Konnect)** → activer, puis Enregistrer.

## Fonctionnement

1. Le client choisit « Courses », écrit sa liste et son **plafond**.
2. L'application appelle `konnectCreatePayment`. Le serveur **recalcule le prix** (tarifs + distance) et crée le paiement : livraison + plafond.
3. Le client paie sur la page Konnect.
4. Konnect appelle `konnectWebhook` ; le serveur vérifie le paiement auprès de Konnect puis marque la commande « payée ».
5. Les livreurs voient alors la commande. Le livreur ne peut pas déclarer plus que le plafond.
6. Si les articles coûtent moins que le plafond, l'Admin voit « à rembourser » sur la commande : rembourser la différence au client depuis le tableau de bord Konnect.

Les champs envoyés à Konnect suivent l'API Konnect v2 (`/payments/init-payment`, `/payments/{paymentRef}`). Tester d'abord en `sandbox`.
