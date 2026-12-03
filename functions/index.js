/**
 * Limdina Express – paiement par carte avec Konnect (konnect.network).
 *
 * Deux fonctions :
 *  - konnectCreatePayment (appelée par l'application client) : crée le
 *    paiement Konnect d'une commande « Courses » et renvoie le lien de paiement.
 *  - konnectWebhook (appelée par Konnect) : vérifie le paiement auprès de
 *    Konnect puis marque la commande « payée » ; les livreurs la voient alors.
 *
 * Le montant est recalculé ici à partir des tarifs et des coordonnées :
 * le client ne peut pas choisir son prix.
 *
 * Mise en place : voir functions/README.md.
 */
const { onCall, onRequest, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret, defineString } = require('firebase-functions/params');
const { logger } = require('firebase-functions');
const admin = require('firebase-admin');

admin.initializeApp();
const db = admin.firestore();

const REGION = 'europe-west1';
const PREFIX = 'le_';
const KONNECT_API_KEY = defineSecret('KONNECT_API_KEY');
const KONNECT_WALLET_ID = defineSecret('KONNECT_WALLET_ID');
/** « sandbox » pour les tests, « live » pour les vrais paiements. */
const KONNECT_MODE = defineString('KONNECT_MODE', { default: 'sandbox' });

const DEFAULTS = { baseFare: 3.0, perKm: 0.8, minFare: 4.0 };

function apiBase() {
  return KONNECT_MODE.value() === 'live'
    ? 'https://api.konnect.network/api/v2'
    : 'https://api.sandbox.konnect.network/api/v2';
}

/** Même calcul que roadKm() dans l'application (vol d'oiseau × 1,3). */
function roadKm(a, b) {
  const r = 6371;
  const rad = (d) => (d * Math.PI) / 180;
  const dLat = rad(b.lat - a.lat);
  const dLng = rad(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLng / 2) ** 2;
  const km = 2 * r * Math.asin(Math.sqrt(h));
  return Math.round(km * 1.3 * 10) / 10;
}

/** Même tarif que TaxiSettings.priceFor() pour la livraison moto. */
function deliveryPrice(km, s) {
  const base = s.baseFare ?? DEFAULTS.baseFare;
  const perKm = s.perKm ?? DEFAULTS.perKm;
  const min = s.minFare ?? DEFAULTS.minFare;
  const p = Math.max(base + perKm * km, min);
  return Math.ceil(p * 2) / 2;
}

/** Plafond des achats accepté par carte (anti-erreur de saisie). */
const MAX_BUDGET_DT = 500;

exports.konnectCreatePayment = onCall(
  { region: REGION, secrets: [KONNECT_API_KEY, KONNECT_WALLET_ID] },
  async (req) => {
    const uid = req.auth?.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Connexion requise');
    const rideId = String(req.data?.rideId || '');
    if (!rideId) throw new HttpsError('invalid-argument', 'rideId manquant');

    const [rideSnap, settingsSnap, clientSnap] = await Promise.all([
      db.collection(`${PREFIX}rides`).doc(rideId).get(),
      db.collection(`${PREFIX}config`).doc('settings').get(),
      db.collection(`${PREFIX}clients`).doc(uid).get(),
    ]);
    const ride = rideSnap.data();
    if (!ride || ride.clientId !== uid) throw new HttpsError('not-found', 'Commande introuvable');
    if (ride.payMethod !== 'card') throw new HttpsError('failed-precondition', 'Commande payée en espèces');
    if (ride.paid === true) throw new HttpsError('already-exists', 'Déjà payée');
    if (ride.status !== 'requested') throw new HttpsError('failed-precondition', 'Commande fermée');

    const settings = settingsSnap.data() || {};
    if (settings.cardPaymentOn !== true) {
      throw new HttpsError('failed-precondition', 'Paiement par carte désactivé');
    }
    const km = roadKm(ride.pickup, ride.dest);
    const price = deliveryPrice(km, settings);
    const budget = Math.min(Math.max(Number(ride.budget) || 0, 0), MAX_BUDGET_DT);
    const amountDt = Math.round((price + budget) * 1000) / 1000;
    const millimes = Math.round(amountDt * 1000);

    const client = clientSnap.data() || {};
    const [firstName, ...rest] = String(client.name || ride.clientName || 'Client').trim().split(/\s+/);
    const webhook = `https://${REGION}-${process.env.GCLOUD_PROJECT}.cloudfunctions.net/konnectWebhook`;

    const res = await fetch(`${apiBase()}/payments/init-payment`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-api-key': KONNECT_API_KEY.value() },
      body: JSON.stringify({
        receiverWalletId: KONNECT_WALLET_ID.value(),
        token: 'TND',
        amount: millimes,
        type: 'immediate',
        description: `Limdina Express – courses #${rideId.slice(0, 5).toUpperCase()}`,
        acceptedPaymentMethods: ['wallet', 'bank_card', 'e-DINAR'],
        lifespan: 10,
        checkoutForm: false,
        addPaymentFeesToAmount: false,
        firstName: firstName || 'Client',
        lastName: rest.join(' ') || '-',
        phoneNumber: String(client.phone || ride.clientPhone || ''),
        email: String(client.email || ''),
        orderId: rideId,
        webhook,
        silentWebhook: true,
        theme: 'light',
      }),
    });
    const body = await res.json().catch(() => ({}));
    if (!res.ok || !body.payUrl) {
      logger.error('Konnect init-payment a échoué', { status: res.status, body });
      throw new HttpsError('unavailable', 'Paiement indisponible');
    }

    await rideSnap.ref.update({
      paymentRef: body.paymentRef,
      price,
      distanceKm: km,
      budget,
      paidAmount: amountDt,
    });
    return { payUrl: body.payUrl };
  }
);

/**
 * Konnect appelle cette adresse (GET ?payment_ref=…) après un paiement.
 * On ne fait pas confiance à l'appel : on redemande le statut à Konnect.
 */
exports.konnectWebhook = onRequest(
  { region: REGION, secrets: [KONNECT_API_KEY] },
  async (req, res) => {
    const ref = String(req.query.payment_ref || req.body?.payment_ref || '');
    if (!ref) {
      res.status(400).send('payment_ref manquant');
      return;
    }
    try {
      const r = await fetch(`${apiBase()}/payments/${encodeURIComponent(ref)}`, {
        headers: { 'x-api-key': KONNECT_API_KEY.value() },
      });
      const body = await r.json().catch(() => ({}));
      const payment = body.payment || {};
      const rideId = String(payment.orderId || '');
      if (!r.ok || !rideId) {
        logger.warn('Paiement Konnect introuvable', { ref, status: r.status });
        res.status(404).send('inconnu');
        return;
      }
      const rideRef = db.collection(`${PREFIX}rides`).doc(rideId);
      await db.runTransaction(async (t) => {
        const snap = await t.get(rideRef);
        const ride = snap.data();
        if (!ride || ride.paymentRef !== ref || ride.paid === true) return;
        if (payment.status === 'completed') {
          t.update(rideRef, { paid: true, paidAtMs: Date.now() });
        }
      });
      res.status(200).send('ok');
    } catch (e) {
      logger.error('Webhook Konnect', e);
      res.status(500).send('erreur');
    }
  }
);
