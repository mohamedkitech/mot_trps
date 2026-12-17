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

## Espace administrateur

Un compte est administrateur si le champ `role` de son document `users/{uid}`
vaut `admin` ou `administrateur`. Ce champ ne peut être modifié que par un
administrateur ou depuis la console Firebase. Seul un administrateur peut
annuler un trajet ou une réservation.
