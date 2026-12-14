import 'package:material_ui/material_ui.dart';

/// ANTIC brand palette and derived surface tones.
abstract final class AnticColors {
  // Brand
  static const obsidian = Color(0xFF111613);
  static const marble = Color(0xFFD9CFB9);
  static const gold = Color(0xFFC6A66B);
  static const patina = Color(0xFF397A70);
  static const steel = Color(0xFF6387A0);

  // Derived surfaces (obsidian lifted in small steps)
  static const surface = Color(0xFF151B18);
  static const surfaceRaised = Color(0xFF1A211D);
  static const surfaceHover = Color(0xFF1F2722);

  // Lines
  static const hairline = Color(0x1FD9CFB9); // marble @ 12%
  static const goldLine = Color(0x8CC6A66B); // gold @ 55%

  // Text
  static const textPrimary = marble;
  static const textSecondary = Color(0xA6D9CFB9); // 65%
  static const textMuted = Color(0x73D9CFB9); // 45%

  // Status
  static const danger = Color(0xFFC0675A);
  static const patinaBright = Color(0xFF5FB3A5);
  static const steelBright = Color(0xFF8FB2CA);
}

