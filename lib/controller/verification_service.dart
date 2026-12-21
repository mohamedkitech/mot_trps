import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/trajet_service.dart' show roleEstAdmin;

/// Où sont rangées les photos des pièces. Firebase Storage en production ; une
/// mémoire dans les tests.
abstract class DepotDocuments {
  /// Range [contenu] et renvoie son chemin.
  Future<String> deposer(String uid, String cle, Uint8List contenu);

  Future<Uint8List?> lire(String chemin);
}

/// Les photos dans Firebase Storage : `verifications/{uid}/{cle}`. Les règles
/// de `storage.rules` réservent la lecture au membre et à l'équipe.
class DepotStorage implements DepotDocuments {
  DepotStorage([FirebaseStorage? storage]) : _storage = storage;

  final FirebaseStorage? _storage;

  FirebaseStorage get _bucket => _storage ?? FirebaseStorage.instance;

  @override
  Future<String> deposer(String uid, String cle, Uint8List contenu) async {
    final path = 'verifications/$uid/$cle';
    await _bucket
        .ref(path)
        .putData(
          contenu,
          SettableMetadata(
            contentType: typeImage(contenu),
            cacheControl: 'private, max-age=0',
          ),
        );
    return path;
  }

  @override
  Future<Uint8List?> lire(String chemin) =>
      _bucket.ref(chemin).getData(VerificationService.tailleMaxDocument);

  static String typeImage(Uint8List bytes) =>
      bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50
      ? 'image/png'
      : bytes.length > 11 && bytes[8] == 0x57 && bytes[9] == 0x45
      ? 'image/webp'
      : 'image/jpeg';
}

/// Vérification complète d'un compte : identité et permis de conduire.
///
/// - `users/{uid}` ne porte que les statuts (visibles par les autres membres) ;
/// - `verifications/{uid}` contient le dossier privé (numéros, dates) ;
/// - les photos sont dans Firebase Storage, `verifications/{uid}/{cle}` ;
///   `verifications/{uid}/documents/{cle}` garde leur chemin et leur date. Les
///   premiers dossiers gardaient l'image elle-même (`contenu`) : ils se lisent
///   encore.
class VerificationService {
  VerificationService({FirebaseFirestore? firestore, DepotDocuments? depot})
    : _firestore = firestore ?? Base.firestore,
      _depot = depot ?? DepotStorage();

  /// Une photo de pièce bien lisible tient largement dans 5 Mo.
  static const tailleMaxDocument = 5 * 1024 * 1024;

  final DepotDocuments _depot;

  static const typesPiece = [
    'Carte nationale d’identité',
    'Passeport',
    'Attestation d’identité',
    'Carte de séjour',
  ];

  static const libellesDocuments = {
    'piece_recto': 'Pièce d’identité (recto)',
    'piece_verso': 'Pièce d’identité (verso)',
    'selfie': 'Selfie avec la pièce',
    'permis_recto': 'Permis de conduire (recto)',
    'permis_verso': 'Permis de conduire (verso)',
  };

  static const documentsPermis = ['permis_recto', 'permis_verso'];

  /// Un passeport n'a pas de verso.
  static List<String> documentsIdentite(String typePiece) => [
    'piece_recto',
    if (typePiece != 'Passeport') 'piece_verso',
    'selfie',
  ];

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _files =>
      _firestore.collection('verifications');

  Stream<DocumentSnapshot<Map<String, dynamic>>> dossier(String uid) =>
      _files.doc(uid).snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> dossiers() => _files.snapshots();

  Stream<QuerySnapshot<Map<String, dynamic>>> documents(String uid) =>
      _files.doc(uid).collection('documents').snapshots();

  /// Les photos d'un dossier, en direct, prêtes à afficher.
  Stream<Map<String, Uint8List>> photos(String uid) {
    final cache = <String, (String, Uint8List)>{};
    return documents(uid).asyncMap((snapshot) async {
      final images = <String, Uint8List>{};
      await Future.wait([
        for (final doc in snapshot.docs)
          () async {
            final data = doc.data();
            if (data['contenu'] case final Blob blob) {
              images[doc.id] = blob.bytes;
              return;
            }
            final path = data['chemin']?.toString() ?? '';
            if (path.isEmpty) return;
            // Une photo remplacée porte une nouvelle date : on la relit.
            final version = '$path@${data['envoye_le']}';
            final known = cache[doc.id];
            if (known != null && known.$1 == version) {
              images[doc.id] = known.$2;
              return;
            }
            final bytes = await _depot.lire(path);
            if (bytes == null) return;
            cache[doc.id] = (version, bytes);
            images[doc.id] = bytes;
          }(),
      ]);
      return images;
    });
  }

  // --- Côté utilisateur ----------------------------------------------------

  Future<void> soumettreIdentite({
    required String uid,
    required DossierIdentite identite,
    required Map<String, Uint8List> images,
  }) async {
    final error = identite.erreur(DateTime.now());
    if (error != null) throw StateError(error);
    final keys = documentsIdentite(identite.typePiece);
    _checkImages(keys, images);
    final paths = await _upload(uid, keys, images);
    final batch = _firestore.batch()
      ..set(_files.doc(uid), {
        'nom': identite.nom.trim(),
        'prenom': identite.prenom.trim(),
        'date_naissance': Timestamp.fromDate(identite.dateNaissance),
        'type_piece': identite.typePiece,
        'numero_piece': normaliserNumero(identite.numeroPiece),
        'expiration_piece': Timestamp.fromDate(identite.expirationPiece),
        'soumis_le': FieldValue.serverTimestamp(),
        // Une nouvelle soumission efface les contrôles précédents.
        'controle_identite': FieldValue.delete(),
      }, SetOptions(merge: true));
    _putImages(batch, uid, paths, images);
    batch.set(_users.doc(uid), {
      'statutVerification': 'en_attente',
      'verificationStatus': 'pending',
      'dateDemandeVerification': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> soumettrePermis({
    required String uid,
    required String numero,
    required DateTime expiration,
    required Map<String, Uint8List> images,
  }) async {
    if (normaliserNumero(numero).length < 4) {
      throw StateError('Le numéro de permis est invalide.');
    }
    if (!expiration.isAfter(DateTime.now())) {
      throw StateError('Votre permis de conduire est expiré.');
    }
    _checkImages(documentsPermis, images);
    final paths = await _upload(uid, documentsPermis, images);
    final batch = _firestore.batch()
      ..set(_files.doc(uid), {
        'numero_permis': normaliserNumero(numero),
        'expiration_permis': Timestamp.fromDate(expiration),
        'permis_soumis_le': FieldValue.serverTimestamp(),
        'controle_permis': FieldValue.delete(),
      }, SetOptions(merge: true));
    _putImages(batch, uid, paths, images);
    batch.set(_users.doc(uid), {
      'statutPermis': 'en_attente',
      'dateDemandePermis': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await batch.commit();
  }

  /// Reporte sur le profil la confirmation de l'e-mail faite par Firebase Auth.
  Future<void> confirmerEmail(String uid) =>
      _users.doc(uid).set({'emailVerified': true}, SetOptions(merge: true));

  // --- Côté administrateur -------------------------------------------------

  Future<void> controlerDocument({
    required String uid,
    required String adminId,
    required String document,
    required bool valide,
  }) async {
    final field = documentsPermis.contains(document)
        ? 'controle_permis'
        : 'controle_identite';
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      transaction.update(_files.doc(uid), {
        '$field.$document': valide ? 'valide' : 'refuse',
      });
    });
  }

  /// Décision sur l'identité. La validation exige que tous les contrôles
  /// bloquants soient satisfaits.
  Future<void> deciderIdentite({
    required String uid,
    required String adminId,
    required String adminName,
    required DecisionVerification decision,
    String motif = '',
  }) async {
    _checkReason(decision, motif);
    final approved = decision == DecisionVerification.valider;
    final duplicate = approved && await _pieceDejaUtilisee(uid);
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      final user = (await transaction.get(_users.doc(uid))).data();
      final file = (await transaction.get(_files.doc(uid))).data();
      if (user == null) throw StateError('Ce compte n’existe plus.');
      if (approved) {
        _checkControls(
          controlesIdentite(
            user: user,
            dossier: file,
            numeroDejaUtilise: duplicate,
            now: DateTime.now(),
          ),
        );
      }
      final now = Timestamp.now();
      transaction.set(_users.doc(uid), {
        'compteVerifie': approved,
        'identityVerified': approved,
        'statutVerification': decision.statut,
        'verificationStatus': decision.status,
        'verificationDecisionAt': now,
        'verificationDecisionBy': adminId,
        'verificationDecisionByName': adminName,
        'verificationComment': motif.trim(),
        'verificationRejectionReason': motif.trim(),
        'verificationHistory': FieldValue.arrayUnion([
          _entry(decision, 'identite', adminId, adminName, motif, now),
        ]),
      }, SetOptions(merge: true));
    });
  }

  Future<void> deciderPermis({
    required String uid,
    required String adminId,
    required String adminName,
    required DecisionVerification decision,
    String motif = '',
  }) async {
    _checkReason(decision, motif);
    final approved = decision == DecisionVerification.valider;
    await _firestore.runTransaction((transaction) async {
      await _checkAdmin(transaction, adminId);
      final user = (await transaction.get(_users.doc(uid))).data();
      final file = (await transaction.get(_files.doc(uid))).data();
      if (user == null) throw StateError('Ce compte n’existe plus.');
      if (approved) {
        _checkControls(
          controlesPermis(user: user, dossier: file, now: DateTime.now()),
        );
      }
      final now = Timestamp.now();
      transaction.set(_users.doc(uid), {
        'licenseVerified': approved,
        'statutPermis': decision.statut,
        'motifPermis': motif.trim(),
        'verificationHistory': FieldValue.arrayUnion([
          _entry(decision, 'permis', adminId, adminName, motif, now),
        ]),
      }, SetOptions(merge: true));
    });
  }

  Map<String, dynamic> _entry(
    DecisionVerification decision,
    String objet,
    String adminId,
    String adminName,
    String motif,
    Timestamp date,
  ) => {
    'action': decision.statut,
    'objet': objet,
    'date': date,
    'adminUid': adminId,
    'adminName': adminName,
    'commentaire': motif.trim(),
  };

  Future<bool> _pieceDejaUtilisee(String uid) async {
    final number = (await _files.doc(uid).get()).data()?['numero_piece'];
    if (number == null) return false;
    final matches = await _files
        .where('numero_piece', isEqualTo: number)
        .limit(2)
        .get();
    return matches.docs.any((doc) => doc.id != uid);
  }

  Future<void> _checkAdmin(Transaction transaction, String adminId) async {
    final profile = adminId.isEmpty
        ? null
        : (await transaction.get(_users.doc(adminId))).data();
    if (!roleEstAdmin(profile?['role'])) {
      throw StateError('Cette action est réservée aux administrateurs.');
    }
  }

  void _checkReason(DecisionVerification decision, String motif) {
    if (decision != DecisionVerification.valider && motif.trim().isEmpty) {
      throw StateError('Indiquez le motif de la décision.');
    }
  }

  void _checkControls(List<ControleVerification> controls) {
    final missing = controls.where((check) => check.bloquant && !check.ok);
    if (missing.isEmpty) return;
    throw StateError(
      'Validation impossible : ${missing.map((c) => c.manque).join(', ')}.',
    );
  }

  void _checkImages(List<String> required, Map<String, Uint8List> images) {
    for (final key in required) {
      final bytes = images[key];
      final label = libellesDocuments[key];
      if (bytes == null) throw StateError('Document manquant : $label.');
      final error = erreurImage(bytes);
      if (error != null) throw StateError('$label : $error');
    }
  }

  /// Envoie les photos dans Storage, toutes ensemble.
  Future<Map<String, String>> _upload(
    String uid,
    List<String> keys,
    Map<String, Uint8List> images,
  ) async {
    final paths = await Future.wait([
      for (final key in keys) _depot.deposer(uid, key, images[key]!),
    ]);
    return {for (final (i, key) in keys.indexed) key: paths[i]};
  }

  void _putImages(
    WriteBatch batch,
    String uid,
    Map<String, String> paths,
    Map<String, Uint8List> images,
  ) {
    for (final MapEntry(key: key, value: path) in paths.entries) {
      batch.set(_files.doc(uid).collection('documents').doc(key), {
        'chemin': path,
        'taille': images[key]!.length,
        'envoye_le': FieldValue.serverTimestamp(),
      });
    }
  }

  /// `null` si l'image est acceptée, sinon l'explication à afficher.
  static String? erreurImage(Uint8List bytes) {
    bool hasBytes(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    final jpeg = hasBytes([0xFF, 0xD8, 0xFF]);
    final png = hasBytes([0x89, 0x50, 0x4E, 0x47]);
    final webp =
        hasBytes([0x52, 0x49, 0x46, 0x46]) &&
        hasBytes([0x57, 0x45, 0x42, 0x50], 8);
    if (!jpeg && !png && !webp) {
      return 'format non pris en charge (utilisez JPG, PNG ou WebP).';
    }
    if (bytes.length > tailleMaxDocument) {
      return 'image trop lourde (maximum ${tailleMaxDocument ~/ 1024} Ko).';
    }
    return null;
  }

  static String normaliserNumero(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static List<ControleVerification> controlesIdentite({
    required Map<String, dynamic> user,
    required Map<String, dynamic>? dossier,
    required bool numeroDejaUtilise,
    required DateTime now,
  }) {
    final file = dossier ?? const <String, dynamic>{};
    final submitted = file['type_piece'] != null;
    final reviewed = file['controle_identite'];
    final required = documentsIdentite(file['type_piece']?.toString() ?? '');
    final birth = _date(file['date_naissance']);
    final expiry = _date(file['expiration_piece']);
    final profileName = (user['name'] ?? user['nom'] ?? '')
        .toString()
        .toLowerCase();
    final names = [file['nom'], file['prenom']]
        .map((value) => value?.toString().trim().toLowerCase() ?? '')
        .where((value) => value.isNotEmpty);
    return [
      ControleVerification(
        'Téléphone vérifié',
        'téléphone non vérifié',
        user['phoneVerified'] == true || user['telephoneVerifie'] == true,
      ),
      ControleVerification(
        'E-mail vérifié',
        'e-mail non vérifié',
        user['emailVerified'] == true || user['emailVerifie'] == true,
      ),
      ControleVerification('Dossier transmis', 'dossier absent', submitted),
      ControleVerification(
        'Tous les documents validés',
        'documents à valider',
        submitted &&
            reviewed is Map &&
            required.every((key) => reviewed[key] == 'valide'),
      ),
      ControleVerification(
        'Personne majeure',
        'personne mineure ou date inconnue',
        birth != null && estMajeur(birth, now),
      ),
      ControleVerification(
        'Pièce en cours de validité',
        'pièce expirée ou date inconnue',
        expiry != null && expiry.isAfter(now),
      ),
      ControleVerification(
        'Numéro de pièce unique',
        numeroDejaUtilise
            ? 'pièce déjà utilisée par un autre compte'
            : 'numéro de pièce inconnu',
        submitted && !numeroDejaUtilise,
      ),
      ControleVerification(
        'Nom conforme au profil',
        'nom différent du profil',
        names.isNotEmpty && names.every(profileName.contains),
        bloquant: false,
      ),
    ];
  }

  static List<ControleVerification> controlesPermis({
    required Map<String, dynamic> user,
    required Map<String, dynamic>? dossier,
    required DateTime now,
  }) {
    final file = dossier ?? const <String, dynamic>{};
    final reviewed = file['controle_permis'];
    final expiry = _date(file['expiration_permis']);
    return [
      ControleVerification(
        'Identité vérifiée',
        'identité à vérifier d’abord',
        user['identityVerified'] == true || user['compteVerifie'] == true,
      ),
      ControleVerification(
        'Recto et verso du permis validés',
        'documents à valider',
        reviewed is Map &&
            documentsPermis.every((key) => reviewed[key] == 'valide'),
      ),
      ControleVerification(
        'Permis en cours de validité',
        'permis expiré ou date inconnue',
        expiry != null && expiry.isAfter(now),
      ),
    ];
  }

  static bool estMajeur(DateTime birth, DateTime now) =>
      !DateTime(birth.year + 18, birth.month, birth.day).isAfter(now);

  static DateTime? _date(dynamic value) =>
      value is Timestamp ? value.toDate() : null;
}

enum DecisionVerification {
  valider('verifie', 'verified'),
  rejeter('rejete', 'rejected'),
  demanderComplement('a_completer', 'incomplete'),
  revoquer('revoque', 'revoked');

  const DecisionVerification(this.statut, this.status);

  final String statut;
  final String status;
}

class ControleVerification {
  const ControleVerification(
    this.libelle,
    this.manque,
    this.ok, {
    this.bloquant = true,
  });

  final String libelle;

  /// Formulation utilisée quand le contrôle échoue.
  final String manque;
  final bool ok;
  final bool bloquant;
}

class DossierIdentite {
  const DossierIdentite({
    required this.nom,
    required this.prenom,
    required this.dateNaissance,
    required this.typePiece,
    required this.numeroPiece,
    required this.expirationPiece,
  });

  final String nom;
  final String prenom;
  final DateTime dateNaissance;
  final String typePiece;
  final String numeroPiece;
  final DateTime expirationPiece;

  String? erreur(DateTime now) {
    if (nom.trim().isEmpty || prenom.trim().isEmpty) {
      return 'Renseignez votre nom et votre prénom.';
    }
    if (!VerificationService.typesPiece.contains(typePiece)) {
      return 'Choisissez un type de pièce.';
    }
    if (VerificationService.normaliserNumero(numeroPiece).length < 5) {
      return 'Le numéro de pièce est invalide.';
    }
    if (!VerificationService.estMajeur(dateNaissance, now)) {
      return 'Vous devez avoir au moins 18 ans.';
    }
    if (!expirationPiece.isAfter(now)) return 'Votre pièce est expirée.';
    return null;
  }
}
