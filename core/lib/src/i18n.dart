/// Langue de l'interface : arabe (tunisien) ou français.
class L {
  static String lang = 'ar';
  static bool get fr => lang == 'fr';
}

/// Texte selon la langue choisie.
String tr(String ar, String fr) => L.fr ? fr : ar;
