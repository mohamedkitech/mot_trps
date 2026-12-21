import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/modeles.dart';

/// Messagerie privée entre le conducteur et un passager, liée à un trajet.
///
/// Il y a une conversation par couple trajet/passager :
/// `conversations/{idTrajet}_{idPassager}/messages/{idMessage}`.
class MessageService {
  MessageService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? Base.firestore;

  static const longueurMax = 1000;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _conversations =>
      _firestore.collection('conversations');

  Stream<DocumentSnapshot<Map<String, dynamic>>> conversation(
    TripConversation conversation,
  ) => _conversations.doc(conversation.id).snapshots();

  /// Les messages les plus récents d'abord. À n'écouter qu'une fois la
  /// conversation créée : avant cela, les règles refusent la lecture.
  Stream<QuerySnapshot<Map<String, dynamic>>> messages(
    TripConversation conversation,
  ) => _conversations
      .doc(conversation.id)
      .collection('messages')
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots();

  /// Messages non lus par [userId] sur un trajet, par passager.
  Stream<Map<String, int>> nonLusParPassager({
    required String tripId,
    required String userId,
  }) => _conversations
      .where('participants', arrayContains: userId)
      .where('id_trajet', isEqualTo: tripId)
      .snapshots()
      .map(
        (snapshot) => {
          for (final doc in snapshot.docs)
            doc.data()['id_passager'].toString(): nonLus(doc.data(), userId),
        },
      );

  /// Vrai quand le trajet est terminé ou annulé : la conversation se lit
  /// encore, mais on ne peut plus y écrire.
  Stream<bool> fermee(String tripId) => _firestore
      .collection('annonces')
      .doc(tripId)
      .snapshots()
      .map((doc) => conversationFermee(doc.data()));

  static bool conversationFermee(Map<String, dynamic>? trip) {
    if (trip == null) return false;
    final current = Trajet('', trip);
    return current.termine || current.annule;
  }

  static int nonLus(Map<String, dynamic>? data, String userId) {
    if (data == null) return 0;
    final value = data[_unreadField(isDriver: data['id_conducteur'] == userId)];
    return value is num ? value.toInt() : 0;
  }

  Future<void> envoyer({
    required TripConversation conversation,
    required String senderId,
    required String texte,
  }) async {
    final text = texte.trim();
    if (text.isEmpty) return;
    if (text.length > longueurMax) {
      throw StateError('Le message dépasse $longueurMax caractères.');
    }
    if (senderId != conversation.driverId &&
        senderId != conversation.passengerId) {
      throw StateError('Vous ne participez pas à cette conversation.');
    }
    final trip = await _firestore
        .collection('annonces')
        .doc(conversation.tripId)
        .get();
    if (conversationFermee(trip.data())) {
      throw StateError('Ce trajet est terminé : la messagerie est fermée.');
    }
    final reference = _conversations.doc(conversation.id);
    final batch = _firestore.batch()
      ..set(reference, {
        'id_trajet': conversation.tripId,
        'id_reservation': conversation.reservationId,
        'id_conducteur': conversation.driverId,
        'id_passager': conversation.passengerId,
        'participants': [conversation.driverId, conversation.passengerId],
        'trajet': conversation.route,
        'dernier_message': text,
        'dernier_auteur': senderId,
        'dernier_message_le': FieldValue.serverTimestamp(),
        _unreadField(isDriver: senderId != conversation.driverId):
            FieldValue.increment(1),
      }, SetOptions(merge: true))
      ..set(reference.collection('messages').doc(), {
        'auteur_id': senderId,
        'texte': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
    await batch.commit();
  }

  Future<void> marquerLue({
    required TripConversation conversation,
    required String userId,
  }) => _conversations.doc(conversation.id).update({
    _unreadField(isDriver: userId == conversation.driverId): 0,
  });

  static String _unreadField({required bool isDriver}) =>
      isDriver ? 'non_lus_conducteur' : 'non_lus_passager';
}

class TripConversation {
  const TripConversation({
    required this.tripId,
    required this.reservationId,
    required this.driverId,
    required this.passengerId,
    required this.route,
  });

  final String tripId;
  final String reservationId;
  final String driverId;
  final String passengerId;
  final String route;

  String get id => '${tripId}_$passengerId';
}
