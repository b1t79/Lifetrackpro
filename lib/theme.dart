import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ─── COLOR TOKENS (exact match to JSX) ───────────────────────
class C {
  static const bg       = Color(0xFF0C0C0C);
  static const surface  = Color(0xFF161616);
  static const raised   = Color(0xFF1E1E1E);
  static const overlay  = Color(0xFF252525);
  static const orange   = Color(0xFFFF5800);
  static const orangeD  = Color(0xFFCC4600);
  static const green    = Color(0xFF00E676);
  static const amber    = Color(0xFFFFB300);
  static const red      = Color(0xFFFF3D3D);
  static const cyan     = Color(0xFF00D4E8);
  static const purple   = Color(0xFFA855F7);
  static const text     = Color(0xFFF0F0F0);
  static const muted    = Color(0xFF7A7A7A);
  static const dim      = Color(0xFF4A4A4A);
  static const border   = Color(0xFF252525);
  static const protBlue = Color(0xFF3B82F6);
  static const carbGreen= Color(0xFF22C55E);
  static const fatAmber = Color(0xFFF59E0B);
}

// ─── TEXT STYLES ─────────────────────────────────────────────
class F {
  static TextStyle orb({double size = 14, FontWeight weight = FontWeight.w700, Color color = C.text}) =>
      GoogleFonts.orbitron(fontSize: size, fontWeight: weight, color: color);

  static TextStyle mono({double size = 12, FontWeight weight = FontWeight.w400, Color color = C.text}) =>
      GoogleFonts.spaceMono(fontSize: size, fontWeight: weight, color: color);

  static TextStyle raj({double size = 12, FontWeight weight = FontWeight.w400, Color color = C.text}) =>
      GoogleFonts.rajdhani(fontSize: size, fontWeight: weight, color: color);
}
