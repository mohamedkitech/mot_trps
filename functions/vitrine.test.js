// node --test functions/
const { test } = require('node:test');
const assert = require('node:assert/strict');
const { Timestamp } = require('firebase-admin/firestore');
const { baremePublic, offrePublique, profilPublic } = require('./vitrine');

const maintenant = new Date('2026-12-29T10:00:00Z');
const annonce = (change = {}) => ({
  ville_depart: {
    nom_ville_dep: 'Abidjan',
    lieu_depart: 'Gare',
    depart_at: Timestamp.fromDate(new Date('2026-12-30T08:00:00Z')),
  },
  ville_arrivee: { nom_ville_arr: 'Man', lieu_arrivee: 'Marché' },
  voiture: { nom_voiture: 'Yaris', nb_places: 3, prix: 5000, immatriculation: '1234 AB 01' },
  statut_annonce: { activer: true, annuler: false, terminer: false },
  email_conducteur: 'yao@exemple.ci',
  id_conducteur: 'yao',
  id_voiture: 'v1',
  adminHistory: [{ commentaire: 'privé' }],
  motif_annulation: 'privé',
  ...change,
});

test('la copie ne contient aucune donnée du conducteur', () => {
  const copie = offrePublique(annonce(), maintenant);
  assert.deepEqual(Object.keys(copie).sort(), [
    'nombre_reservations', 'references', 'statut_annonce',
    'ville_arrivee', 'ville_depart', 'voiture',
  ]);
  assert.doesNotMatch(JSON.stringify(copie), /yao|1234|privé|v1/);
  assert.equal(copie.voiture.prix, 5000);
});

test('seuls les trajets en ligne et à venir sont copiés', () => {
  for (const cle of ['annuler', 'terminer', 'commencer', 'suspendu', 'cloture']) {
    const statut = { activer: true, [cle]: true };
    assert.equal(offrePublique(annonce({ statut_annonce: statut }), maintenant), null, cle);
  }
  assert.equal(offrePublique(annonce({ statut_annonce: { activer: false } }), maintenant), null);
  assert.equal(offrePublique(annonce(), new Date('2026-12-30T08:00:00Z')), null);
  assert.equal(offrePublique(annonce({ ville_depart: {} }), maintenant), null);
});

test('le barème public ne dit pas qui l’a modifié', () => {
  assert.deepEqual(
    baremePublic({ meme_lieu: 2000, mis_a_jour_par: 'admin@exemple.ci' }),
    { meme_lieu: 2000 },
  );
});

test('le profil public ne porte ni contact ni date de naissance', () => {
  assert.deepEqual(
    profilPublic({
      name: 'Awa', city: 'Man', identityVerified: true, email: 'awa@exemple.ci',
      numero: '+2250700000000', birthDate: '01/01/1990', role: 'admin',
      accountStatusHistory: [{ commentaire: 'privé' }],
    }),
    { name: 'Awa', city: 'Man', identityVerified: true },
  );
});
