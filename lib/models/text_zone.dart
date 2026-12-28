/// Une zone de texte posée sur une page (template ou fiche).
///
/// - zone de texte (isLocked = false) : remplie dans la fiche ;
/// - texte fixe   (isLocked = true)  : écrit dans la template.
class TextZone {
  String id;
  String parentPage;
  /// Contenu actuel (Delta JSON).
  String? content;
  /// Placeholder de la template, avec son design (Delta JSON). Zones de
  /// texte seulement : remis dans une zone vidée, et modèle de design du
  /// texte tapé. Dans une template, il suit le contenu.
  String? placeholder;
  double height;
  double width;
  double topLeftCornerX;
  double topLeftCornerY;
  bool isLocked;
  double zOrder;

  TextZone({
    required this.id,
    required this.parentPage,
    this.content,
    this.placeholder,
    required this.height,
    required this.width,
    required this.topLeftCornerX,
    required this.topLeftCornerY,
    required this.isLocked,
    required this.zOrder,
  });

  Map<String, dynamic> toMap() {
    return {
      "id": id,
      "parentPage": parentPage,
      "content": content,
      "placeholder": placeholder,
      "height": height,
      "width": width,
      "topLeftCornerX": topLeftCornerX,
      "topLeftCornerY": topLeftCornerY,
      "isLocked": isLocked ? 1 : 0, // bool -> INTEGER
      "zOrder": zOrder,
    };
  }

  static TextZone fromMap(Map<String, dynamic> data) {
    return TextZone(
      id: data["id"],
      parentPage: data["parentPage"],
      content: data["content"],
      placeholder: data["placeholder"],
      height: data["height"],
      width: data["width"],
      topLeftCornerX: data["topLeftCornerX"],
      topLeftCornerY: data["topLeftCornerY"],
      isLocked: data["isLocked"] == 1, // INTEGER -> bool
      zOrder: data["zOrder"],
    );
  }
}
