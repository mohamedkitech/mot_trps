import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/trajet_service.dart' show roleEstAdmin;

// -----------------------------------------------------------------------------
// Demandes : réclamations, problèmes, remboursements
// -----------------------------------------------------------------------------

enum TypeDemande {
  reclamation('reclamation', 'Réclamation', 'Réclamations', 'reclamation'),
  probleme('probleme', 'Problème', 'Problèmes', 'signalement'),
  remboursement(
    'remboursement',
    'Remboursement',
    'Remboursements',
    'refundRequest',
  );

  const TypeDemande(this.code, this.label, this.pluriel, this.ancienChamp);

  /// La valeur rangée dans `demandes.type`.
  final String code;
  final String label;
  final String pluriel;

  /// Le champ de la réservation où les premières demandes étaient rangées.
  final String ancienChamp;

  static TypeDemande? du(String code) {
    for (final type in values) {
      if (type.code == code) return type;
    }
    return null;
  }
}

/// Les étapes d'une demande, dans l'ordre où elle avance.
enum EtapeDemande {
  recue('recue', 'Reçue'),
  confirmee('confirmee', 'Plainte confirmée'),
  enCours('en_cours', 'En traitement'),
  resolue('resolue', 'Résolue'),
  rejetee('rejetee', 'Rejetée');

  const EtapeDemande(this.code, this.label);

  final String code;
  final String label;

  /// Les étapes du suivi affiché sur chaque ligne. Une demande rejetée
  /// s'arrête à la place de « Résolue ».
  static const parcours = [recue, confirmee, enCours, resolue];

  bool get close => this == resolue || this == rejetee;

  static EtapeDemande du(String code) => switch (code) {
    'confirmee' => confirmee,
    'en_cours' => enCours,
    'resolue' || 'traite' => resolue,
    'rejetee' => rejetee,
    _ => recue,
  };
}

typedef PasDemande = ({
  EtapeDemande etape,
  DateTime? le,
  String adminUid,
  String commentaire,
});

/// Une demande ouverte sur une réservation. Les nouvelles vivent dans
/// `demandes/{id}` ; les plus anciennes, dans un champ de la réservation.
class Demande {
  const Demande._(this.id, this.type, this.data, this.document, this.prefixe);

  factory Demande.du(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return Demande._(
      doc.id,
      TypeDemande.du(texteDe(data['type'])) ?? TypeDemande.reclamation,
      data,
      doc.reference,
      '',
    );
  }

  /// Une demande rangée dans la réservation [resa], ou `null`.
  static Demande? ancienne(Resa resa, TypeDemande type) {
    final detail = carteDe(resa.data[type.ancienChamp]);
    if (detail.isEmpty) return null;
    return Demande._(
      'resa_${resa.id}_${type.code}',
      type,
      {
        ...detail,
        'etape': texteDe(detail['etape']).isNotEmpty
            ? detail['etape']
            : detail['statut'],
        'id_reservation': resa.id,
        'id_trajet': resa.trajetId,
        'id_passager': resa.passagerId,
        'id_conducteur': resa.conducteurId,
        'email_passager': resa.passagerEmail,
        'email_conducteur': resa.conducteurEmail,
      },
      Base.firestore.collection('reservations').doc(resa.id),
      '${type.ancienChamp}.',
    );
  }

  final String id;
  final TypeDemande type;
  final Map<String, dynamic> data;
  final DocumentReference<Map<String, dynamic>> document;

  /// Le chemin des champs dans [document] : vide pour une demande à part.
  final String prefixe;

  String get resaId => texteDe(data['id_reservation']);
  String get trajetId => texteDe(data['id_trajet']);
  String get passagerId => texteDe(data['id_passager']);
  String get conducteurId => texteDe(data['id_conducteur']);
  String get passagerEmail => texteDe(data['email_passager']);
  String get conducteurEmail => texteDe(data['email_conducteur']);

  /// Qui se plaint : le passager, sauf mention contraire.
  bool get parConducteur => texteDe(data['plaignant']) == 'conducteur';
  String get plaignantId => parConducteur ? conducteurId : passagerId;
  String get plaignantEmail => parConducteur ? conducteurEmail : passagerEmail;

  String get commentaire => texteDe(data['commentaire']);
  num? get montant => nombreDe(data['montant']);
  DateTime? get le => dateDe(data['createdAt']);
  EtapeDemande get etape => EtapeDemande.du(texteDe(data['etape']));
  bool get ouverte => !etape.close;
  bool get confirmee =>
      etape != EtapeDemande.recue || dateDe(data['confirmee_le']) != null;

  /// Les pas déjà franchis, du plus ancien au plus récent.
  List<PasDemande> get suivi {
    final steps = <PasDemande>[
      if (data['suivi'] case final List<dynamic> entries)
        for (final entry in entries.map(carteDe))
          (
            etape: EtapeDemande.du(texteDe(entry['etape'])),
            le: dateDe(entry['date']),
            adminUid: texteDe(entry['adminUid']),
            commentaire: texteDe(entry['commentaire']),
          ),
    ];
    if (!steps.any((step) => step.etape == EtapeDemande.recue)) {
      steps.insert(0, (
        etape: EtapeDemande.recue,
        le: le,
        adminUid: texteDe(data['adminUid']),
        commentaire: '',
      ));
    }
    // Une demande ancienne classée n'a pas gardé son pas « résolue ».
    if (etape.close && !steps.any((step) => step.etape == etape)) {
      steps.add((etape: etape, le: null, adminUid: '', commentaire: ''));
    }
    return steps..sort(
      (a, b) => (a.le ?? DateTime(1970)).compareTo(b.le ?? DateTime(1970)),
    );
  }

  /// Le moment où la demande a atteint [step], s'il est connu.
  DateTime? atteinteLe(EtapeDemande step) {
    for (final item in suivi.reversed) {
      if (item.etape == step) return item.le;
    }
    return null;
  }
}

// -----------------------------------------------------------------------------
// Service
// -----------------------------------------------------------------------------

/// Les actions de l'équipe qui touchent plusieurs collections, ou un service
/// extérieur (e-mail, Firebase Auth).
class AdminService {
  AdminService({FirebaseFirestore? firestore, FirebaseFunctions? functions})
    : _firestore = firestore ?? Base.firestore,
      // ignore: prefer_initializing_formals
      _functions = functions;

  final FirebaseFirestore _firestore;
  final FirebaseFunctions? _functions;

  FirebaseFunctions get _callables => _functions ?? FirebaseFunctions.instance;

  // --- E-mails ---------------------------------------------------------------

  /// Dépose un e-mail dans la collection `mail`. L'extension Firebase
  /// « Trigger Email from Firestore » l'envoie, puis note le résultat dans le
  /// même document (`delivery`).
  Future<void> envoyerEmail({
    required List<String> a,
    required String sujet,
    required String texte,
    Map<String, dynamic> contexte = const {},
  }) async {
    final to = {
      for (final address in a)
        if (address.trim().contains('@')) address.trim(),
    }.toList();
    if (to.isEmpty) {
      throw StateError('Aucune adresse e-mail n’est connue pour cet envoi.');
    }
    await _firestore.collection('mail').add({
      'to': to,
      'message': {'subject': sujet, 'text': texte, 'html': _html(texte)},
      'createdAt': FieldValue.serverTimestamp(),
      ...contexte,
    });
  }

  static String _html(String text) {
    final escaped = text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .split('\n\n')
        .map((paragraph) => '<p>${paragraph.replaceAll('\n', '<br>')}</p>')
        .join();
    return '<div style="font-family:Arial,sans-serif;font-size:15px;'
        'line-height:1.5;color:#1C2419">$escaped'
        '<p style="color:#6B7363">L’équipe YaPlace</p></div>';
  }

  /// Rappelle leur voyage au conducteur et au passager d'une réservation.
  Future<void> rappelerVoyage({
    required Resa resa,
    required String adminId,
    String conducteur = '',
    String passager = '',
    Trajet? trajet,
  }) async {
    final when = resa.departLe == null
        ? 'à la date prévue'
        : 'le ${dateLongue(resa.departLe)} à ${resa.heure}';
    final details =
        'Trajet : ${resa.villeDepart} → ${resa.villeArrivee}\n'
        'Départ : $when\n'
        'Rendez-vous : ${resa.lieuDepart}, ${resa.villeDepart}\n'
        'Arrivée : ${resa.lieuArrivee}, ${resa.villeArrivee}\n'
        'Réservation : n° ${resa.numero}, '
        '${pluriel(resa.places, 'place')}'
        '${trajet == null ? '' : '\nVoiture : ${trajet.voiture}'
                  '${trajet.immatriculation.isEmpty ? '' : ', ${trajet.immatriculation}'}'}';
    final context = {
      'type': 'rappel_voyage',
      'id_reservation': resa.id,
      'id_trajet': resa.trajetId,
      'adminUid': adminId,
    };
    final sends = [
      if (resa.passagerEmail.isNotEmpty)
        envoyerEmail(
          a: [resa.passagerEmail],
          sujet: 'Rappel : votre voyage vers ${resa.villeArrivee}',
          texte:
              'Bonjour${passager.isEmpty ? '' : ' $passager'},\n\n'
              'Nous vous rappelons votre voyage avec YaPlace'
              '${conducteur.isEmpty ? '' : ', avec $conducteur au volant'}.'
              '\n\n$details\n\n'
              'Soyez au point de rendez-vous quelques minutes avant le '
              'départ. Bon voyage !',
          contexte: context,
        ),
      if (resa.conducteurEmail.isNotEmpty)
        envoyerEmail(
          a: [resa.conducteurEmail],
          sujet: 'Rappel : votre trajet vers ${resa.villeArrivee}',
          texte:
              'Bonjour${conducteur.isEmpty ? '' : ' $conducteur'},\n\n'
              'Nous vous rappelons le trajet que vous conduisez'
              '${passager.isEmpty ? '' : ', avec $passager à bord'}.'
              '\n\n$details\n\n'
              'Le jour venu, commencez le trajet depuis « Mes trajets » à '
              'l’heure du départ. Bonne route !',
          contexte: context,
        ),
    ];
    if (sends.isEmpty) {
      throw StateError('Ni le passager ni le conducteur n’a d’adresse e-mail.');
    }
    await Future.wait(sends);
    await _firestore.collection('reservations').doc(resa.id).update({
      'rappel_envoye_le': FieldValue.serverTimestamp(),
      'adminHistory': FieldValue.arrayUnion([
        {
          'action': 'reminder',
          'date': Timestamp.now(),
          'adminUid': adminId,
          'commentaire':
              'Rappel envoyé à ${[if (resa.passagerEmail.isNotEmpty) resa.passagerEmail, if (resa.conducteurEmail.isNotEmpty) resa.conducteurEmail].join(' et ')}.',
        },
      ]),
    });
  }

  // --- Comptes ---------------------------------------------------------------

  /// Bloque ou rétablit la connexion dans Firebase Auth, par la fonction
  /// `definirSuspension`. Renvoie `false` si la fonction n'est pas déployée :
  /// le compte reste alors suspendu dans YaPlace seulement.
  Future<bool> suspendreDansAuth({
    required String uid,
    required bool suspendre,
    String motif = '',
  }) async {
    try {
      await _callables.httpsCallable('definirSuspension').call<void>({
        'uid': uid,
        'suspendre': suspendre,
        'motif': motif,
      });
      return true;
    } on FirebaseFunctionsException catch (error) {
      debugPrint('definirSuspension : ${error.code} ${error.message}');
      if (const [
        'not-found',
        'unavailable',
        'internal',
        'unimplemented',
      ].contains(error.code)) {
        return false;
      }
      throw StateError(
        'Firebase Auth a refusé la suspension : '
        '${error.message ?? error.code}.',
      );
    }
  }

  /// L'équipe vérifie un compte elle-même, sans attendre que tous les
  /// contrôles automatiques soient remplis. Ce qui manquait reste écrit dans
  /// l'historique.
  Future<void> verifierCompte({
    required String uid,
    required String adminId,
    required String adminName,
    String commentaire = '',
  }) async {
    final users = _firestore.collection('users');
    await _firestore.runTransaction((transaction) async {
      final admin = (await transaction.get(users.doc(adminId))).data();
      if (!roleEstAdmin(admin?['role'])) {
        throw StateError('Cette action est réservée aux administrateurs.');
      }
      final user = (await transaction.get(users.doc(uid))).data();
      if (user == null) throw StateError('Ce compte n’existe plus.');
      final now = Timestamp.now();
      transaction.update(users.doc(uid), {
        'compteVerifie': true,
        'identityVerified': true,
        'statutVerification': 'verifie',
        'verificationStatus': 'verified',
        'verificationDecisionAt': now,
        'verificationDecisionBy': adminId,
        'verificationDecisionByName': adminName,
        'verificationComment': commentaire.trim(),
        'verificationHistory': FieldValue.arrayUnion([
          {
            'action': 'verifie',
            'objet': 'identite',
            'manuel': true,
            'date': now,
            'adminUid': adminId,
            'adminName': adminName,
            'commentaire': commentaire.trim(),
          },
        ]),
        'accountStatusHistory': FieldValue.arrayUnion([
          {
            'action': 'verify',
            'date': now,
            'adminUid': adminId,
            if (commentaire.trim().isNotEmpty)
              'commentaire': commentaire.trim(),
          },
        ]),
      });
    });
  }

  /// Corrige la fiche d'un membre. [changements] ne contient que ce qui a
  /// changé ; la liste lisible va dans l'historique.
  Future<void> modifierFiche({
    required String uid,
    required String adminId,
    required Map<String, dynamic> changements,
    required String resume,
  }) {
    final now = Timestamp.now();
    return _firestore.collection('users').doc(uid).update({
      ...changements,
      'accountStatusUpdatedAt': now,
      'accountStatusUpdatedBy': adminId,
      'accountStatusHistory': FieldValue.arrayUnion([
        {
          'action': 'edit',
          'date': now,
          'adminUid': adminId,
          'commentaire': resume,
        },
      ]),
    });
  }

  // --- Demandes --------------------------------------------------------------

  Future<void> ouvrirDemande({
    required TypeDemande type,
    required Resa resa,
    required String adminId,
    required String commentaire,
    bool parConducteur = false,
    num? montant,
  }) async {
    final now = Timestamp.now();
    final batch = _firestore.batch()
      ..set(_firestore.collection('demandes').doc(), {
        'type': type.code,
        'id_reservation': resa.id,
        'id_trajet': resa.trajetId,
        'id_passager': resa.passagerId,
        'id_conducteur': resa.conducteurId,
        'email_passager': resa.passagerEmail,
        'email_conducteur': resa.conducteurEmail,
        'route': resa.route,
        'plaignant': parConducteur ? 'conducteur' : 'passager',
        'commentaire': commentaire.trim(),
        'montant': ?montant,
        'etape': EtapeDemande.recue.code,
        'suivi': [
          {
            'etape': EtapeDemande.recue.code,
            'date': now,
            'adminUid': adminId,
            'commentaire': commentaire.trim(),
          },
        ],
        'createdAt': now,
        'adminUid': adminId,
      })
      ..update(_firestore.collection('reservations').doc(resa.id), {
        'adminHistory': FieldValue.arrayUnion([
          {
            'action': 'demande_${type.code}',
            'date': now,
            'adminUid': adminId,
            'commentaire': commentaire.trim(),
          },
        ]),
      });
    await batch.commit();
  }

  /// Fait avancer une demande d'une étape. [prevenir] envoie aussi un e-mail
  /// à la personne qui s'est plainte.
  Future<void> avancerDemande({
    required Demande demande,
    required EtapeDemande vers,
    required String adminId,
    String commentaire = '',
    bool prevenir = false,
  }) async {
    final now = Timestamp.now();
    final p = demande.prefixe;
    await demande.document.update({
      '${p}etape': vers.code,
      // Les anciennes demandes se lisaient par `statut`.
      if (p.isNotEmpty) '${p}statut': vers.close ? 'traite' : 'a_traiter',
      if (vers == EtapeDemande.confirmee) '${p}confirmee_le': now,
      if (vers.close) '${p}close_le': now,
      '${p}suivi': FieldValue.arrayUnion([
        {
          'etape': vers.code,
          'date': now,
          'adminUid': adminId,
          'commentaire': commentaire.trim(),
        },
      ]),
    });
    if (!prevenir || demande.plaignantEmail.isEmpty) return;
    final what = demande.type.label.toLowerCase();
    final text = switch (vers) {
      EtapeDemande.confirmee =>
        'Nous confirmons avoir bien reçu votre $what concernant votre '
            'voyage ${texteOu(demande.data['route'], '')}. Elle est '
            'enregistrée et sera examinée par notre équipe. Nous vous '
            'tiendrons informé de son avancement.',
      EtapeDemande.enCours =>
        'Votre $what est en cours de traitement par notre équipe.',
      EtapeDemande.resolue =>
        demande.type == TypeDemande.remboursement
            ? 'Votre demande de remboursement a été traitée.'
            : 'Votre $what a été traitée et close.',
      EtapeDemande.rejetee =>
        'Après examen, votre $what n’a pas pu être retenue.',
      EtapeDemande.recue => 'Votre $what a bien été enregistrée.',
    };
    try {
      await envoyerEmail(
        a: [demande.plaignantEmail],
        sujet: vers == EtapeDemande.confirmee
            ? 'Confirmation de votre ${demande.type.label.toLowerCase()}'
            : '${demande.type.label} : ${vers.label.toLowerCase()}',
        texte:
            'Bonjour,\n\n$text'
            '${commentaire.trim().isEmpty ? '' : '\n\n${commentaire.trim()}'}'
            '\n\nRéférence : ${demande.id.substring(0, demande.id.length.clamp(0, 8)).toUpperCase()}',
        contexte: {'type': 'demande', 'id_demande': demande.id},
      );
    } on FirebaseException catch (error) {
      throw StateError(
        'Étape enregistrée, mais l’e-mail n’a pas pu partir '
        '(${error.code}).',
      );
    }
  }

  // --- Avis de l'équipe --------------------------------------------------------

  /// L'équipe laisse un avis sur un conducteur ou un passager.
  Future<void> publierAvis({
    required String adminId,
    required String cibleId,
    required bool cibleConduisait,
    required int note,
    required String commentaire,
    String trajetId = '',
  }) async {
    if (note < 1 || note > 5) throw StateError('Choisissez une note de 1 à 5.');
    if (commentaire.trim().length > 500) {
      throw StateError('L’avis dépasse 500 caractères.');
    }
    await _firestore.collection('avis').add({
      'auteur_id': adminId,
      'auteur_role': 'administrateur',
      'cible_id': cibleId,
      'cible_role': cibleConduisait ? 'conducteur' : 'passager',
      if (cibleConduisait) 'id_conducteur': cibleId else 'id_passager': cibleId,
      if (trajetId.isNotEmpty) 'id_trajet': trajetId,
      'note_globale': note,
      'commentaire': commentaire.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // --- Voitures --------------------------------------------------------------

  Future<void> deciderVoiture({
    required String voitureId,
    required String adminId,
    required bool valide,
    String motif = '',
  }) {
    final now = Timestamp.now();
    return _firestore.collection('voitures').doc(voitureId).update({
      'statut_verification': valide ? 'verifiee' : 'refusee',
      'motif_verification': valide ? '' : motif.trim(),
      'verifiee_le': now,
      'verifiee_par': adminId,
      'historique_verification': FieldValue.arrayUnion([
        {
          'action': valide ? 'verifiee' : 'refusee',
          'date': now,
          'adminUid': adminId,
          if (motif.trim().isNotEmpty) 'commentaire': motif.trim(),
        },
      ]),
    });
  }
}
