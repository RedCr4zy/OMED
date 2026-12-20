import 'package:flutter/material.dart';

// =========================================
//         Palette partagee de l'app
// =========================================
/// Palette centrale afin de garder une apparence coherente entre les ecrans.
class AppColors {
  /// Cette classe ne contient que des constantes statiques.
  AppColors._();

  // Accents lumineux pensés pour rester lisibles sur les surfaces sombres.
  static const Color primary = Color(0xFF9B8CFF);
  static const Color secondary = Color(0xFF58D4E5);
  static const Color accent = Color(0xFFFF83B7);
  static const Color primaryGlow = Color(0x269B8CFF);
  static const Color secondaryGlow = Color(0x2658D4E5);
  static const Color waveAccent = Color(0x40FF83B7);
  static const Color waveLine = Color(0x30F2F5FB);

  // Surfaces, textes et contours de l'interface.
  static const Color background = Color(0xFF0B1020);
  static const Color secondarySurface = Color(0xFF151F33);
  static const Color elevatedSurface = Color(0xFF1D2A43);
  static const Color primarySurface = Color(0xFFF4F6FC);
  static const Color outline = Color(0xFF354460);
  static const Color transparent = Color(0x00000000);
  static const Color textPrimary = Color(0xFFF2F5FB);
  static const Color textSecondary = Color(0xFFB6C2D6);
  static const Color textDisabled = Color(0xFF7E8AA2);

  // Couleurs sémantiques pour les états et retours utilisateur.
  static const Color success = Color(0xFF56D6A0);
  static const Color warning = Color(0xFFF5C76A);
  static const Color error = Color(0xFFFF778F);

  // Alias gardés pour les écrans de navigation existants.
  static const Color unselectedColor = textSecondary;
  static const Color selectedColor = textPrimary;
}
