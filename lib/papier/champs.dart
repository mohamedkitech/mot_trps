import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/formats.dart';
import 'package:trips/papier/decor.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/theme/trips_theme.dart';

/// Les champs de formulaire. La saisie de texte utilise le `TextFormField` du
/// thème ; voici ce qui lui manque : choisir, dater, cocher, recopier un code.

/// Cadre commun aux champs qu'on ouvre d'un clic.
class _Cadre extends StatelessWidget {
  const _Cadre({
    required this.label,
    required this.text,
    required this.trailing,
    this.icon,
    this.hint,
    this.error,
    this.enabled = true,
  });

  final String label;
  final String? text;
  final String? hint;
  final String? error;
  final IconData? icon;
  final IconData trailing;
  final bool enabled;

  @override
  Widget build(BuildContext context) => InputDecorator(
    isEmpty: text == null && hint == null,
    decoration: InputDecoration(
      labelText: label,
      errorText: error,
      errorMaxLines: 3,
      enabled: enabled,
      prefixIcon: icon == null ? null : Icon(icon, size: 21),
      suffixIcon: Icon(trailing, size: 22),
    ),
    child: text == null && hint == null
        ? null
        : Text(
            text ?? hint!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: text == null || !enabled
                  ? TripsColors.muted
                  : TripsColors.ink,
              fontSize: 16,
              height: 1.4,
              fontWeight: text == null ? FontWeight.w400 : FontWeight.w600,
            ),
          ),
  );
}

/// Une liste de choix. Le menu se déplie sous le champ, à la même largeur.
class PaperSelect<T> extends StatelessWidget {
  const PaperSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
    this.hint,
    this.validator,
  });

  final String label;

  /// `null` tant que rien n'est choisi.
  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T>? onChanged;
  final IconData? icon;
  final String? hint;

  /// Reçoit la valeur choisie. Fonctionne dans un `Form`.
  final String? Function(T? value)? validator;

  @override
  Widget build(BuildContext context) => FormField<T>(
    initialValue: value,
    // La valeur vient toujours de la page, jamais d'une copie du formulaire.
    validator: (_) => validator?.call(value),
    builder: (field) => LayoutBuilder(
      builder: (context, constraints) {
        final enabled = onChanged != null && items.isNotEmpty;
        String? shown;
        for (final (item, text) in items) {
          if (item == value) shown = text;
        }
        return PopupMenuButton<T>(
          enabled: enabled,
          tooltip: '',
          position: PopupMenuPosition.under,
          initialValue: value,
          constraints: BoxConstraints(
            minWidth: constraints.maxWidth,
            maxWidth: constraints.maxWidth,
            maxHeight: 380,
          ),
          onSelected: (item) {
            onChanged?.call(item);
            field.didChange(item);
          },
          itemBuilder: (_) => [
            for (final (item, text) in items)
              PopupMenuItem<T>(
                value: item,
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: TripsColors.ink,
                    fontSize: 16,
                    height: 1.3,
                    fontWeight: item == value
                        ? FontWeight.w800
                        : FontWeight.w500,
                  ),
                ),
              ),
          ],
          child: _Cadre(
            label: label,
            text: shown,
            hint: hint,
            icon: icon,
            error: field.errorText,
            enabled: enabled,
            trailing: Icons.expand_more_rounded,
          ),
        );
      },
    ),
  );
}

/// Une date, choisie sur un calendrier.
class PaperDate extends StatelessWidget {
  const PaperDate({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.first,
    this.last,
    this.initial,
    this.hint,
    this.icon = Icons.calendar_today_outlined,
    this.help,
    this.validator,
    this.onClear,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime>? onChanged;
  final DateTime? first;
  final DateTime? last;

  /// Mois ouvert quand rien n'est choisi.
  final DateTime? initial;
  final String? hint;
  final IconData icon;

  /// Titre du calendrier.
  final String? help;
  final String? Function(DateTime? value)? validator;

  /// Présent : une croix efface la date.
  final VoidCallback? onClear;

  Future<void> _pick(
    BuildContext context,
    FormFieldState<DateTime> field,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final from = first ?? today;
    final to = last ?? today.add(const Duration(days: 365));
    var open = value ?? initial ?? today;
    if (open.isBefore(from)) open = from;
    if (open.isAfter(to)) open = to;
    final picked = await showDatePicker(
      context: context,
      initialDate: open,
      firstDate: from,
      lastDate: to,
      helpText: help ?? label,
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (picked == null) return;
    onChanged?.call(picked);
    field.didChange(picked);
  }

  @override
  Widget build(BuildContext context) => FormField<DateTime>(
    initialValue: value,
    validator: (_) => validator?.call(value),
    builder: (field) => Stack(
      alignment: Alignment.centerRight,
      children: [
        Semantics(
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(TripsRadii.sm),
            onTap: onChanged == null ? null : () => _pick(context, field),
            child: _Cadre(
              label: label,
              text: value == null ? null : dateLongue(value),
              hint: hint,
              icon: icon,
              error: field.errorText,
              enabled: onChanged != null,
              trailing: value != null && onClear != null
                  ? Icons.close_rounded
                  : Icons.expand_more_rounded,
            ),
          ),
        ),
        if (value != null && onClear != null)
          SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              tooltip: 'Effacer la date',
              onPressed: onClear,
              // L'icône est déjà dessinée par le cadre.
              icon: const SizedBox.shrink(),
            ),
          ),
      ],
    ),
  );
}

/// Met en forme une date tapée au clavier : « 05031998 » s'écrit
/// « 05/03/1998 », et « 5/3/1998 » reçoit ses zéros.
class FormatDate extends TextInputFormatter {
  const FormatDate();

  static final _separator = RegExp(r'[/.\-\s]');

  static String _digits(String text) => text.replaceAll(RegExp(r'\D'), '');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = _digits(newValue.text);
    if (newValue.text.length > oldValue.text.length) {
      // Une barre tapée après un seul chiffre : le jour ou le mois est fini.
      final parts = newValue.text.split(_separator);
      digits = [
        for (final (i, part) in parts.indexed)
          i < 2 && i < parts.length - 1 && _digits(part).length == 1
              ? '0${_digits(part)}'
              : _digits(part),
      ].join();
    }
    if (digits.length > 8) digits = digits.substring(0, 8);
    final text = [
      digits.substring(0, math.min(2, digits.length)),
      if (digits.length > 2) digits.substring(2, math.min(4, digits.length)),
      if (digits.length > 4) digits.substring(4),
    ].join('/');
    // Le curseur reste derrière le chiffre qu'il suivait.
    final cursor = newValue.selection.extentOffset;
    if (cursor < 0 || cursor >= newValue.text.length) {
      return TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    }
    final before = _digits(newValue.text.substring(0, cursor)).length;
    final offset = before + (before > 4 ? 2 : (before > 2 ? 1 : 0));
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: math.min(offset, text.length)),
    );
  }
}

/// Une heure, choisie sur un cadran.
class PaperHeure extends StatelessWidget {
  const PaperHeure({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.validator,
  });

  final String label;
  final TimeOfDay? value;
  final ValueChanged<TimeOfDay>? onChanged;
  final String? hint;
  final String? Function(TimeOfDay? value)? validator;

  static String texte(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => FormField<TimeOfDay>(
    initialValue: value,
    validator: (_) => validator?.call(value),
    builder: (field) => Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(TripsRadii.sm),
        onTap: onChanged == null
            ? null
            : () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: value ?? const TimeOfDay(hour: 7, minute: 0),
                  helpText: label,
                  cancelText: 'Annuler',
                  confirmText: 'Choisir',
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(alwaysUse24HourFormat: true),
                    child: child!,
                  ),
                );
                if (picked == null) return;
                onChanged!(picked);
                field.didChange(picked);
              },
        child: _Cadre(
          label: label,
          text: value == null ? null : texte(value!),
          hint: hint,
          icon: Icons.schedule_rounded,
          error: field.errorText,
          enabled: onChanged != null,
          trailing: Icons.expand_more_rounded,
        ),
      ),
    ),
  );
}

/// Une ligne et son nombre : on l'écrit, ou on touche moins et plus.
class PaperNombre extends StatefulWidget {
  const PaperNombre({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.icon,
    this.min = 0,
    this.max = 20,
  });

  final String label;
  final IconData? icon;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<PaperNombre> createState() => _PaperNombreState();
}

class _PaperNombreState extends State<PaperNombre> {
  late final _text = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(PaperNombre old) {
    super.didUpdateWidget(old);
    // Le nombre a changé ailleurs : « Aucun bagage », ou moins et plus.
    final shown = int.tryParse(_text.text);
    if (shown != widget.value && !(shown == null && _focus.hasFocus)) {
      _write(widget.value);
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _write(int value) => _text.value = TextEditingValue(
    text: '$value',
    selection: TextSelection.collapsed(offset: '$value'.length),
  );

  /// Touché : tout est sélectionné, on écrit par-dessus. Quitté vide : le
  /// dernier nombre revient.
  void _onFocus() {
    if (_focus.hasFocus) {
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    } else {
      _write(widget.value);
    }
  }

  void _typed(String text) {
    final typed = int.tryParse(text);
    if (typed == null) return;
    final value = typed.clamp(widget.min, widget.max);
    if (value != typed) _write(value);
    if (value != widget.value) widget.onChanged(value);
  }

  void _step(int by) {
    final value = (widget.value + by).clamp(widget.min, widget.max);
    _write(value);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
    child: Row(
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 22, color: TripsColors.ink),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: ExcludeSemantics(
            child: Text(
              widget.label,
              style: const TextStyle(
                color: TripsColors.ink,
                fontSize: 16,
                height: 1.3,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        PaperIconButton(
          icon: Icons.remove_rounded,
          tooltip: 'Moins',
          onPressed: widget.value > widget.min ? () => _step(-1) : null,
        ),
        SizedBox(
          width: 60,
          child: Semantics(
            label: widget.label,
            child: TextField(
              controller: _text,
              focusNode: _focus,
              onChanged: _typed,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(2),
              ],
              style: TripsType.display(26, height: 1.1),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ),
        PaperIconButton(
          icon: Icons.add_rounded,
          tooltip: 'Plus',
          onPressed: widget.value < widget.max ? () => _step(1) : null,
        ),
      ],
    ),
  );
}

/// Oui ou non : une languette de papier qui glisse dans sa fente.
class PaperToggle extends StatelessWidget {
  const PaperToggle({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.detail,
    this.icon,
  });

  final String label;
  final String? detail;
  final IconData? icon;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: value,
    label: label,
    excludeSemantics: true,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    child: InkWell(
      borderRadius: BorderRadius.circular(TripsRadii.sm),
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 22, color: TripsColors.ink),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: TripsColors.ink,
                      fontSize: 16,
                      height: 1.3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (detail != null)
                    Text(
                      detail!,
                      style: const TextStyle(
                        color: TripsColors.muted,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            TweenAnimationBuilder<double>(
              tween: Tween(end: value ? 1 : 0),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : TripsDurations.medium,
              curve: Curves.easeOutBack,
              builder: (context, t, _) => CustomPaint(
                size: const Size(56, 32),
                painter: PaperPainter((canvas, size) {
                  final slot = cutPaperPath(
                    (Offset.zero & size).deflate(2),
                    borderRadius: BorderRadius.circular(6),
                    seed: 3,
                    wobble: .8,
                  );
                  final on = t.clamp(0.0, 1.0);
                  canvas.drawPath(
                    slot,
                    Paint()
                      ..color = Color.lerp(
                        TripsColors.line,
                        TripsColors.sageMid,
                        on,
                      )!,
                  );
                  paintInnerShadow(canvas, slot, Offset.zero & size, depth: .7);
                  PaperPen(canvas).rect(
                    Rect.fromLTWH(4 + 24 * t, 1, 26, size.height - 3),
                    onChanged == null ? TripsColors.lineSoft : TripsColors.card,
                    radius: 4,
                    lift: 3,
                    seed: 5,
                  );
                }, signature: (t, onChanged == null)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Une case à cocher. La coche se découpe d'un geste.
class PaperCheck extends StatelessWidget {
  const PaperCheck({
    super.key,
    required this.value,
    required this.onChanged,
    required this.child,
    required this.label,
    this.error = false,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// Le texte à côté de la case. Il peut contenir des liens.
  final Widget child;

  /// Ce qu'on coche, pour les lecteurs d'écran.
  final String label;
  final bool error;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        checked: value,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(TripsRadii.sm),
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value ? 1 : 0),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : TripsDurations.medium,
              curve: Curves.easeOutCubic,
              builder: (context, t, _) => CustomPaint(
                size: const Size(28, 28),
                painter: PaperPainter((canvas, size) {
                  final box = cutPaperPath(
                    (Offset.zero & size).deflate(1),
                    borderRadius: BorderRadius.circular(4),
                    seed: 4,
                    wobble: .8,
                  );
                  paintPaper(
                    canvas,
                    box,
                    Color.lerp(const Color(0xFFEFECE1), TripsColors.moss, t)!,
                    lift: 1.5,
                  );
                  if (error && t < .5) {
                    canvas.drawPath(
                      box,
                      Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 2
                        ..color = TripsColors.danger,
                    );
                  }
                  if (t <= 0) return;
                  final tick = Path()
                    ..moveTo(6.5, 14.5)
                    ..lineTo(12, 20)
                    ..lineTo(22, 8);
                  for (final metric in tick.computeMetrics()) {
                    canvas.drawPath(
                      metric.extractPath(0, metric.length * t),
                      Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeWidth = 3.4
                        ..strokeCap = StrokeCap.round
                        ..strokeJoin = StrokeJoin.round
                        ..color = TripsColors.card,
                    );
                  }
                }, signature: (t, error)),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Padding(padding: const EdgeInsets.only(top: 7), child: child),
      ),
    ],
  );
}

/// Un code à recopier : chaque chiffre tombe sur son carré de papier.
class PaperCode extends StatefulWidget {
  const PaperCode({
    super.key,
    required this.controller,
    required this.onCompleted,
    this.length = 6,
    this.enabled = true,
    this.label = 'Code reçu par SMS',
  });

  final TextEditingController controller;

  /// Appelé dès que le dernier chiffre est saisi.
  final VoidCallback onCompleted;
  final int length;
  final bool enabled;
  final String label;

  @override
  State<PaperCode> createState() => _PaperCodeState();
}

class _PaperCodeState extends State<PaperCode> {
  final _focus = FocusNode();
  int _before = 0;

  @override
  void initState() {
    super.initState();
    _before = widget.controller.text.length;
    widget.controller.addListener(_onChange);
    _focus.addListener(_refresh);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChange);
    _focus
      ..removeListener(_refresh)
      ..dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  void _onChange() {
    final length = widget.controller.text.length;
    if (length == _before) return;
    _before = length;
    setState(() {});
    if (length == widget.length) widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 10.0;
      final side = math.min(
        62.0,
        (constraints.maxWidth - gap * (widget.length - 1)) / widget.length,
      );
      final text = widget.controller.text;
      return SizedBox(
        height: side * 1.22,
        width: side * widget.length + gap * (widget.length - 1),
        child: Stack(
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < widget.length; i++) ...[
                    if (i > 0) const SizedBox(width: gap),
                    _Chiffre(
                      side: side,
                      seed: i,
                      digit: i < text.length ? text[i] : null,
                      active:
                          _focus.hasFocus &&
                          i == math.min(text.length, widget.length - 1),
                    ),
                  ],
                ],
              ),
            ),
            // Le vrai champ est posé dessus, invisible : le clavier, le
            // collage et la proposition du code par le téléphone marchent.
            Positioned.fill(
              child: Semantics(
                label: widget.label,
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  enabled: widget.enabled,
                  autofocus: true,
                  showCursor: false,
                  enableInteractiveSelection: false,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(widget.length),
                  ],
                  style: const TextStyle(
                    color: Colors.transparent,
                    fontSize: 20,
                  ),
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Chiffre extends StatelessWidget {
  const _Chiffre({
    required this.side,
    required this.seed,
    required this.digit,
    required this.active,
  });

  final double side;
  final int seed;
  final String? digit;
  final bool active;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: TripsDurations.fast,
    width: side,
    height: side * 1.22,
    alignment: Alignment.center,
    transform: Matrix4.translationValues(0, active ? -3 : 0, 0),
    decoration: PaperBox(
      color: digit != null
          ? TripsColors.kraftSoft
          : active
          ? TripsColors.card
          : const Color(0xFFEFECE1),
      borderRadius: BorderRadius.circular(5),
      boxShadow: active ? TripsShadows.card : TripsShadows.soft,
      border: active ? Border.all(color: TripsColors.moss, width: 2) : null,
      seed: seed + 2,
      wobble: 1.2,
    ),
    child: AnimatedSwitcher(
      duration: TripsDurations.medium,
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween<double>(begin: 1.9, end: 1).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
        ),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Text(
        digit ?? '',
        key: ValueKey(digit),
        style: TripsType.display(side * .62, height: 1),
      ),
    ),
  );
}
