import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_scope.dart';
import 'config.dart';
import 'core/theme/app_theme.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // 앱에 내장한 글꼴의 라이선스를 오픈소스 라이선스 화면에 표시 (SIL OFL 1.1 고지 의무)
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/Pretendard-OFL.txt');
    yield LicenseEntryWithLineBreaks(['Pretendard'], text);
  });
  final services = await AppServices.init();
  runApp(AppScope(services: services, child: const ChosungApp()));
  // 첫 화면이 그려진 뒤에 광고 SDK 준비와 밀린 점수 제출을 시작
  WidgetsBinding.instance.addPostFrameCallback((_) => services.startBackground());
}

class ChosungApp extends StatelessWidget {
  const ChosungApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: const HomeScreen(),
    );
  }
}
