import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mythopolis/utils/enum.dart';


//////////////////////////////////////////////////////
//            RANGEMENT DES CARTES                  //
//////////////////////////////////////////////////////

/// Range des cartes (les catégories d'une rubrique) sur la largeur
/// disponible, coupée en RubricCardWidth.totalParts parts (6).
///
/// Règle : dans l'ordre de [children], chaque carte se place le plus HAUT
/// possible là où sa largeur tient, à gauche en priorité. Chaque carte
/// garde sa propre hauteur. Ainsi, à côté d'une carte très haute, deux
/// petites cartes peuvent se mettre l'une sous l'autre :
///
///   ┌─ A (1/2) ─┐┌─ B (1/2) ─┐
///   │           │└───────────┘
///   │           │┌─ C (1/2) ─┐
///   └───────────┘└───────────┘
///
/// [widths] : la largeur de chaque carte (même ordre que [children]).
/// [gap] : espace entre deux cartes (en largeur et en hauteur).
///
/// (Flutter n'a pas de widget tout fait pour ce rangement : c'est un petit
/// « RenderBox » maison, voir RenderRubricCardLayout.)
class RubricCardLayout extends MultiChildRenderObjectWidget {
  final List<RubricCardWidth> widths;
  final double gap;

  const RubricCardLayout({
    super.key,
    required this.widths,
    this.gap = 16,
    required super.children,
  });

  @override
  RenderObject createRenderObject(BuildContext context) => RenderRubricCardLayout(widths, gap);

  @override
  void updateRenderObject(BuildContext context, RenderRubricCardLayout renderObject) {
    renderObject
      ..widths = widths
      ..gap = gap;
  }
}

/// Données que le rangement garde sur chaque carte (sa position).
class _CardParentData extends ContainerBoxParentData<RenderBox> {}

/// Le calcul du rangement (voir RubricCardLayout).
class RenderRubricCardLayout extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _CardParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _CardParentData> {

  RenderRubricCardLayout(this._widths, this._gap);

  List<RubricCardWidth> _widths;
  set widths(List<RubricCardWidth> value) {
    if (listEquals(value, _widths)) return;
    _widths = value;
    markNeedsLayout(); // les largeurs ont changé : on range à nouveau
  }

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _CardParentData) child.parentData = _CardParentData();
  }

  @override
  void performLayout() {
    const int total = RubricCardWidth.totalParts;
    final double width = constraints.maxWidth;
    // Largeur d'une part (les espaces entre cartes sont retirés)
    final double part = (width - _gap * (total - 1)) / total;

    // « Ligne d'horizon » : pour chaque part, où commence la place libre
    // (en hauteur). Au départ, tout est libre en haut.
    final List<double> skyline = List.filled(total, 0);

    RenderBox? child = firstChild;
    int index = 0;
    while (child != null) {
      final int span = (index < _widths.length ? _widths[index] : RubricCardWidth.full).parts;

      // 1. La carte, à sa largeur ; sa hauteur est la sienne
      final double cardWidth = part * span + _gap * (span - 1);
      child.layout(BoxConstraints.tightFor(width: cardWidth), parentUsesSize: true);

      // 2. La position la plus haute où elle tient (à gauche si égalité) :
      //    pour chaque départ possible, elle descend jusqu'à la plus basse
      //    des parts qu'elle couvre
      int bestStart = 0;
      double bestTop = double.infinity;
      for (int start = 0; start + span <= total; start++) {
        double top = 0;
        for (int p = start; p < start + span; p++) {
          if (skyline[p] > top) top = skyline[p];
        }
        if (top < bestTop) {
          bestTop = top;
          bestStart = start;
        }
      }

      // 3. On la pose, et les parts couvertes sont prises jusqu'à son bas
      (child.parentData as _CardParentData).offset = Offset(bestStart * (part + _gap), bestTop);
      final double bottom = bestTop + child.size.height + _gap;
      for (int p = bestStart; p < bestStart + span; p++) {
        skyline[p] = bottom;
      }

      child = (child.parentData as _CardParentData).nextSibling;
      index++;
    }

    // Hauteur totale : le bas de la carte la plus basse (sans le dernier
    // espace)
    double height = 0;
    for (final double bottom in skyline) {
      if (bottom > height) height = bottom;
    }
    if (height > 0) height -= _gap;
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
