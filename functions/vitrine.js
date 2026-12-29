// La vitrine : ce qu'un visiteur peut lire sans compte.
//
// Les documents d'origine (`annonces`, `parametres/plafonds`) portent des
// données privées : l'e-mail et l'identifiant du conducteur, la plaque de sa
// voiture, l'historique et l'e-mail de l'administration. Les règles Firestore
// ne savent pas cacher un champ : on recopie donc ici, champ par champ,
// seulement ce qui peut être public.
//
// - `offres_publiques/{id du trajet}` : les trajets à venir, en ligne ;
// - `vitrine/villes` : les villes et leurs points de rendez-vous ;
// - `vitrine/bareme` : les distances et les prix maximum ;
// - `profils/{uid}` : ce que les membres voient d'un autre membre, sans son
//   e-mail, son téléphone ni sa date de naissance.

const { isDeepStrictEqual } = require('node:util');

const OFFRES = 'offres_publiques';
const VITRINE = 'vitrine';
const PROFILS = 'profils';

const CHAMPS_BAREME = [
  'prix_reference',
  'km_reference',
  'meme_lieu',
  'communes_voisines',
  'communes_eloignees',
  'seuil_km',
  'ville_communes',
  'centre_communes',
  'communes',
  'km_villes',
  'km_communes',
  'plafonds',
];

/** Garde de `source` les seuls champs nommés, quand ils ont une valeur. */
function garder(source, champs) {
  const copie = {};
  for (const champ of champs) {
    const valeur = source?.[champ];
    if (valeur !== undefined && valeur !== null) copie[champ] = valeur;
  }
  return copie;
}

/** Même sens que `Trajet.enLigne` dans l'appli : visible dans la recherche. */
function enLigne(annonce, maintenant) {
  const depart = annonce?.ville_depart?.depart_at;
  if (typeof depart?.toMillis !== 'function') return false;
  if (depart.toMillis() <= maintenant.getTime()) return false;
  const statut = annonce.statut_annonce;
  if (statut === undefined || statut === null) return true;
  if (typeof statut !== 'object') {
    return String(statut).trim().toLowerCase() === 'active';
  }
  const arret = [
    'annuler', 'annulee', 'annulée', 'cancelled',
    'terminer', 'terminee', 'finished',
    'commencer', 'suspendu', 'cloture',
  ];
  if (arret.some((cle) => statut[cle] === true)) return false;
  return (statut.active ?? statut.activer) === true;
}

/** La copie publique d'une annonce, ou `null` si elle n'est pas en ligne. */
function offrePublique(annonce, maintenant = new Date()) {
  if (!enLigne(annonce, maintenant)) return null;
  return {
    ville_depart: garder(annonce.ville_depart, [
      'nom_ville_dep', 'lieu_depart', 'heure_depart', 'date_depart',
      'depart_at',
    ]),
    ville_arrivee: garder(annonce.ville_arrivee, [
      'nom_ville_arr', 'lieu_arrivee',
    ]),
    voiture: garder(annonce.voiture, [
      'nom_voiture', 'nb_places', 'prix', 'couleur', 'systeme_paie',
    ]),
    references: garder(annonce.references, [
      'aucun_bagage', 'sac_voyage', 'plus_bagage', 'espace_fumeur', 'retard',
    ]),
    nombre_reservations: annonce.nombre_reservations ?? 0,
    statut_annonce: { activer: true },
  };
}

/** Ce que les autres membres voient d'un profil. */
const profilPublic = (membre) => garder(membre, [
  'name', 'prenom', 'nom', 'city', 'bio', 'createdAt',
  'compteVerifie', 'identityVerified', 'licenseVerified',
]);

const villePublique = (ville) => garder(ville, ['nom_ville', 'lieux_ville']);

const baremePublic = (bareme) => garder(bareme, CHAMPS_BAREME);

/** Écrit `donnees` seulement si elles ont changé. */
async function poser(reference, donnees) {
  const avant = await reference.get();
  if (avant.exists && isDeepStrictEqual(avant.data(), donnees)) return false;
  await reference.set(donnees);
  return true;
}

/**
 * Met à jour la copie d'un trajet. L'annonce est relue dans la transaction :
 * deux événements arrivés dans le désordre donnent le même résultat.
 */
function publierOffre(db, id) {
  const source = db.collection('annonces').doc(id);
  const copie = db.collection(OFFRES).doc(id);
  return db.runTransaction(async (transaction) => {
    const [annonce, avant] = await transaction.getAll(source, copie);
    const offre = annonce.exists ? offrePublique(annonce.data()) : null;
    if (offre === null) {
      if (avant.exists) transaction.delete(copie);
    } else if (!isDeepStrictEqual(avant.data(), offre)) {
      transaction.set(copie, offre);
    }
  });
}

/** Met à jour la copie d'un profil, relu dans la transaction. */
function publierProfil(db, uid) {
  const source = db.collection('users').doc(uid);
  const copie = db.collection(PROFILS).doc(uid);
  return db.runTransaction(async (transaction) => {
    const [membre, avant] = await transaction.getAll(source, copie);
    if (!membre.exists) {
      if (avant.exists) transaction.delete(copie);
      return;
    }
    const profil = profilPublic(membre.data());
    if (!isDeepStrictEqual(avant.data(), profil)) transaction.set(copie, profil);
  });
}

/**
 * Copie les profils créés avant `profils`. Une seule fois : ensuite, chaque
 * changement d'un profil met sa copie à jour.
 */
async function reprendreProfils(db) {
  const fait = db.collection(VITRINE).doc('profils');
  if ((await fait.get()).exists) return 0;
  const membres = await db.collection('users').select().get();
  for (const membre of membres.docs) await publierProfil(db, membre.id);
  await fait.set({ repris: true });
  return membres.size;
}

async function publierVilles(db) {
  const villes = await db.collection('villes').get();
  return poser(db.collection(VITRINE).doc('villes'), {
    villes: villes.docs
      .map((ville) => villePublique(ville.data()))
      .filter((ville) => ville.nom_ville),
  });
}

async function publierBareme(db) {
  const bareme = await db.collection('parametres').doc('plafonds').get();
  const copie = db.collection(VITRINE).doc('bareme');
  if (!bareme.exists) return copie.delete();
  return poser(copie, baremePublic(bareme.data()));
}

/**
 * Remet toute la vitrine d'aplomb : les trajets publiés avant sa mise en
 * place, ceux dont l'heure est passée, et ce qu'un événement perdu aurait
 * laissé de travers. N'écrit que ce qui a changé.
 */
async function reprendreVitrine(db, maintenant = new Date()) {
  const [annonces, copies] = await Promise.all([
    db.collection('annonces')
      .where('ville_depart.depart_at', '>', maintenant)
      .get(),
    db.collection(OFFRES).get(),
  ]);
  const avant = new Map(copies.docs.map((doc) => [doc.id, doc.data()]));
  const changees = [];
  for (const annonce of annonces.docs) {
    const offre = offrePublique(annonce.data(), maintenant);
    if (!isDeepStrictEqual(avant.get(annonce.id) ?? null, offre)) {
      changees.push(annonce.id);
    }
    avant.delete(annonce.id);
  }
  changees.push(...avant.keys());
  for (const id of changees) await publierOffre(db, id);
  await publierVilles(db);
  await publierBareme(db);
  await reprendreProfils(db);
  return changees.length;
}

module.exports = {
  baremePublic,
  offrePublique,
  profilPublic,
  publierBareme,
  publierOffre,
  publierProfil,
  publierVilles,
  reprendreVitrine,
  villePublique,
};
