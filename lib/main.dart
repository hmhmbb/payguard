import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'state/app_state.dart';
import 'ui/help_page.dart';
import 'ui/home_page.dart';
import 'ui/info_page.dart';
import 'ui/theme.dart';
import 'ui/work/jobs_page.dart';
import 'ui/work/start_page.dart';
import 'work/cloud_store.dart';
import 'work/work_models.dart';
import 'work/work_state.dart';
import 'work/work_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(PayGuardApp(state: AppState(prefs), work: WorkState(await _openStore(prefs))));
}

/// Firebase 설정이 있으면 서버(Firestore)에, 없거나 연결에 실패하면 이 폰에만 저장한다
Future<WorkStore> _openStore(SharedPreferences prefs) async {
  if (CloudConfig.enabled) {
    try {
      return await CloudWorkStore.open().timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('Firebase 연결 실패, 이 폰에만 저장합니다: $e');
    }
  }
  return LocalWorkStore(prefs);
}

class PayGuardApp extends StatelessWidget {
  const PayGuardApp({super.key, required this.state, required this.work});
  final AppState state;
  final WorkState work;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'PayGuard',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ko'),
        supportedLocales: const [Locale('ko')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: ListenableBuilder(
          listenable: work,
          builder: (context, _) => work.me == null
              ? StartPage(work: work)
              : Shell(key: ValueKey(work.me!.id), state: state, work: work),
        ),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.state, required this.work});
  final AppState state;
  final WorkState work;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    final owner = widget.work.me!.role == Role.owner;
    // 사진 진단은 직원에게만 보인다
    final pages = <Widget>[
      JobsPage(work: widget.work, app: widget.state),
      if (!owner) HomePage(state: widget.state),
      const HelpPage(),
      InfoPage(state: widget.state, work: widget.work),
    ];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: [
          NavigationDestination(
              icon: Icon(owner ? Icons.storefront_rounded : Icons.work_rounded), label: owner ? '매장' : '일터'),
          if (!owner) const NavigationDestination(icon: Icon(Icons.photo_camera_rounded), label: '사진 진단'),
          const NavigationDestination(icon: Icon(Icons.support_agent_rounded), label: '도움받기'),
          const NavigationDestination(icon: Icon(Icons.menu_book_rounded), label: '기준·정보'),
        ],
      ),
    );
  }
}
