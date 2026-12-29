/*
  main.dart

  Flutter 바인딩과 저장된 테마 설정을 준비하고 ReshetApp을 실행하는
  애플리케이션 시작점이다.
*/

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'database/database_service.dart';
import 'database/word_id_migration.dart';
import 'theme_mode_preference.dart';
import 'ui/home_screen.dart';
import 'ui/readability.dart';
import 'ui/readability_controller.dart';
import 'data/repositories/readability_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const migrateWordIds = bool.fromEnvironment(
    'RESHET_WORD_UUID_MIGRATION',
    defaultValue: true,
  );
  DatabaseService.configureWordUuidMigration(
    enabled: migrateWordIds,
    releaseWordIds: migrateWordIds
        ? ReleaseWordIdCatalog.fromJson(
            await rootBundle.loadString(ReleaseWordIdCatalog.assetPath),
          )
        : null,
  );
  final initialThemeMode = await ThemeModePreference.load();
  runApp(
    ReshetApp(
      initialThemeMode: initialThemeMode,
      initialSizes: await ReadabilityPreferences().load(),
    ),
  );
}

/*
  ReshetApp 클래스

  앱 제목과 테마, HomeScreen 진입을 설정하고 실행 중 테마 상태를 소유한다.
*/
class ReshetApp extends StatefulWidget {
  const ReshetApp({
    super.key,
    this.initialSizes = const ReadingSizes(),
    this.initialThemeMode = ThemeMode.system,
  });

  final ThemeMode initialThemeMode;
  final ReadingSizes initialSizes;

  @override
  State<ReshetApp> createState() => _ReshetAppState();
}

class _ReshetAppState extends State<ReshetApp> {
  late ThemeMode _themeMode;
  late final _reading = ReadabilityController(widget.initialSizes);
  @override
  void dispose() {
    _reading.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
  }

  void _changeThemeMode(ThemeMode themeMode) {
    if (themeMode == _themeMode) {
      return;
    }
    setState(() => _themeMode = themeMode);
    unawaited(ThemeModePreference.save(themeMode));
  }

  @override
  Widget build(BuildContext context) {
    final lightColorScheme = ColorScheme.fromSeed(
      seedColor: Colors.blueGrey,
      brightness: Brightness.light,
    );
    final darkColorScheme = ColorScheme.fromSeed(
      seedColor: Colors.blueGrey,
      brightness: Brightness.dark,
    );

    return Readability(
      controller: _reading,
      child: ListenableBuilder(
        listenable: _reading,
        builder: (_, child) => MaterialApp(
          title: 'Reshet',
          debugShowCheckedModeBanner: false, // 우측 상단 DEBUG 배너 제거
          theme: Readability.theme(lightColorScheme, _reading.sizes),
          darkTheme: Readability.theme(darkColorScheme, _reading.sizes),
          themeMode: _themeMode,
          home: HomeScreen(
            themeMode: _themeMode,
            onThemeModeChanged: _changeThemeMode,
          ),
        ),
      ),
    );
  }
}
