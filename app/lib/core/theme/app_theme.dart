import 'package:material_ui/material_ui.dart';

/// 미니멀 테마: 종이색 배경 + 먹색 + 포인트 컬러 하나. 다음 앱에서는 [Palette]만 바꿔서 재사용.
abstract final class Palette {
  static const paper = Color(0xFFF6F3EC);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1E1E1E);
  static const inkSoft = Color(0xFF6E6A64);
  static const line = Color(0xFFE4DFD5);
  static const accent = Color(0xFFFF5A36); // 포인트 (버튼, 희귀 단어)
  static const good = Color(0xFF1E9E6A);

  /// 잔디 색. 점수가 높을수록 진하다 (StreakDay.level).
  static const grass = [Color(0xFFFFE3DA), Color(0xFFFFB8A3), Color(0xFFFF8A6B), accent];
  static const bad = Color(0xFFE5484D);
}

abstract final class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: Palette.accent,
      primary: Palette.ink,
      onPrimary: Colors.white,
      secondary: Palette.accent,
      surface: Palette.paper,
      onSurface: Palette.ink,
      error: Palette.bad,
      // 포인트 색에서 자동 생성되는 분홍빛 면 색을 쓰지 않도록 고정
      surfaceContainerLowest: Palette.card,
      surfaceContainerLow: Palette.card,
      surfaceContainer: Palette.card,
      surfaceContainerHigh: Palette.card,
      surfaceContainerHighest: Palette.line,
      onSurfaceVariant: Palette.inkSoft,
    );
    return ThemeData(
      // 어느 기기에서나 같은 글꼴로 보이도록 앱에 내장한 Pretendard 사용 (pubspec.yaml 참고)
      fontFamily: 'Pretendard',
      colorScheme: scheme,
      scaffoldBackgroundColor: Palette.paper,
      dialogTheme: DialogThemeData(
        backgroundColor: Palette.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: Palette.ink)),
      listTileTheme: const ListTileThemeData(iconColor: Palette.inkSoft),
      appBarTheme: const AppBarTheme(
        backgroundColor: Palette.paper,
        foregroundColor: Palette.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: Palette.ink,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Pretendard', fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: Palette.ink,
          backgroundColor: Palette.card,
          minimumSize: const Size.fromHeight(52),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Pretendard', fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Palette.card,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Palette.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Palette.line, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Palette.ink, width: 2),
        ),
      ),
    );
  }
}
