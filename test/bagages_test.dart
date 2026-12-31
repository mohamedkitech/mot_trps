import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/controller/modeles.dart';
import 'package:trips/dashboard/annonce/brouillon.dart';
import 'package:trips/dashboard/annonce/etapes.dart';
import 'package:trips/papier/champs.dart';
import 'package:trips/theme/trips_theme.dart';

/// Le nombre de bagages qu'un conducteur accepte.
void main() {
  setUpAll(() async {
    await (FontLoader('Bricolage')..addFont(
          Future.value(
            ByteData.sublistView(
              File('assets/fonts/BricolageGrotesque.ttf').readAsBytesSync(),
            ),
          ),
        ))
        .load();
  });

  List<String> tags(Map<String, Object> references) =>
      Trajet('t', {'references': references}).preferences;

  test('un bagage par défaut, et le nombre se lit partout', () {
    final draft = Brouillon();
    addTearDown(draft.dispose);
    expect(draft.preferences, contains('1 bagage'));
    draft.bagages = 3;
    expect(draft.preferences, contains('3 bagages'));
    expect(draft.copie().bagages, 3);
    draft.precisionBagage.text = ' valise, carton ';
    expect(draft.preferences, contains('3 bagages : valise, carton'));
    expect(draft.copie().preferences, draft.preferences);
    draft.bagages = 0;
    expect(draft.aucunBagage, isTrue);
    expect(draft.preferences.join(), isNot(contains('valise')));
    expect(draft.preferences, contains('Sans bagage'));
    draft.sacVoyage = true;
    expect(draft.aucunBagage, isFalse);
    draft.vider();
    expect(draft.bagages, 1);
    expect(draft.precisionBagage.text, isEmpty);
  });

  test('les annonces d’avant gardent leur texte', () {
    expect(tags({'plus_bagage': true}), ['Plusieurs bagages']);
    expect(tags({'plus_bagage': false}), isEmpty);
    final draft = Brouillon();
    addTearDown(draft.dispose);
    int repris(Map<String, Object> references) {
      draft.reprendre(Trajet('t', {'references': references}));
      return draft.bagages;
    }

    expect(repris({'plus_bagage': true}), 2);
    expect(
      repris({
        'plus_bagage': {'nombre': 4, 'precision': 'valise'},
      }),
      4,
    );
    expect(draft.preferences, contains('4 bagages : valise'));
    expect(repris({'aucun_bagage': true, 'plus_bagage': false}), 0);
    expect(repris({'plus_bagage': false}), 1);
  });

  for (final width in [320.0, 700.0]) {
    testWidgets('le nombre s’écrit ou se règle, ${width.toInt()} px', (
      tester,
    ) async {
      final draft = Brouillon();
      addTearDown(draft.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTripsTheme(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: width,
                  child: ListenableBuilder(
                    listenable: draft,
                    builder: (_, _) => EtapeBord(draft),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Finder inside(Finder what) =>
          find.descendant(of: find.byType(PaperNombre), matching: what);
      final field = inside(find.byType(TextField));
      String shown() => tester.widget<TextField>(field).controller!.text;
      expect(find.text('Nombre de bagages'), findsOneWidget);
      expect(find.text('grande valise'), findsNothing);
      expect(find.text('Plusieurs bagages'), findsNothing);
      expect(shown(), '1');

      await tester.enterText(field, '4');
      await tester.pump();
      expect(draft.bagages, 4);
      await tester.tap(inside(find.byTooltip('Plus')));
      await tester.pumpAndSettle();
      expect((draft.bagages, shown()), (5, '5'));
      await tester.enterText(field, '99');
      await tester.pump();
      expect((draft.bagages, shown()), (20, '20'));

      // Vidé puis quitté : le dernier nombre revient.
      await tester.enterText(field, '');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(shown(), '20');

      // Ce que sont les bagages, sans place pour un numéro de téléphone.
      final detail = find.widgetWithText(
        TextField,
        'Précisez le bagage (facultatif)',
      );
      await tester.enterText(detail, 'valise de 23 kg');
      await tester.enterText(detail, 'valise 0701020304');
      await tester.pumpAndSettle();
      expect(draft.preferences, contains('20 bagages : valise de 23 kg'));

      await tester.tap(find.text('Aucun bagage'));
      await tester.pumpAndSettle();
      expect((draft.bagages, shown()), (0, '0'));
      expect(detail, findsNothing);
      await tester.tap(inside(find.byTooltip('Plus')));
      await tester.pumpAndSettle();
      expect((draft.aucunBagage, shown()), (false, '1'));
      expect(tester.takeException(), isNull);
    });
  }
}
