import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/matiere.dart';
import 'package:trips/papier/transition_decoupe.dart';

/// Palette officielle YaPlace : sauge, blanc cassé, rouge tomate.
///
/// Tout le site est une table de découpe :
/// - la sauge est le tapis de coupe, sur lequel tout est posé ;
/// - le blanc cassé est le papier ;
/// - le rouge tomate est l'outil : ciseaux, fil, action principale.
///
/// Les autres teintes sont des nuances de ces trois couleurs, plus le kraft
/// (un papier neutre) pour les états en attente.
abstract final class TripsColors {
  // Les trois couleurs de la marque.
  static const sage = Color(0xFF9CAF88);
  static const paper = Color(0xFFF7F5EF);
  static const tomato = Color(0xFFE8412C);

  // Nuances de sauge.
  static const sageLight = Color(0xFFC3CFB5);
  static const sageMist = Color(0xFFDEE5D3);
  static const sageMid = Color(0xFF7F9469);
  static const moss = Color(0xFF4D6039);
  static const forest = Color(0xFF2C3621);
  static const night = Color(0xFF222B19);

  // Nuances de tomate.
  static const tomatoDark = Color(0xFFBE2D1A);
  static const tomatoDeep = Color(0xFF8F2012);
  static const tomatoSoft = Color(0xFFFADFD8);

  // Kraft : le papier d'emballage, pour ce qui attend.
  static const kraft = Color(0xFFD9C7A3);
  static const kraftDark = Color(0xFF7A5F31);
  static const kraftSoft = Color(0xFFF1E8D6);

  // Rôles. `green` et `orange` sont les versions lisibles en texte : la sauge
  // et la tomate pures servent aux grandes surfaces et aux aplats.
  static const green = moss;
  static const greenDark = Color(0xFF3B4C2B);
  static const greenDeep = forest;
  static const greenSoft = sageMist;
  static const greenTint = Color(0xFFEDF0E4);
  static const orange = tomato;
  static const orangeDark = tomatoDark;
  static const orangeSoft = tomatoSoft;

  // Neutres
  static const ink = Color(0xFF1C2216);
  static const inkSoft = Color(0xFF353F2A);
  static const muted = Color(0xFF5D6751);
  static const line = Color(0xFFDDD8C8);
  static const lineSoft = Color(0xFFEAE6DA);
  static const surface = paper;
  static const card = Color(0xFFFFFDF8);

  // États
  static const danger = tomatoDark;
  static const dangerSoft = tomatoSoft;
  static const warning = kraftDark;
  static const warningSoft = kraftSoft;
  static const info = moss;
  static const star = tomato;

  static const brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF566A40), moss],
  );

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF3E4D2D), moss],
  );

  static const warmGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [tomato, Color(0xFFDD3B27)],
  );

  static const softBackground = LinearGradient(colors: [paper, paper]);
}

/// Ombres de papier : la lumière vient d'en haut à gauche. Une ombre de
/// contact nette, puis une ombre portée d'autant plus longue que la feuille
/// est haute.
abstract final class TripsShadows {
  static const soft = [
    BoxShadow(color: Color(0x261C2216), blurRadius: 1.5, offset: Offset(.6, 1)),
    BoxShadow(color: Color(0x141C2216), blurRadius: 6, offset: Offset(2, 4)),
  ];
  static const card = [
    BoxShadow(color: Color(0x2E1C2216), blurRadius: 2, offset: Offset(.8, 1.4)),
    BoxShadow(color: Color(0x1F1C2216), blurRadius: 14, offset: Offset(4, 8)),
  ];
  static const lifted = [
    BoxShadow(color: Color(0x241C2216), blurRadius: 3, offset: Offset(1, 2)),
    BoxShadow(color: Color(0x2B1C2216), blurRadius: 28, offset: Offset(9, 18)),
  ];

  /// Ombre d'une petite pièce colorée. La couleur est ignorée : dans ce
  /// système, rien ne luit, tout porte une ombre.
  static List<BoxShadow> glow(Color color, {double opacity = 0.35}) => const [
    BoxShadow(
      color: Color(0x381C2216),
      blurRadius: 1.5,
      offset: Offset(.7, 1.2),
    ),
    BoxShadow(color: Color(0x1F1C2216), blurRadius: 9, offset: Offset(3, 6)),
  ];
}

/// Le papier se coupe plus qu'il ne s'arrondit.
abstract final class TripsRadii {
  static const sm = 4.0;
  static const md = 6.0;
  static const lg = 8.0;
  static const xl = 11.0;
}

abstract final class TripsDurations {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 650);
}

/// Styles de texte de la marque.
abstract final class TripsType {
  static const family = 'Bricolage';
  static const mono = 'DMMono';

  /// Grands titres : graisse forte, largeur resserrée, dessin « taille
  /// affiche » de la police (ses entailles évoquent un coup de cutter).
  static TextStyle display(
    double size, {
    Color color = TripsColors.ink,
    double height = .98,
    double width = 84,
    FontWeight weight = FontWeight.w800,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    height: height,
    color: color,
    fontWeight: weight,
    letterSpacing: -size * .022,
    fontVariations: [
      ui.FontVariation('wdth', width),
      ui.FontVariation('opsz', size.clamp(14, 96).toDouble()),
    ],
  );

  /// Horaires, prix, codes : ce qui est « imprimé » sur un billet.
  static TextStyle data(
    double size, {
    Color color = TripsColors.ink,
    double letterSpacing = 0,
  }) => TextStyle(
    fontFamily: mono,
    fontSize: size,
    height: 1.25,
    color: color,
    fontWeight: FontWeight.w500,
    letterSpacing: letterSpacing,
  );
}

ThemeData buildTripsTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: TripsColors.moss,
    onPrimary: TripsColors.paper,
    primaryContainer: TripsColors.sage,
    onPrimaryContainer: TripsColors.ink,
    secondary: TripsColors.tomato,
    onSecondary: TripsColors.card,
    secondaryContainer: TripsColors.sageMist,
    onSecondaryContainer: TripsColors.ink,
    tertiary: TripsColors.tomato,
    onTertiary: TripsColors.card,
    tertiaryContainer: TripsColors.tomatoSoft,
    onTertiaryContainer: TripsColors.tomatoDeep,
    error: TripsColors.danger,
    onError: TripsColors.card,
    errorContainer: TripsColors.dangerSoft,
    onErrorContainer: TripsColors.tomatoDeep,
    surface: TripsColors.card,
    onSurface: TripsColors.ink,
    onSurfaceVariant: TripsColors.muted,
    surfaceContainerLowest: TripsColors.card,
    surfaceContainerLow: TripsColors.card,
    surfaceContainer: TripsColors.paper,
    surfaceContainerHigh: TripsColors.paper,
    surfaceContainerHighest: TripsColors.lineSoft,
    outline: TripsColors.sageMid,
    outlineVariant: TripsColors.line,
    shadow: TripsColors.ink,
    scrim: TripsColors.ink,
    inverseSurface: TripsColors.forest,
    onInverseSurface: TripsColors.paper,
    inversePrimary: TripsColors.sageLight,
  );

  const buttonPadding = EdgeInsets.symmetric(horizontal: 22, vertical: 17);
  const buttonText = TextStyle(
    fontFamily: TripsType.family,
    fontWeight: FontWeight.w700,
    fontSize: 15,
    letterSpacing: 0,
  );
  const cutShape = CutPaperBorder(radius: 5);

  // Les boutons se soulèvent au survol et s'aplatissent quand on appuie.
  final paperElevation = WidgetStateProperty.resolveWith<double>((states) {
    if (states.contains(WidgetState.disabled)) return 0;
    if (states.contains(WidgetState.pressed)) return 0;
    if (states.contains(WidgetState.hovered)) return 6;
    return 2;
  });

  ButtonStyle solid(Color background, Color foreground) =>
      FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        disabledBackgroundColor: TripsColors.lineSoft,
        disabledForegroundColor: TripsColors.muted,
        padding: buttonPadding,
        textStyle: buttonText,
        shape: cutShape,
        shadowColor: TripsColors.ink,
      ).copyWith(
        elevation: paperElevation,
        overlayColor: WidgetStatePropertyAll(foreground.withValues(alpha: .08)),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: TripsColors.sage,
    canvasColor: TripsColors.card,
    fontFamily: TripsType.family,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: TripsPageTransitionsBuilder(),
        TargetPlatform.iOS: TripsPageTransitionsBuilder(),
        TargetPlatform.macOS: TripsPageTransitionsBuilder(),
        TargetPlatform.windows: TripsPageTransitionsBuilder(),
        TargetPlatform.linux: TripsPageTransitionsBuilder(),
        TargetPlatform.fuchsia: TripsPageTransitionsBuilder(),
      },
    ),
    textTheme: TextTheme(
      displayLarge: TripsType.display(72),
      displayMedium: TripsType.display(56),
      displaySmall: TripsType.display(40),
      headlineLarge: TripsType.display(34),
      headlineMedium: TripsType.display(28),
      headlineSmall: TripsType.display(23, width: 90),
      titleLarge: TripsType.display(20, width: 94, height: 1.15),
      titleMedium: const TextStyle(
        color: TripsColors.ink,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: const TextStyle(color: TripsColors.inkSoft, height: 1.55),
      bodyMedium: const TextStyle(color: TripsColors.inkSoft, height: 1.5),
      bodySmall: const TextStyle(color: TripsColors.muted, height: 1.45),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: TripsColors.paper,
      foregroundColor: TripsColors.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TripsType.display(20, width: 94),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: solid(TripsColors.sage, TripsColors.ink),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: solid(TripsColors.sage, TripsColors.ink),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            backgroundColor: TripsColors.card,
            foregroundColor: TripsColors.ink,
            disabledForegroundColor: TripsColors.muted,
            padding: buttonPadding,
            textStyle: buttonText,
            side: const BorderSide(color: TripsColors.line),
            shape: cutShape,
            shadowColor: TripsColors.ink,
          ).copyWith(
            elevation: paperElevation,
            overlayColor: WidgetStatePropertyAll(
              TripsColors.sage.withValues(alpha: .18),
            ),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: TripsColors.moss,
        textStyle: buttonText,
        shape: cutShape,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: cutShape),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Color(0xFFEFECE1),
      contentPadding: EdgeInsets.fromLTRB(16, 16, 16, 16),
      hintStyle: TextStyle(color: Color(0xFF7C8470)),
      labelStyle: TextStyle(color: TripsColors.muted),
      floatingLabelStyle: TextStyle(
        color: TripsColors.moss,
        fontWeight: FontWeight.w700,
      ),
      errorStyle: TextStyle(
        color: TripsColors.danger,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: TripsColors.muted,
      suffixIconColor: TripsColors.muted,
      border: CutoutInputBorder(),
      enabledBorder: CutoutInputBorder(),
      disabledBorder: CutoutInputBorder(depth: .4),
      focusedBorder: CutoutInputBorder(
        borderSide: BorderSide(color: TripsColors.moss, width: 2),
      ),
      errorBorder: CutoutInputBorder(
        borderSide: BorderSide(color: TripsColors.danger, width: 1.4),
      ),
      focusedErrorBorder: CutoutInputBorder(
        borderSide: BorderSide(color: TripsColors.danger, width: 2),
      ),
    ),
    cardTheme: const CardThemeData(
      color: TripsColors.card,
      surfaceTintColor: Colors.transparent,
      shadowColor: TripsColors.ink,
      elevation: 3,
      margin: EdgeInsets.zero,
      shape: CutPaperBorder(radius: 6),
    ),
    chipTheme: const ChipThemeData(
      backgroundColor: TripsColors.card,
      selectedColor: TripsColors.sage,
      side: BorderSide(color: TripsColors.line),
      labelStyle: TextStyle(
        color: TripsColors.ink,
        fontWeight: FontWeight.w600,
      ),
      checkmarkColor: TripsColors.ink,
      shape: CutPaperBorder(radius: 4),
    ),
    dividerTheme: const DividerThemeData(
      color: TripsColors.line,
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: TripsColors.forest,
      contentTextStyle: TextStyle(
        fontFamily: TripsType.family,
        color: TripsColors.paper,
        fontWeight: FontWeight.w600,
        fontSize: 14.5,
      ),
      elevation: 10,
      insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 18),
      shape: CutPaperBorder(radius: 5, wobble: 2),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: TripsColors.card,
      surfaceTintColor: Colors.transparent,
      shadowColor: TripsColors.ink,
      elevation: 22,
      barrierColor: TripsColors.forest.withValues(alpha: .55),
      shape: const CutPaperBorder(radius: 7, wobble: 2.2),
      titleTextStyle: TripsType.display(23, width: 92, height: 1.1),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: TripsColors.card,
      modalBarrierColor: TripsColors.forest.withValues(alpha: .55),
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      elevation: 18,
      shape: const CutPaperBorder(radius: 8, wobble: 2.4),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: TripsColors.paper,
      surfaceTintColor: Colors.transparent,
      elevation: 18,
      shape: CutPaperBorder(radius: 4, wobble: 3),
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: PaperBox(
        color: TripsColors.forest,
        borderRadius: BorderRadius.all(Radius.circular(4)),
        boxShadow: TripsShadows.soft,
      ),
      textStyle: TextStyle(
        fontFamily: TripsType.family,
        color: TripsColors.paper,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      waitDuration: Duration(milliseconds: 400),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: TripsColors.tomato,
      linearTrackColor: TripsColors.sageMist,
      circularTrackColor: TripsColors.sageMist,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(TripsColors.card),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? TripsColors.moss
            : const Color(0xFFCFCBBC),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const CutPaperBorder(radius: 2, wobble: .8),
      side: const BorderSide(color: TripsColors.sageMid, width: 1.6),
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? TripsColors.moss : null,
      ),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? TripsColors.tomato
            : TripsColors.sageMid,
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: TripsColors.card,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: TripsColors.sage,
      headerForegroundColor: TripsColors.ink,
      shape: const CutPaperBorder(radius: 7, wobble: 2),
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? TripsColors.card
            : s.contains(WidgetState.disabled)
            ? TripsColors.muted.withValues(alpha: .45)
            : TripsColors.ink,
      ),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? TripsColors.tomato : null,
      ),
      todayForegroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? TripsColors.card
            : TripsColors.tomatoDark,
      ),
      todayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? TripsColors.tomato : null,
      ),
      todayBorder: const BorderSide(color: TripsColors.tomato),
    ),
    timePickerTheme: const TimePickerThemeData(
      backgroundColor: TripsColors.card,
      dialBackgroundColor: TripsColors.sageMist,
      dialHandColor: TripsColors.tomato,
      hourMinuteColor: TripsColors.sageMist,
      hourMinuteTextColor: TripsColors.ink,
      shape: CutPaperBorder(radius: 7, wobble: 2),
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: TripsColors.card,
      surfaceTintColor: Colors.transparent,
      shadowColor: TripsColors.ink,
      elevation: 12,
      shape: CutPaperBorder(radius: 5),
      textStyle: TextStyle(
        fontFamily: TripsType.family,
        color: TripsColors.ink,
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
      ),
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(TripsColors.card),
        surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
        elevation: WidgetStatePropertyAll(12),
        shape: WidgetStatePropertyAll(CutPaperBorder(radius: 5)),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: TripsColors.paper,
      surfaceTintColor: Colors.transparent,
      indicatorColor: TripsColors.sage,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: const WidgetStatePropertyAll(7),
      radius: const Radius.circular(2),
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.hovered)
            ? TripsColors.tomato
            : TripsColors.forest.withValues(alpha: .42),
      ),
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: TripsColors.ink,
      unselectedLabelColor: TripsColors.muted,
      indicatorColor: TripsColors.tomato,
      dividerColor: TripsColors.line,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: TripsColors.tomato,
      selectionColor: TripsColors.tomato.withValues(alpha: .24),
      selectionHandleColor: TripsColors.tomato,
    ),
  );
}
