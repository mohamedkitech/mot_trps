// Fonctions serveur de YaPlace.
//
// definirSuspension : suspend ou rétablit un compte dans Firebase Auth. Le SDK
// client ne peut pas désactiver le compte d'un autre utilisateur : seul le SDK
// Admin, ici, en a le droit. La fonction vérifie que l'appelant est un
// administrateur (champ `role` de son profil `users/{uid}`).
//
// vitrineOffre, vitrineVilles, vitrineBareme, vitrineProfil, vitrineReprise :
// tiennent à jour les copies sans donnée privée (voir `vitrine.js`).

const { onDocumentWritten } = require('firebase-functions/v2/firestore');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const vitrine = require('./vitrine');

initializeApp();

const ROLES_ADMIN = ['admin', 'administrateur'];

exports.definirSuspension = onCall(async (request) => {
  const caller = request.auth?.uid;
  if (!caller) {
    throw new HttpsError('unauthenticated', 'Connectez-vous.');
  }
  const db = getFirestore();
  const profile = await db.collection('users').doc(caller).get();
  const role = String(profile.get('role') ?? '').trim().toLowerCase();
  if (!ROLES_ADMIN.includes(role)) {
    throw new HttpsError(
      'permission-denied',
      'Cette action est réservée aux administrateurs.',
    );
  }

  const uid = String(request.data?.uid ?? '');
  const suspendre = request.data?.suspendre === true;
  const motif = String(request.data?.motif ?? '').slice(0, 400);
  if (!uid) throw new HttpsError('invalid-argument', 'Compte manquant.');
  if (uid === caller && suspendre) {
    throw new HttpsError(
      'failed-precondition',
      'Vous ne pouvez pas suspendre votre propre compte.',
    );
  }

  const auth = getAuth();
  try {
    await auth.updateUser(uid, { disabled: suspendre });
  } catch (error) {
    if (error.code === 'auth/user-not-found') {
      throw new HttpsError('not-found', 'Ce compte n’existe pas dans Firebase Auth.');
    }
    throw error;
  }
  // Les sessions ouvertes sont fermées : la personne doit se reconnecter, ce
  // qu'un compte désactivé ne peut plus faire.
  if (suspendre) await auth.revokeRefreshTokens(uid);

  const now = Timestamp.now();
  await db.collection('users').doc(uid).set(
    {
      authDisabled: suspendre,
      authDisabledUpdatedAt: now,
      authDisabledUpdatedBy: caller,
      ...(motif ? { authDisabledReason: motif } : {}),
      authHistory: FieldValue.arrayUnion({
        action: suspendre ? 'disable' : 'enable',
        date: now,
        adminUid: caller,
      }),
    },
    { merge: true },
  );
  return { uid, suspendu: suspendre };
});

// --- La vitrine des visiteurs ----------------------------------------------

exports.vitrineOffre = onDocumentWritten('annonces/{id}', (event) =>
  vitrine.publierOffre(getFirestore(), event.params.id));

exports.vitrineProfil = onDocumentWritten('users/{uid}', (event) =>
  vitrine.publierProfil(getFirestore(), event.params.uid));

exports.vitrineVilles = onDocumentWritten('villes/{id}', () =>
  vitrine.publierVilles(getFirestore()));

exports.vitrineBareme = onDocumentWritten('parametres/plafonds', () =>
  vitrine.publierBareme(getFirestore()));

exports.vitrineReprise = onSchedule('every 30 minutes', async () => {
  const changees = await vitrine.reprendreVitrine(getFirestore());
  if (changees > 0) console.log(`Vitrine : ${changees} trajets mis à jour.`);
});
