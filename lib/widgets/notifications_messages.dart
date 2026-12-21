import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/avis_service.dart';
import 'package:trips/controller/espace_membre.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/controller/message_notifier.dart';
import 'package:trips/controller/notification_navigateur.dart';
import 'package:trips/dashboard/app_drawer.dart';
import 'package:trips/dashboard/messagerie.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';
import 'package:trips/widgets/avis.dart';
import 'package:trips/widgets/membre.dart';
import 'package:trips/widgets/navigation.dart';
import 'package:trips/widgets/trips_footer.dart';

/// Notifications : la cloche et son compteur, la liste des conversations, et
/// les notes qui tombent quand un message arrive ou qu'un voyage se termine.

/// Ouvre la conversation depuis n'importe où dans l'application.
Future<void> ouvrirConversation(ConversationPreview preview) async {
  final name = await MessageNotifier.instance.contactName(preview.contactId);
  final context = tripsNavigatorKey.currentContext;
  if (context == null || !context.mounted) return;
  await Messagerie.ouvrir(
    context,
    conversation: preview.conversation,
    userId: preview.userId,
    contactName: name,
  );
}

/// « à l'instant », « 14:05 », « hier », « 12/11 ».
String momentMessage(DateTime? date, {DateTime? now}) {
  final today = now ?? DateTime.now();
  if (date == null || today.difference(date).inMinutes < 1) {
    return 'à l’instant';
  }
  String two(int value) => value.toString().padLeft(2, '0');
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(date.year, date.month, date.day)).inDays;
  if (days <= 0) return '${two(date.hour)}:${two(date.minute)}';
  if (days == 1) return 'hier';
  return '${two(date.day)}/${two(date.month)}';
}

// -----------------------------------------------------------------------------
// Cloche
// -----------------------------------------------------------------------------

class MessageBell extends StatefulWidget {
  const MessageBell({super.key, this.size = 44, this.panelTop = 84});

  final double size;
  final double panelTop;

  @override
  State<MessageBell> createState() => _MessageBellState();
}

class _MessageBellState extends State<MessageBell>
    with SingleTickerProviderStateMixin {
  late final _swing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  late int _unread = MessageNotifier.instance.unread;

  @override
  void initState() {
    super.initState();
    MessageNotifier.instance.addListener(_onChange);
  }

  @override
  void dispose() {
    MessageNotifier.instance.removeListener(_onChange);
    _swing.dispose();
    super.dispose();
  }

  void _onChange() {
    final unread = MessageNotifier.instance.unread;
    if (unread == _unread) return;
    if (unread > _unread && !reduceMotion(context)) _swing.forward(from: 0);
    setState(() => _unread = unread);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _swing,
    builder: (context, child) {
      final t = _swing.value;
      return Transform.rotate(
        alignment: const Alignment(0, -1.2),
        angle: t == 0 || t == 1
            ? 0
            : math.sin(t * math.pi * 7) * .34 * (1 - t) * (1 - t),
        child: child,
      );
    },
    child: PaperIconButton(
      icon: _unread > 0
          ? Icons.mark_chat_unread_outlined
          : Icons.chat_bubble_outline_rounded,
      tooltip: _unread > 0
          ? '$_unread message${_unread > 1 ? 's' : ''} non '
                'lu${_unread > 1 ? 's' : ''}'
          : 'Messages',
      badge: _unread,
      size: widget.size,
      onPressed: () => showPaperPanel<void>(
        context,
        label: 'les messages',
        top: widget.panelTop,
        builder: (_) => const MessagePanel(),
      ),
    ),
  );
}

// -----------------------------------------------------------------------------
// Liste des conversations
// -----------------------------------------------------------------------------

class MessagePanel extends StatelessWidget {
  const MessagePanel({super.key});

  @override
  Widget build(BuildContext context) => PaperSheet(
    padding: EdgeInsets.zero,
    shadows: TripsShadows.lifted,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 10, 8),
          child: Row(
            children: [
              Expanded(child: Text('Messages', style: TripsType.display(27))),
              CutLink(
                label: 'Tout voir',
                onTap: () {
                  final navigator = Navigator.of(context)..pop();
                  allerA(navigator.context, messagesRoute);
                },
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20),
          child: CutDivider(height: 12),
        ),
        Flexible(
          child: ListenableBuilder(
            listenable: MessageNotifier.instance,
            builder: (context, _) {
              final notifier = MessageNotifier.instance;
              if (notifier.failed) {
                return const _PanelNote(
                  'Les conversations ne répondent pas. Vérifiez votre '
                  'connexion, elles reviendront toutes seules.',
                );
              }
              if (!notifier.loaded) {
                return const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(child: PaperLoader()),
                );
              }
              final items = notifier.conversations;
              if (items.isEmpty) {
                return const _PanelNote(
                  'Aucun message. Une conversation s’ouvre dès qu’une place '
                  'est réservée : elle relie le passager et le conducteur.',
                );
              }
              return ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                itemCount: items.length,
                itemBuilder: (context, index) => ConversationTile(
                  items[index],
                  onTap: () {
                    Navigator.of(context).pop();
                    unawaited(ouvrirConversation(items[index]));
                  },
                ),
              );
            },
          ),
        ),
        const _BrowserPermission(),
      ],
    ),
  );
}

class _PanelNote extends StatelessWidget {
  const _PanelNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
    child: Text(text, style: const TextStyle(height: 1.5)),
  );
}

/// Une conversation : qui, quel trajet, le dernier message.
class ConversationTile extends StatefulWidget {
  const ConversationTile(this.preview, {super.key, required this.onTap});

  final ConversationPreview preview;
  final VoidCallback onTap;

  @override
  State<ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends State<ConversationTile> {
  late Future<String> _name;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ConversationTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preview.contactId != widget.preview.contactId) _load();
  }

  void _load() =>
      _name = MessageNotifier.instance.contactName(widget.preview.contactId);

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    final unread = preview.unread > 0;
    return FutureBuilder<String>(
      future: _name,
      builder: (context, snapshot) {
        final name = snapshot.data ?? '';
        return Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(TripsRadii.md),
            hoverColor: TripsColors.greenTint,
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
              child: Row(
                children: [
                  PaperAvatar(name, size: 44),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                name.isEmpty ? '…' : name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: TripsColors.ink,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              momentMessage(preview.lastAt),
                              style: TripsType.data(
                                12,
                                color: unread
                                    ? TripsColors.tomatoDark
                                    : TripsColors.muted,
                              ),
                            ),
                          ],
                        ),
                        if (preview.conversation.route.isNotEmpty)
                          Text(
                            preview.conversation.route,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: TripsColors.muted,
                              fontSize: 13,
                            ),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          '${preview.mine ? 'Vous : ' : ''}'
                          '${preview.lastMessage}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: unread
                                ? TripsColors.ink
                                : TripsColors.inkSoft,
                            fontSize: 14.5,
                            fontWeight: unread
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (unread) ...[
                    const SizedBox(width: 10),
                    PaperCount(preview.unread),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Propose les notifications du navigateur, pour être prévenu même quand
/// l'onglet est caché.
class _BrowserPermission extends StatefulWidget {
  const _BrowserPermission();

  @override
  State<_BrowserPermission> createState() => _BrowserPermissionState();
}

class _BrowserPermissionState extends State<_BrowserPermission> {
  EtatNotification _state = etatNotification;

  Future<void> _ask() async {
    final state = await demanderNotification();
    if (mounted) setState(() => _state = state);
  }

  @override
  Widget build(BuildContext context) {
    if (_state == EtatNotification.indisponible) return const SizedBox.shrink();
    final text = switch (_state) {
      EtatNotification.accordee =>
        'Vous serez prévenu même si cet onglet est caché.',
      EtatNotification.refusee =>
        'Votre navigateur bloque les notifications de ce site. Vous pouvez '
            'les autoriser depuis le cadenas de la barre d’adresse.',
      _ => 'Être prévenu même quand cet onglet est caché ?',
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 11, 11, 11),
        decoration: PaperBox(
          color: TripsColors.greenTint,
          borderRadius: BorderRadius.circular(TripsRadii.md),
        ),
        child: Row(
          children: [
            Icon(
              switch (_state) {
                EtatNotification.accordee =>
                  Icons.notifications_active_outlined,
                EtatNotification.refusee => Icons.notifications_off_outlined,
                _ => Icons.notifications_none_rounded,
              },
              size: 20,
              color: TripsColors.moss,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  color: TripsColors.inkSoft,
                  fontSize: 13.5,
                  height: 1.4,
                ),
              ),
            ),
            if (_state == EtatNotification.aDemander) ...[
              const SizedBox(width: 10),
              PaperButton(
                label: 'Activer',
                tone: PaperTone.sage,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                onPressed: _ask,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Notes qui tombent
// -----------------------------------------------------------------------------

/// Enveloppe l'application : compteur dans le titre de l'onglet, une note de
/// papier à chaque message reçu, et une invitation à donner son avis quand un
/// voyage se termine.
class NotificationHost extends StatefulWidget {
  const NotificationHost({super.key, required this.child});

  final Widget child;

  @override
  State<NotificationHost> createState() => _NotificationHostState();
}

/// Une note affichée. [groupe] : une nouvelle note du même groupe la remplace.
typedef _Note = ({int id, String groupe, Widget Function(int id) bloc});

class _NotificationHostState extends State<NotificationHost> {
  static const _visible = 3;

  late final StreamSubscription<IncomingMessage> _listener;
  final _notes = <_Note>[];

  /// Voyages vus avant leur arrivée. Seuls ceux-là donnent lieu à une
  /// invitation : ouvrir le site ne rappelle pas les trajets d'hier.
  final _voyages = <String>{};
  String _uid = '';
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    _listener = MessageNotifier.instance.incoming.listen(_onMessage);
    EspaceMembre.instance.addListener(_onEspace);
  }

  @override
  void dispose() {
    unawaited(_listener.cancel());
    EspaceMembre.instance.removeListener(_onEspace);
    super.dispose();
  }

  void _add(String groupe, Widget Function(int id) bloc) => setState(() {
    _notes
      ..removeWhere((note) => note.groupe == groupe)
      ..add((id: _nextId++, groupe: groupe, bloc: bloc));
    if (_notes.length > _visible) _notes.removeAt(0);
  });

  void _remove(int id) {
    if (!mounted) return;
    setState(() => _notes.removeWhere((note) => note.id == id));
  }

  void _onMessage(IncomingMessage message) {
    final preview = message.preview;
    void open() => unawaited(ouvrirConversation(preview));
    notifierNavigateur(
      titre: message.contactName,
      texte: preview.lastMessage,
      groupe: preview.conversation.id,
      onClick: open,
    );
    _add(
      preview.conversation.id,
      (id) => NotePapier(
        key: ValueKey(id),
        nom: message.contactName,
        texte: preview.lastMessage,
        action: 'Répondre',
        annonce: 'Nouveau message de ${message.contactName}',
        onClose: () => _remove(id),
        onOpen: () {
          _remove(id);
          open();
        },
      ),
    );
  }

  void _onEspace() {
    final espace = EspaceMembre.instance;
    if (espace.uid != _uid) {
      _uid = espace.uid;
      _voyages.clear();
      if (_notes.isNotEmpty) setState(_notes.clear);
    }
    for (final resa in espace.billets) {
      if (resa.active) _voyages.add('${resa.trajetId}-${resa.conducteurId}');
    }
    for (final avis in espace.avisADonner) {
      if (avis.cibleConduisait && _voyages.remove(avis.cle)) _inviter(avis);
    }
  }

  /// Le voyage vient de se terminer : on propose au passager de le noter tout
  /// de suite. Le conducteur, lui, a déjà sa feuille d'arrivée.
  void _inviter(AvisAFaire avis) => _add(
    'avis-${avis.trajetId}',
    (id) => SuiviEspace(
      key: ValueKey(id),
      builder: (context, espace) => NotePapier(
        nom: espace.membre(avis.cibleId).nomOu('Conducteur'),
        texte: '${avis.route}, c’est fait. Comment s’est passé le voyage ?',
        action: 'Donner mon avis',
        annonce: 'Voyage terminé',
        duree: const Duration(seconds: 15),
        couleur: TripsColors.kraftSoft,
        onClose: () => _remove(id),
        onOpen: () {
          _remove(id);
          final context = tripsNavigatorKey.currentContext;
          if (context != null) unawaited(noter(context, avis));
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return ListenableBuilder(
      listenable: MessageNotifier.instance,
      builder: (context, child) {
        final unread = MessageNotifier.instance.unread;
        return Title(
          title: unread > 0 ? '($unread) YaPlace' : 'YaPlace',
          color: TripsColors.sage,
          child: child!,
        );
      },
      child: Stack(
        children: [
          widget.child,
          Positioned(
            top: compact ? 74 : 92,
            right: compact ? 12 : 28,
            left: compact ? 12 : null,
            width: compact ? null : 372,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [for (final note in _notes) note.bloc(note.id)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Une note scotchée : elle tombe, reste quelques secondes, puis s'envole. Le
/// pointeur posé dessus la retient.
class NotePapier extends StatefulWidget {
  const NotePapier({
    super.key,
    required this.nom,
    required this.texte,
    required this.action,
    required this.annonce,
    required this.onClose,
    required this.onOpen,
    this.duree = const Duration(seconds: 7),
    this.couleur = TripsColors.card,
  });

  final String nom;
  final String texte;

  /// Ce que fait un clic sur la note.
  final String action;

  /// Lu par les lecteurs d'écran à l'arrivée de la note.
  final String annonce;
  final VoidCallback onClose;
  final VoidCallback onOpen;
  final Duration duree;
  final Color couleur;

  @override
  State<NotePapier> createState() => _NotePapierState();
}

class _NotePapierState extends State<NotePapier>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
    reverseDuration: const Duration(milliseconds: 240),
  )..forward();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  void _arm() => _timer = Timer(widget.duree, _leave);

  Future<void> _leave() async {
    _timer?.cancel();
    if (!mounted) return;
    await _controller.reverse().orCancel.catchError((Object _) {});
    if (mounted) widget.onClose();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final note = Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: PaperSheet(
        tape: true,
        color: widget.couleur,
        shadows: TripsShadows.lifted,
        padding: const EdgeInsets.fromLTRB(16, 18, 10, 12),
        semanticLabel: widget.annonce,
        onTap: widget.onOpen,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PaperAvatar(widget.nom, size: 42),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.nom,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: TripsType.family,
                      color: TripsColors.ink,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    insecable(widget.texte),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: TripsType.family,
                      color: TripsColors.inkSoft,
                      fontSize: 14.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.action,
                    style: const TextStyle(
                      fontFamily: TripsType.family,
                      color: TripsColors.tomatoDark,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            // Pas d'infobulle ici : la note vit hors du navigateur de pages.
            Semantics(
              button: true,
              label: 'Fermer la notification',
              child: InkResponse(
                radius: 20,
                onTap: _leave,
                child: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(
                    Icons.close_rounded,
                    size: 19,
                    color: TripsColors.muted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Semantics(
      liveRegion: true,
      child: MouseRegion(
        onEnter: (_) => _timer?.cancel(),
        onExit: (_) => _arm(),
        child: AnimatedBuilder(
          animation: _controller,
          child: note,
          builder: (context, child) {
            final t = _controller.value;
            if (reduceMotion(context)) return Opacity(opacity: t, child: child);
            final leaving = _controller.status == AnimationStatus.reverse;
            final s = leaving ? t : Curves.elasticOut.transform(t);
            return Opacity(
              opacity: (t * 4).clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(leaving ? 60 * (1 - t) : 0, -70 * (1 - s)),
                child: Transform.rotate(
                  alignment: Alignment.topCenter,
                  angle: (1 - s) * (leaving ? -.12 : .16) - .008,
                  child: child,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
