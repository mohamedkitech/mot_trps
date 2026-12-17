import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:trips/papier/defilement.dart';
import 'package:trips/papier/page.dart';
import 'package:trips/papier/pieces.dart';
import 'package:trips/visiteur/accueil/etapes.dart';
import 'package:trips/visiteur/accueil/partage.dart';
import 'package:trips/visiteur/accueil/scene_conducteur.dart';
import 'package:trips/visiteur/accueil/scene_confiance.dart';
import 'package:trips/visiteur/accueil/scene_fin.dart';
import 'package:trips/visiteur/accueil/scene_villes.dart';
import 'package:trips/visiteur/accueil/scene_voyage.dart';
import 'package:trips/visiteur/entete_visiteur.dart';

/// Accueil public : une seule histoire, racontée par le défilement.
class HomeVisiteur extends StatefulWidget {
  const HomeVisiteur({super.key});

  @override
  State<HomeVisiteur> createState() => _HomeVisiteurState();
}

class _HomeVisiteurState extends State<HomeVisiteur> {
  final _scroll = SmoothScrollController();
  final _villes = GlobalKey();
  final _conducteur = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _goTo(GlobalKey key) {
    final scene = key.currentContext?.findRenderObject();
    if (scene == null || !_scroll.hasClients) return;
    final target =
        RenderAbstractViewport.of(scene).getOffsetToReveal(scene, 0).offset + 2;
    if (reduceMotion(context)) {
      _scroll.jumpTo(target);
      return;
    }
    unawaited(
      _scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 2200),
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final header = EnteteVisiteur.heightOf(context);
    return Scaffold(
      body: Stack(
        children: [
          PaperScroll(
            controller: _scroll,
            barTop: header,
            slivers: [
              const SceneVoyage(),
              if (reduceMotion(context))
                const SliverToBoxAdapter(child: EtapesFixes()),
              const SliverToBoxAdapter(child: SectionPartage()),
              KeyedSubtree(key: _villes, child: const SceneVilles()),
              const SceneConfiance(),
              KeyedSubtree(key: _conducteur, child: const SceneConducteur()),
              const SceneFin(),
            ],
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: EnteteVisiteur(
              currentRoute: '/visiteur',
              links: [
                ('Destinations', () => _goTo(_villes)),
                ('Conducteurs', () => _goTo(_conducteur)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
