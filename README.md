# trips

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Back-end (Firebase)

L’application utilise Firebase Auth et Cloud Firestore. La logique métier est
dans `lib/controller/` et les autorisations sont appliquées côté serveur par
`firestore.rules`. Pour publier les règles :

```
firebase deploy --only firestore:rules --project trips-f97b5
```

Collections ajoutées :

- `conversations/{trajet}_{passager}/messages` : messagerie liée au trajet.
- `verifications/{uid}/documents` : dossiers de vérification privés.
- `naissances/{uid}` : date de naissance, privée. Écrite à l’inscription avec le
  profil ; les règles refusent les moins de 18 ans.
- `offres_publiques/{trajet}` et `vitrine/{villes,bareme}` : ce qu’un visiteur
  lit sans compte. Ce sont des copies sans donnée personnelle, écrites
  seulement par les fonctions de `functions/vitrine.js`.

- `profils/{uid}` : ce qu’un membre voit d’un autre (nom, ville, présentation,
  vérifications). L’e-mail, le téléphone et la date de naissance restent dans
  `users/{uid}`, lisible par la personne et par l’équipe seulement.

La vitrine demande de publier les fonctions avec les règles :

```
firebase deploy --only functions,firestore:rules --project trips-f97b5
```

Les règles exigent la date de naissance à l’inscription : publiez le site dans
la foulée, sinon l’ancienne page d’inscription est refusée.

## Espace administrateur

Un compte est administrateur si le champ `role` de son document `users/{uid}`
vaut `admin` ou `administrateur`. Ce champ ne peut être modifié que par un
administrateur ou depuis la console Firebase. Seul un administrateur peut
annuler un trajet ou une réservation.
