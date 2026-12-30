import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;


//////////////////////////////////////////////////////
//             UN PDF FAIT D'IMAGES                 //
//////////////////////////////////////////////////////

/// Une page du PDF :
/// - [size] : sa taille, en points (1 point = 1/72 de pouce) ;
/// - [jpeg] : son image, de [width] × [height] pixels ;
/// - [place] : où poser l'image sur la page, en points, depuis le coin en haut
///   à gauche. Le reste de la page est blanc.
typedef PdfPage = ({Size size, Uint8List jpeg, int width, int height, Rect place});

/// Fabrique un PDF avec une image JPEG par page.
///
/// Un PDF est un texte qui décrit des « objets » numérotés, avec les images
/// telles quelles au milieu. Une page en demande trois :
///   la page (sa taille) → son dessin (« poser l'image ici ») → l'image.
/// À la fin, une table donne la place de chaque objet dans le fichier. C'est
/// assez simple pour s'écrire ici, sans ajouter de paquet à l'appli.
Uint8List buildImagePdf(String title, List<PdfPage> pages) {
  final BytesBuilder file = BytesBuilder();
  final List<int> places = []; // la place de chaque objet, dans l'ordre
  void write(String text) => file.add(latin1.encode(text));

  /// Écrit l'objet suivant : ses réglages, puis ses données (image, dessin).
  void addObject(String settings, [List<int>? data]) {
    places.add(file.length);
    write('${places.length} 0 obj\n$settings\n');
    if (data != null) {
      write('stream\n');
      file.add(data);
      write('\nendstream\n');
    }
    write('endobj\n');
  }

  String number(double value) => value.toStringAsFixed(2);

  // Objets 1 à 3 : le document, la liste des pages, le titre ; puis trois
  // objets par page
  int pageNumber(int index) => 4 + index * 3;

  write('%PDF-1.4\n');
  addObject('<< /Type /Catalog /Pages 2 0 R >>');
  final String list = [for (int i = 0; i < pages.length; i++) '${pageNumber(i)} 0 R'].join(' ');
  addObject('<< /Type /Pages /Count ${pages.length} /Kids [$list] >>');
  // Le titre : chaque lettre en 4 chiffres (accents et symboles compris)
  final String letters =
      title.codeUnits.map((unit) => unit.toRadixString(16).padLeft(4, '0')).join();
  addObject('<< /Title <feff$letters> /Producer (Mythopolis) >>');

  for (int i = 0; i < pages.length; i++) {
    final (:size, :jpeg, :width, :height, :place) = pages[i];
    final int page = pageNumber(i);
    addObject('<< /Type /Page /Parent 2 0 R '
        '/MediaBox [0 0 ${number(size.width)} ${number(size.height)}] '
        '/Contents ${page + 1} 0 R '
        '/Resources << /XObject << /Image ${page + 2} 0 R >> >> >>');
    // (Dans un PDF, les hauteurs se comptent depuis le BAS de la page)
    final List<int> drawing = latin1.encode('q ${number(place.width)} 0 0 ${number(place.height)} '
        '${number(place.left)} ${number(size.height - place.bottom)} cm /Image Do Q');
    addObject('<< /Length ${drawing.length} >>', drawing);
    addObject(
      '<< /Type /XObject /Subtype /Image /Width $width /Height $height '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode '
      '/Length ${jpeg.length} >>',
      jpeg,
    );
  }

  // La table : une ligne de 20 caractères exactement par objet
  final int table = file.length;
  write('xref\n0 ${places.length + 1}\n0000000000 65535 f \n');
  for (final int place in places) {
    write('${place.toString().padLeft(10, '0')} 00000 n \n');
  }
  write('trailer\n<< /Size ${places.length + 1} /Root 1 0 R /Info 3 0 R >>\n'
      'startxref\n$table\n%%EOF\n');
  return file.takeBytes();
}
