import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:payguard/config/firebase_config.dart';
import 'package:payguard/models/work_models.dart';
import 'package:payguard/repositories/cloud_work_repository.dart';
import 'package:payguard/repositories/work_repository.dart';
import 'package:payguard/screens/help_page.dart';
import 'package:payguard/screens/home_page.dart';
import 'package:payguard/screens/info_page.dart';
import 'package:payguard/screens/work/jobs_page.dart';
import 'package:payguard/screens/work/start_page.dart';
import 'package:payguard/viewmodels/diagnosis_view_model.dart';
import 'package:payguard/viewmodels/work_view_model.dart';
import 'package:payguard/widgets/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final repository = await openWorkRepository(prefs);

  // ViewModel 두 개를 앱 맨 위에서 제공한다. 아래 모든 화면이 context.watch / context.read로 같은 객체를 쓴다.
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => WorkViewModel(repository)),
      ChangeNotifierProvider(create: (_) => DiagnosisViewModel(prefs)),
    ],
    child: const PayGuardApp(),
  ));
}

/// Firebase 설정이 있으면 Firebase에, 없거나 연결에 실패하면 이 폰에만 저장한다
Future<WorkRepository> openWorkRepository(SharedPreferences prefs) async {
  if (useFirebase) {
    try {
      return await CloudWorkRepository.open()
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('Firebase 연결 실패, 이 폰에만 저장합니다: $e');
    }
  }
  return LocalWorkRepository(prefs);
}

class PayGuardApp extends StatelessWidget {
  const PayGuardApp({super.key});

  @override
  Widget build(BuildContext context) {
    final me = context.watch<WorkViewModel>().me;
    return MaterialApp(
      title: 'PayGuard',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // 프로필이 없으면 시작 화면, 있으면 하단 탭. 프로필이 바뀌면 key가 달라져 탭 화면을 새로 만든다.
      home: me == null ? const StartPage() : Shell(key: ValueKey(me.id)),
    );
  }
}

/// 하단 탭 화면
class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final owner = context.watch<WorkViewModel>().me!.role == Role.owner;
    // 사진 진단은 직원에게만 보인다
    final pages = <Widget>[
      const JobsPage(),
      if (!owner) const HomePage(),
      const HelpPage(),
      const InfoPage(),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(
              icon: Icon(owner ? Icons.storefront_rounded : Icons.work_rounded),
              label: owner ? '매장' : '일터'),
          if (!owner)
            const NavigationDestination(
                icon: Icon(Icons.photo_camera_rounded), label: '사진 진단'),
          const NavigationDestination(
              icon: Icon(Icons.support_agent_rounded), label: '도움받기'),
          const NavigationDestination(
              icon: Icon(Icons.menu_book_rounded), label: '기준·정보'),
        ],
      ),
    );
  }
}
