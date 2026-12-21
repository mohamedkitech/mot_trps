import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/message_notifier.dart';
import 'package:trips/controller/message_service.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/controller/session.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/papier/blocs.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/papier/scenes.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/notifications_messages.dart';

/// Les messages entre un conducteur et un passager, attachés à leur trajet.
///
/// Grand écran : la liste à gauche, la conversation à droite. Petit écran :
/// l'une ou l'autre.
class Messagerie extends StatefulWidget {
  const Messagerie({
    super.key,
    this.conversation,
    this.userId,
    this.contactName = '',
  });

  /// Conversation ouverte. Sans elle, la page montre la liste.
  final TripConversation? conversation;
  final String? userId;
  final String contactName;

  static Future<void> ouvrir(
    BuildContext context, {
    required TripConversation conversation,
    required String userId,
    required String contactName,
  }) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Messagerie(
        conversation: conversation,
        userId: userId,
        contactName: contactName,
      ),
    ),
  );

  @override
  State<Messagerie> createState() => _MessagerieState();
}

class _MessagerieState extends State<Messagerie> {
  late TripConversation? _open = widget.conversation;
  late String _name = widget.contactName;

  String get _userId => widget.userId ?? TripsSession.instance.uid;

  Future<void> _select(ConversationPreview preview) async {
    final name = await MessageNotifier.instance.contactName(preview.contactId);
    if (!mounted) return;
    setState(() {
      _open = preview.conversation;
      _name = name;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: TripsSession.instance,
    builder: (context, _) =>
        _userId.isEmpty ? const PageFermee() : _build(context),
  );

  Widget _build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 960;
    final open = _open;
    final thread = open == null
        ? null
        : _Conversation(
            key: ValueKey(open.id),
            conversation: open,
            userId: _userId,
            contactName: _name,
            // Sur petit écran, revenir mène à la liste ou à la page d'avant.
            onBack: wide
                ? null
                : () => Navigator.of(context).canPop()
                      ? Navigator.of(context).pop()
                      : setState(() => _open = null),
          );
    return Scaffold(
      backgroundColor: TripsColors.sage,
      appBar: !wide && thread != null
          ? null
          : buildTripsAppBar(
              context,
              currentRoute: messagesRoute,
              titre: 'Messages',
            ),
      drawer: buildTripsDrawer(context, currentRoute: messagesRoute),
      body: CustomPaint(
        painter: PaperPainter(paintMat, signature: 'tapis'),
        child: SafeArea(
          top: !wide && thread != null,
          child: wide
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(28, 30, 28, 26),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: pageMaxWidth),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 372,
                            child: PaperSheet(
                              padding: EdgeInsets.zero,
                              tape: true,
                              seed: 4,
                              child: _Liste(
                                selected: open?.id,
                                onSelect: _select,
                              ),
                            ),
                          ),
                          const SizedBox(width: 28),
                          Expanded(child: thread ?? const _Choisir()),
                        ],
                      ),
                    ),
                  ),
                )
              : thread ??
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 20, 14, 14),
                      child: PaperSheet(
                        padding: EdgeInsets.zero,
                        tape: true,
                        seed: 4,
                        child: _Liste(selected: null, onSelect: _select),
                      ),
                    ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// La liste
// -----------------------------------------------------------------------------

class _Liste extends StatelessWidget {
  const _Liste({required this.selected, required this.onSelect});

  final String? selected;
  final ValueChanged<ConversationPreview> onSelect;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 26, 22, 0),
        child: Semantics(
          header: true,
          child: Text('Messages', style: TripsType.display(38, height: 1)),
        ),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(horizontal: 22),
        child: CutDivider(height: 34, scissors: true),
      ),
      Expanded(
        child: ListenableBuilder(
          listenable: MessageNotifier.instance,
          builder: (context, _) {
            final notifier = MessageNotifier.instance;
            if (notifier.failed) {
              return const Padding(
                padding: EdgeInsets.all(18),
                child: EtatErreur(
                  'Les conversations ne répondent pas. Vérifiez votre '
                  'connexion, elles reviendront toutes seules.',
                ),
              );
            }
            if (!notifier.loaded) return const Center(child: PaperLoader());
            final items = notifier.conversations;
            if (items.isEmpty) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(22, 6, 22, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Aucun message. Une conversation s’ouvre dès qu’une '
                      'place est réservée : elle relie le passager et le '
                      'conducteur.',
                      style: TextStyle(
                        color: TripsColors.inkSoft,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 18),
                    PaperButton(
                      label: 'Chercher un trajet',
                      onPressed: () => allerA(context, rechercherRoute),
                    ),
                  ],
                ),
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return DecoratedBox(
                  decoration: item.conversation.id == selected
                      ? const PaperBox(
                          color: TripsColors.sageMist,
                          borderRadius: BorderRadius.all(Radius.circular(6)),
                          boxShadow: TripsShadows.soft,
                          seed: 3,
                        )
                      : const BoxDecoration(),
                  child: ConversationTile(item, onTap: () => onSelect(item)),
                );
              },
            );
          },
        ),
      ),
    ],
  );
}

class _Choisir extends StatelessWidget {
  const _Choisir();

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: const EtatVide(
        titre: 'Choisissez une conversation',
        texte:
            'Elles sont à gauche, la plus récente en premier. Chacune '
            'correspond à un trajet et à une personne.',
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// La conversation
// -----------------------------------------------------------------------------

class _Conversation extends StatefulWidget {
  const _Conversation({
    super.key,
    required this.conversation,
    required this.userId,
    required this.contactName,
    required this.onBack,
  });

  final TripConversation conversation;
  final String userId;
  final String contactName;
  final VoidCallback? onBack;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation>
    with SingleTickerProviderStateMixin {
  final _service = MessageService();
  final _controller = TextEditingController();
  final _focus = FocusNode();
  late final _plane = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  StreamSubscription<bool>? _tripListener;

  /// Le trajet est terminé : on relit, on n'écrit plus.
  bool _closed = false;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _messages;
  bool _ready = false;
  bool _sending = false;
  Object? _error;

  /// Messages déjà vus : les suivants se déplient à leur arrivée.
  final _seen = <String>{};
  bool _first = true;

  @override
  void initState() {
    super.initState();
    _enter();
    _subscription = _service
        .conversation(widget.conversation)
        .listen(
          _onConversation,
          onError: (Object error) {
            if (mounted) setState(() => _error = error);
          },
        );
    _tripListener = _service.fermee(widget.conversation.tripId).listen((
      closed,
    ) {
      if (mounted && closed != _closed) setState(() => _closed = closed);
    }, onError: (Object _) {});
  }

  // Les messages de la conversation affichée ne sont pas annoncés.
  void _enter() =>
      MessageNotifier.instance.openConversation = widget.conversation.id;

  @override
  void dispose() {
    final notifier = MessageNotifier.instance;
    if (notifier.openConversation == widget.conversation.id) {
      notifier.openConversation = null;
    }
    unawaited(_subscription?.cancel());
    unawaited(_tripListener?.cancel());
    _controller.dispose();
    _focus.dispose();
    _plane.dispose();
    super.dispose();
  }

  void _onConversation(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    if (!mounted) return;
    setState(() {
      _ready = true;
      // Attendre la confirmation du serveur : les règles refusent la lecture
      // des messages tant que la conversation n'y est pas enregistrée.
      if (snapshot.exists &&
          (_messages != null || !snapshot.metadata.hasPendingWrites)) {
        _messages ??= _service.messages(widget.conversation);
      }
    });
    if (MessageService.nonLus(snapshot.data(), widget.userId) > 0) {
      // Sans gravité en cas d'échec : le compteur sera remis à zéro plus tard.
      _service
          .marquerLue(conversation: widget.conversation, userId: widget.userId)
          .ignore();
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending || _closed) return;
    setState(() => _sending = true);
    if (!reduceMotion(context)) unawaited(_plane.forward(from: 0));
    try {
      await _service.envoyer(
        conversation: widget.conversation,
        senderId: widget.userId,
        texte: text,
      );
      _controller.clear();
    } on StateError catch (error) {
      if (mounted) annoncer(context, error.message, erreur: true);
    } on Object catch (error) {
      if (mounted) {
        annoncer(
          context,
          'Votre message n’est pas parti. Il est toujours dans le champ, '
          'réessayez. (${error is FirebaseException ? error.code : error})',
          erreur: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _focus.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Interlocuteur(
            conversation: widget.conversation,
            userId: widget.userId,
            name: widget.contactName,
            onBack: widget.onBack,
          ),
          Expanded(
            child: ClipRect(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: _buildBody(),
                ),
              ),
            ),
          ),
          _buildComposer(),
        ],
      ),
      // L'avion en papier part du bouton et monte vers la conversation.
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: PaperPainter(repaint: _plane, (canvas, size) {
              final t = _plane.value;
              if (t <= 0 || t >= 1) return;
              final from = Offset(size.width - 44, size.height - 52);
              final to = Offset(size.width * .34, -90);
              final bend = Offset(size.width * .36, size.height * .74);
              Offset at(double t) =>
                  from * ((1 - t) * (1 - t)) +
                  bend * (2 * t * (1 - t)) +
                  to * (t * t);
              final e = Curves.easeInOutSine.transform(t);
              final here = at(e);
              final next = at(math.min(1, e + .01));
              canvas
                ..save()
                ..translate(here.dx, here.dy)
                ..rotate((next - here).direction)
                ..scale(.5 + .5 * interval(t, 0, .18));
              paintPaperPlane(canvas, lift: 8 + 10 * math.sin(t * math.pi));
              canvas.restore();
            }),
          ),
        ),
      ),
    ],
  );

  Widget _buildBody() {
    if (_error != null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: EtatErreur(
            'Cette conversation n’a pas pu être ouverte. Vérifiez votre '
            'connexion, puis revenez dessus.',
          ),
        ),
      );
    }
    if (!_ready) return const Center(child: PaperLoader());
    final messages = _messages;
    if (messages == null) return _Debut(name: widget.contactName);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: messages,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: EtatErreur(
                'Les messages n’ont pas pu être lus. Vérifiez votre '
                'connexion, puis revenez sur cette conversation.',
              ),
            ),
          );
        }
        if (!snapshot.hasData) return const Center(child: PaperLoader());
        final docs = snapshot.data!.docs;
        if (docs.isEmpty) return _Debut(name: widget.contactName);
        final opening = _first;
        _first = false;
        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 20),
          itemCount: docs.length,
          // Un message déjà affiché garde son état quand un autre s'insère.
          findChildIndexCallback: (key) {
            final at = docs.indexWhere((doc) => ValueKey(doc.id) == key);
            return at < 0 ? null : at;
          },
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data();
            final date = dateDe(data['createdAt']) ?? DateTime.now();
            final older = index + 1 < docs.length
                ? docs[index + 1].data()
                : null;
            final previous = older == null
                ? null
                : dateDe(older['createdAt']) ?? DateTime.now();
            final newDay =
                previous == null || !DateUtils.isSameDay(date, previous);
            final mine = data['auteur_id'] == widget.userId;
            final fresh = _seen.add(doc.id) && !opening;
            return Column(
              key: ValueKey(doc.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (newDay) _Jour(date),
                _Bulle(
                  text: texteDe(data['texte']),
                  time: heureMinute(date),
                  mine: mine,
                  seed: doc.id.hashCode % 31,
                  unfold: fresh,
                  // Un même auteur qui enchaîne : pas de nouvelle languette.
                  tail: newDay || older?['auteur_id'] != data['auteur_id'],
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildComposer() => _closed
      ? Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 860),
              child: const NoteScotchee(
                ruban: false,
                icone: Icons.lock_outline_rounded,
                titre: 'Messagerie fermée',
                texte:
                    'Ce trajet est terminé : vous pouvez relire la '
                    'conversation, mais plus y écrire.',
              ),
            ),
          ),
        )
      : _composer();

  Widget _composer() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: PaperSheet(
          seed: 8,
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: MessageService.longueurMax,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: 'Écrire à ${widget.contactName.split(' ').first}',
                    counterText: '',
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              PaperIconButton(
                icon: Icons.send_rounded,
                tooltip: 'Envoyer',
                size: 50,
                color: TripsColors.tomato,
                foreground: TripsColors.card,
                onPressed: _sending ? null : _send,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// En haut de la conversation : la personne et le trajet qui vous relie.
class _Interlocuteur extends StatelessWidget {
  const _Interlocuteur({
    required this.conversation,
    required this.userId,
    required this.name,
    required this.onBack,
  });

  final TripConversation conversation;
  final String userId;
  final String name;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final drives = conversation.driverId == userId;
    final contact = drives ? conversation.passengerId : conversation.driverId;
    final row = Row(
      children: [
        if (onBack != null)
          IconButton(
            tooltip: 'Retour',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded, size: 25),
          ),
        const SizedBox(width: 4),
        Expanded(
          child: LigneMembre(
            id: contact,
            role: name,
            taille: onBack == null ? 54 : 44,
            detail: conversation.route,
          ),
        ),
        const SizedBox(width: 10),
        PaperTag(
          drives ? 'Passager' : 'Conducteur',
          tone: drives ? TagTone.kraft : TagTone.sage,
          hole: false,
        ),
      ],
    );
    return onBack == null
        ? PaperSheet(
            seed: 6,
            padding: const EdgeInsets.fromLTRB(16, 14, 20, 14),
            child: row,
          )
        : HeaderStrip(
            height: 70,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: row,
            ),
          );
  }
}

/// Aucun message encore : deux idées pour commencer.
class _Debut extends StatelessWidget {
  const _Debut({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 220,
            height: 120,
            child: CustomPaint(
              painter: PaperPainter((canvas, size) {
                paintCutLine(canvas, const [
                  Offset(6, 112),
                  Offset(60, 88),
                  Offset(116, 70),
                ], opacity: .5);
                canvas
                  ..translate(150, 52)
                  ..rotate(-.34)
                  ..scale(1.7);
                paintPaperPlane(canvas, lift: 10);
              }, signature: 'avion'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Dites bonjour à ${name.split(' ').first}',
            textAlign: TextAlign.center,
            style: TripsType.display(28, height: 1.06),
          ),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: const Text(
              'Convenez du point de rendez-vous précis, des bagages et d’un '
              'numéro à appeler le jour du départ.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, height: 1.5),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Jour extends StatelessWidget {
  const _Jour(this.date);

  final DateTime date;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      children: [
        const Expanded(child: CutDivider(height: 12)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            majuscule(jourRelatif(date)),
            style: const TextStyle(
              color: TripsColors.ink,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const Expanded(child: CutDivider(height: 12)),
      ],
    ),
  );
}

/// Un message sur son bout de papier. À l'arrivée, il se déplie.
class _Bulle extends StatefulWidget {
  const _Bulle({
    required this.text,
    required this.time,
    required this.mine,
    required this.seed,
    required this.unfold,
    required this.tail,
  });

  final String text;
  final String time;
  final bool mine;
  final int seed;
  final bool unfold;
  final bool tail;

  @override
  State<_Bulle> createState() => _BulleState();
}

class _BulleState extends State<_Bulle> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 640),
    value: widget.unfold ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.unfold) unawaited(_open.forward());
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mine = widget.mine;
    final ink = mine ? TripsColors.card : TripsColors.ink;
    final bubble = CustomPaint(
      painter: PaperPainter((canvas, size) {
        var path = cutPaperPath(
          Offset.zero & size,
          borderRadius: BorderRadius.circular(8),
          seed: widget.seed,
          wobble: 1.6,
        );
        if (widget.tail) {
          final x = mine ? size.width : 0.0;
          final side = mine ? 1.0 : -1.0;
          path = Path.combine(
            PathOperation.union,
            path,
            cutPolygon(
              [
                Offset(x - side * 20, 8),
                Offset(x + side * 11, 3),
                Offset(x - side * 4, 26),
              ],
              seed: widget.seed,
              wobble: .6,
            ),
          );
        }
        paintPaper(
          canvas,
          path,
          mine ? TripsColors.moss : TripsColors.card,
          shadows: TripsShadows.soft,
        );
      }, signature: (mine, widget.seed, widget.tail)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(
              widget.text,
              style: TextStyle(color: ink, fontSize: 16.5, height: 1.42),
            ),
            const SizedBox(height: 2),
            Text(
              widget.time,
              style: TripsType.data(
                12,
                color: mine ? TripsColors.sageMist : TripsColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: math.min(560, MediaQuery.sizeOf(context).width * .78),
        ),
        child: Padding(
          padding: EdgeInsets.only(top: widget.tail ? 12 : 5, bottom: 3),
          child: AnimatedBuilder(
            animation: _open,
            child: bubble,
            builder: (context, child) {
              final t = _open.value;
              if (t >= 1 || reduceMotion(context)) return child!;
              return Opacity(
                opacity: (t * 5).clamp(0, 1),
                child: Transform(
                  alignment: Alignment.topCenter,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0016)
                    ..rotateX((1 - spring(t)) * -1.4),
                  child: child,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Bouton de messagerie d'un billet
// -----------------------------------------------------------------------------

/// « Écrire », avec le nombre de messages non lus sur ce trajet. Sans
/// [passengerId], il couvre tous les passagers.
class BoutonMessagerie extends StatelessWidget {
  const BoutonMessagerie({
    required this.tripId,
    required this.label,
    required this.onPressed,
    this.passengerId,
    this.tone = PaperTone.paper,
    this.expanded = false,
    super.key,
  });

  final String tripId;
  final String label;
  final String? passengerId;
  final PaperTone tone;
  final bool expanded;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: MessageNotifier.instance,
    builder: (context, _) {
      final unread = MessageNotifier.instance.conversations
          .where(
            (item) =>
                item.conversation.tripId == tripId &&
                (passengerId == null ||
                    item.conversation.passengerId == passengerId),
          )
          .fold(0, (total, item) => total + item.unread);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          PaperButton(
            label: label,
            icon: Icons.chat_bubble_outline_rounded,
            tone: tone,
            expanded: expanded,
            onPressed: onPressed,
          ),
          if (unread > 0)
            Positioned(right: -8, top: -10, child: PaperCount(unread)),
        ],
      );
    },
  );
}
