import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:trips/controller/base.dart';
import 'package:trips/controller/message_service.dart';
import 'package:trips/controller/session.dart';

/// Une conversation vue depuis le compte connecté.
class ConversationPreview {
  const ConversationPreview({
    required this.conversation,
    required this.userId,
    required this.lastMessage,
    required this.lastAuthor,
    required this.lastAt,
    required this.unread,
  });

  factory ConversationPreview.from(Map<String, dynamic> data, String userId) {
    String text(String key) => data[key]?.toString() ?? '';
    final at = data['dernier_message_le'];
    return ConversationPreview(
      conversation: TripConversation(
        tripId: text('id_trajet'),
        reservationId: text('id_reservation'),
        driverId: text('id_conducteur'),
        passengerId: text('id_passager'),
        route: text('trajet'),
      ),
      userId: userId,
      lastMessage: text('dernier_message'),
      lastAuthor: text('dernier_auteur'),
      lastAt: at is Timestamp ? at.toDate() : null,
      unread: MessageService.nonLus(data, userId),
    );
  }

  final TripConversation conversation;
  final String userId;
  final String lastMessage;
  final String lastAuthor;

  /// Absent le temps que le serveur date le message.
  final DateTime? lastAt;
  final int unread;

  String get contactId => conversation.driverId == userId
      ? conversation.passengerId
      : conversation.driverId;
  bool get mine => lastAuthor == userId;
}

class IncomingMessage {
  const IncomingMessage(this.preview, this.contactName);

  final ConversationPreview preview;
  final String contactName;
}

/// Surveille les conversations du compte connecté : compteur de messages non
/// lus, liste des conversations et arrivée de nouveaux messages.
class MessageNotifier extends ChangeNotifier {
  MessageNotifier._() {
    TripsSession.instance.addListener(_onSession);
    _onSession();
  }

  static final MessageNotifier instance = MessageNotifier._();

  final _incoming = StreamController<IncomingMessage>.broadcast();
  final _names = <String, Future<String>>{};
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _listener;
  String _uid = '';
  List<ConversationPreview> _conversations = const [];
  bool _loaded = false;
  bool _failed = false;

  /// Conversation affichée à l'écran : ses messages ne sont pas annoncés.
  String? openConversation;

  List<ConversationPreview> get conversations => _conversations;
  bool get loaded => _loaded;
  bool get failed => _failed;
  int get unread => _conversations.fold(
    0,
    (total, item) =>
        item.conversation.id == openConversation ? total : total + item.unread,
  );

  /// Les messages reçus pendant que l'application est ouverte.
  Stream<IncomingMessage> get incoming => _incoming.stream;

  void _onSession() {
    final uid = TripsSession.instance.uid;
    if (uid == _uid) return;
    _uid = uid;
    unawaited(_listener?.cancel());
    _listener = null;
    _conversations = const [];
    _loaded = false;
    _failed = false;
    _names.clear();
    if (uid.isNotEmpty) {
      _listener = Base.firestore
          .collection('conversations')
          .where('participants', arrayContains: uid)
          .snapshots()
          .listen(
            (snapshot) => _onConversations(uid, snapshot),
            onError: (Object error) {
              debugPrint('Conversations indisponibles : $error');
              _failed = true;
              notifyListeners();
            },
          );
    }
    notifyListeners();
  }

  void _onConversations(
    String uid,
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final before = {
      for (final item in _conversations) item.conversation.id: item.unread,
    };
    final first = !_loaded;
    _conversations =
        [
          for (final doc in snapshot.docs)
            ConversationPreview.from(doc.data(), uid),
        ]..sort((a, b) {
          // Un message tout juste envoyé n'a pas encore sa date : il est récent.
          final now = DateTime.now();
          return (b.lastAt ?? now).compareTo(a.lastAt ?? now);
        });
    _loaded = true;
    _failed = false;
    notifyListeners();
    // À l'ouverture, le compteur suffit : on n'annonce que les nouveautés.
    if (first) return;
    for (final item in _conversations) {
      final id = item.conversation.id;
      if (item.mine ||
          item.unread <= (before[id] ?? 0) ||
          id == openConversation) {
        continue;
      }
      unawaited(_announce(uid, item));
    }
  }

  Future<void> _announce(String uid, ConversationPreview item) async {
    final name = await contactName(item.contactId);
    if (uid == _uid) _incoming.add(IncomingMessage(item, name));
  }

  /// Nom d'un interlocuteur, lu une seule fois.
  Future<String> contactName(String userId) => _names[userId] ??= () async {
    try {
      final snapshot = await Base.firestore
          .collection('profils')
          .doc(userId)
          .get();
      final name = snapshot.data()?['name']?.toString().trim() ?? '';
      if (name.isNotEmpty) return name;
    } on FirebaseException catch (error) {
      debugPrint('Nom indisponible : ${error.code}');
      // On retentera au prochain affichage.
      unawaited(_names.remove(userId));
    }
    return 'Votre contact';
  }();
}
